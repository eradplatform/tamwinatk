import { BadRequestException, ConflictException } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import { TenantsService } from '../tenants/tenants.service';
import { ProductsService } from './products.service';

/**
 * Real PostgreSQL integration test suite for Phase 3 Catalog:
 * Product CRUD, auto-SKU, price guards, multi-barcodes, nested category cycle guard,
 * Brands & Units CRUD, grocery unit conversions (Box=24, Carton=288), and atomic CSV import/export.
 */
describe('ProductsService (PostgreSQL Integration)', () => {
  let prisma: PrismaService;
  let tenantsService: TenantsService;
  let productsService: ProductsService;

  let tenantId: string;
  let companyId: string;
  let actorUserId: string;
  let pcsUnitId: string;
  let boxUnitId: string;
  let ctnUnitId: string;
  const suffix = Date.now();

  beforeAll(async () => {
    prisma = new PrismaService();
    await prisma.$connect();
    tenantsService = new TenantsService(prisma);
    productsService = new ProductsService(prisma);

    const reg = await tenantsService.registerTenant({
      slug: `catalog-test-${suffix}`,
      tenantName: 'Catalog Test Tenant',
      companyName: 'Catalog Test Grocery LLC',
      planCode: 'ENTERPRISE',
      adminUsername: `cat_admin_${suffix}`,
      adminEmail: `cat_admin_${suffix}@test.local`,
      adminFullName: 'Catalog Admin',
      adminPassword: 'Password@123',
    });

    tenantId = reg.tenant.id;
    companyId = reg.company.id;
    actorUserId = reg.adminUser.id;

    const units = await productsService.listUnits(companyId);
    pcsUnitId = units.find((u) => u.code === 'PCS')!.id;
    boxUnitId = units.find((u) => u.code === 'BOX')!.id;
    ctnUnitId = units.find((u) => u.code === 'CTN')!.id;
  });

  afterAll(async () => {
    if (tenantId) {
      await prisma.auditLog.deleteMany({ where: { tenantId } });
      await prisma.stockMovement.deleteMany({ where: { product: { companyId } } });
      await prisma.batch.deleteMany({ where: { product: { companyId } } });
      await prisma.stockBalance.deleteMany({ where: { product: { companyId } } });
      await prisma.barcode.deleteMany({ where: { product: { companyId } } });
      await prisma.productUnitConversion.deleteMany({ where: { product: { companyId } } });
      await prisma.product.deleteMany({ where: { companyId } });
      await prisma.category.deleteMany({ where: { companyId } });
      await prisma.brand.deleteMany({ where: { companyId } });
      await prisma.unit.deleteMany({ where: { companyId } });
      await prisma.account.deleteMany({ where: { companyId } });
      await prisma.tenantMembership.deleteMany({ where: { tenantId } });
      await prisma.user.deleteMany({ where: { tenantId } });
      await prisma.role.deleteMany({ where: { tenantId } });
      await prisma.warehouse.deleteMany({ where: { tenantId } });
      await prisma.branch.deleteMany({ where: { tenantId } });
      await prisma.company.deleteMany({ where: { tenantId } });
      await prisma.tenantSubscription.deleteMany({ where: { tenantId } });
      await prisma.tenant.deleteMany({ where: { id: tenantId } });
    }
    await prisma.$disconnect();
  });

  it('supports product CRUD, auto-SKU, price validation, multi-barcodes, and soft-archive', async () => {
    // Price guard: salePrice < costPrice
    await expect(
      productsService.create(
        companyId,
        {
          baseUnitId: pcsUnitId,
          name: 'Invalid Price Product',
          costPrice: '10.00',
          salePrice: '8.50',
        },
        tenantId,
        actorUserId,
      ),
    ).rejects.toThrow(BadRequestException);

    // Auto-SKU generation with wholesalePrice, initialStock, and barcode
    const prod = await productsService.create(
      companyId,
      {
        baseUnitId: pcsUnitId,
        name: 'Fresh Whole Milk 1L',
        nameAr: 'حليب طازج ١ لتر',
        costPrice: '3.00',
        salePrice: '4.50',
        wholesalePrice: '4.00',
        initialStock: '25',
        expiryDate: '2027-06-30',
        taxRate: '15.00',
        barcode: `628001-${suffix}`,
      },
      tenantId,
      actorUserId,
    );
    expect(prod.sku).toBe('SKU-0001');
    expect(prod.wholesalePrice?.toString()).toBe('4');
    const initialListing = await productsService.findAll(companyId, prod.sku);
    expect(initialListing.items[0].stockQty).toBe(25);
    expect(initialListing.items[0].expiryDate?.toISOString().slice(0, 10)).toBe('2027-06-30');

    // Update stockQty, expiryDate, and primary barcode
    await productsService.update(
      companyId,
      prod.id,
      {
        stockQty: '40',
        expiryDate: '2028-01-15',
        barcode: `628001-UPDATED-${suffix}`,
      },
      actorUserId,
    );
    const updatedListing = await productsService.findAll(companyId, prod.sku);
    expect(updatedListing.items[0].stockQty).toBe(40);
    expect(updatedListing.items[0].expiryDate?.toISOString().slice(0, 10)).toBe('2028-01-15');
    expect(updatedListing.items[0].barcodes[0].code).toBe(`628001-UPDATED-${suffix}`);

    // Duplicate SKU rejected
    await expect(
      productsService.create(
        companyId,
        {
          baseUnitId: pcsUnitId,
          sku: 'SKU-0001',
          name: 'Duplicate SKU Item',
          costPrice: '1.00',
          salePrice: '2.00',
        },
        tenantId,
      ),
    ).rejects.toThrow(ConflictException);

    // Duplicate barcode rejected across products
    await expect(
      productsService.create(
        companyId,
        {
          baseUnitId: pcsUnitId,
          name: 'Duplicate Barcode Item',
          costPrice: '1.00',
          salePrice: '2.00',
          barcode: `628001-UPDATED-${suffix}`,
        },
        tenantId,
      ),
    ).rejects.toThrow(ConflictException);

    // Soft-archive removes product from active listing
    const toArchive = await productsService.create(
      companyId,
      {
        baseUnitId: pcsUnitId,
        name: 'Temporary Item',
        costPrice: '1.00',
        salePrice: '1.50',
      },
      tenantId,
      actorUserId,
    );
    await productsService.archiveProduct(companyId, toArchive.id, actorUserId);
    const activeList = await productsService.findAll(companyId, 'Temporary Item');
    expect(activeList.items).toHaveLength(0);
  });

  it('enforces nested category cycle protection and brand/category delete-in-use guards', async () => {
    const dairy = await productsService.createCategory(
      companyId,
      { name: 'Dairy', nameAr: 'الألبان' },
      tenantId,
    );
    const yogurt = await productsService.createCategory(
      companyId,
      { name: 'Yogurt', nameAr: 'زبادي', parentId: dairy.id },
      tenantId,
    );

    // Assigning child as parent of ancestor must fail with CATEGORY_CYCLE
    await expect(
      productsService.updateCategory(companyId, dairy.id, { parentId: yogurt.id }),
    ).rejects.toThrow(BadRequestException);

    // Cannot delete Dairy while Yogurt is a child
    await expect(productsService.deleteCategory(companyId, dairy.id)).rejects.toThrow(
      ConflictException,
    );

    const brand = await productsService.createBrand(
      companyId,
      { name: 'Almarai', nameAr: 'المراعي' },
      tenantId,
    );
    await productsService.create(
      companyId,
      {
        baseUnitId: pcsUnitId,
        categoryId: yogurt.id,
        brandId: brand.id,
        name: 'Greek Yogurt 150g',
        costPrice: '2.00',
        salePrice: '3.25',
      },
      tenantId,
      actorUserId,
    );

    await expect(productsService.deleteBrand(companyId, brand.id)).rejects.toThrow(ConflictException);
  });

  it('enforces exact Decimal grocery unit conversions (1 Box = 24 pcs, 1 Carton = 288 pcs) and barcode lookup', async () => {
    const water = await productsService.create(
      companyId,
      {
        baseUnitId: pcsUnitId,
        name: 'Bottled Water 330ml',
        nameAr: 'مياه معبأة ٣٣٠ مل',
        costPrice: '0.50',
        salePrice: '1.00',
        barcode: `WATER-PCS-${suffix}`,
      },
      tenantId,
      actorUserId,
    );

    // Reject zero/negative factors & base unit != 1
    await expect(
      productsService.upsertConversion(companyId, water.id, {
        unitId: boxUnitId,
        conversionFactor: '0',
      }),
    ).rejects.toThrow(BadRequestException);

    await expect(
      productsService.upsertConversion(companyId, water.id, {
        unitId: pcsUnitId,
        conversionFactor: '5',
      }),
    ).rejects.toThrow(BadRequestException);

    // 1 Box = 24 Pieces, 1 Carton = 12 Boxes = 288 Pieces
    await productsService.upsertConversion(
      companyId,
      water.id,
      {
        unitId: boxUnitId,
        conversionFactor: '24',
        salePrice: '22.00',
        barcode: `WATER-BOX-${suffix}`,
      },
      actorUserId,
    );
    await productsService.upsertConversion(
      companyId,
      water.id,
      {
        unitId: ctnUnitId,
        conversionFactor: '288',
        salePrice: '240.00',
        barcode: `WATER-CTN-${suffix}`,
      },
      actorUserId,
    );

    // Convert 2 Cartons -> 576 base pieces
    const converted = await productsService.convertToBaseQuantity(water.id, ctnUnitId, '2');
    expect(converted.conversionFactor.toString()).toBe('288');
    expect(converted.baseQty.toString()).toBe('576');
    expect(converted.effectiveSalePrice.toFixed(2)).toBe('240.00');

    // Barcode lookup resolves carton conversion & effective price
    const scan = await productsService.lookupByBarcode(companyId, `WATER-CTN-${suffix}`);
    expect(scan.conversionFactor).toBe('288');
    expect(scan.effectiveSalePrice).toBe('240.00');
  });

  it('validates CSV import atomically (aborts on any error) and exports exact decimal CSV', async () => {
    const badCsv = [
      'sku,name,nameAr,category,brand,baseUnit,costPrice,salePrice,taxRate,minStockLevel,barcode,trackBatches,trackExpiry',
      'CSV-001,Good Tea 100g,شاي فاخر,Beverages,Lipton,PCS,5.00,7.50,15,5,CSVBC1,false,false',
      'CSV-002,Broken Tea,شاي غير صالح,Beverages,Lipton,PCS,10.00,6.00,15,5,CSVBC2,false,false',
    ].join('\n');

    const failedReport = await productsService.importProductsCsv(
      companyId,
      tenantId,
      actorUserId,
      badCsv,
    );
    expect(failedReport.imported).toBe(0);
    expect(failedReport.failed).toBe(1);

    // Ensure CSV-001 was NOT persisted when CSV-002 failed
    const verifyAborted = await productsService.findAll(companyId, 'CSV-001');
    expect(verifyAborted.items).toHaveLength(0);

    const goodCsv = [
      'sku,name,nameAr,category,brand,baseUnit,costPrice,salePrice,taxRate,minStockLevel,barcode,trackBatches,trackExpiry',
      `CSV-001,Good Tea 100g,شاي فاخر,Beverages,Lipton,PCS,5.00,7.50,15,5,CSVBC1-${suffix},false,false`,
      `,Olive Oil 500ml,زيت زيتون,Pantry,Alouf,L,18.00,24.95,15,2,CSVBC2-${suffix},true,true`,
    ].join('\n');

    const successReport = await productsService.importProductsCsv(
      companyId,
      tenantId,
      actorUserId,
      goodCsv,
    );
    expect(successReport.imported).toBe(2);
    expect(successReport.failed).toBe(0);

    const exported = await productsService.exportProductsCsv(companyId, 'Olive Oil');
    expect(exported).toContain('Olive Oil 500ml');
    expect(exported).toContain('18.00');
    expect(exported).toContain('24.95');
  });
});
