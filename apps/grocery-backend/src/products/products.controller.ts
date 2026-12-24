import {
  Body,
  Controller,
  Delete,
  Get,
  Header,
  Param,
  Patch,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { RequirePermissions } from '../auth/decorators/require-permissions.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { PermissionsGuard } from '../auth/guards/permissions.guard';
import { TenantBranchGuard } from '../auth/guards/tenant-branch.guard';
import {
  AddBarcodeDto,
  CreateBrandDto,
  CreateCategoryDto,
  CreateProductDto,
  CreateUnitDto,
  ImportProductsCsvDto,
  UpdateBrandDto,
  UpdateCategoryDto,
  UpdateProductDto,
  UpdateUnitDto,
  UpsertConversionDto,
} from './dto/catalog.dto';
import { ProductsService } from './products.service';

/**
 * REST controller exposing grocery catalog management:
 * Products, Multi-Barcodes, Unit Conversions, Nested Categories, Brands, Units, and CSV Import/Export.
 * Note: All static sub-routes MUST precede `:id` parameterized routes.
 */
@ApiTags('Products & Catalog')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, PermissionsGuard, TenantBranchGuard)
@Controller('products')
export class ProductsController {
  constructor(private readonly productsService: ProductsService) {}

  @Get()
  @RequirePermissions('products.read')
  @ApiOperation({ summary: 'List paginated products with optional search, category, and brand filters' })
  findAll(
    @Req() req: any,
    @Query('search') search?: string,
    @Query('page') page = '1',
    @Query('limit') limit = '25',
    @Query('categoryId') categoryId?: string,
    @Query('brandId') brandId?: string,
  ) {
    return this.productsService.findAll(
      req.user.companyId,
      search,
      +page,
      +limit,
      categoryId,
      brandId,
    );
  }

  @Post()
  @RequirePermissions('products.write')
  @ApiOperation({ summary: 'Create a new product with barcodes and optional unit conversions' })
  create(@Req() req: any, @Body() dto: CreateProductDto) {
    return this.productsService.create(
      req.user.companyId,
      dto,
      req.user.tenantId,
      req.user.userId,
      req.ip,
    );
  }

  // ==========================================
  // Static Lookup & CSV Routes (Before :id)
  // ==========================================

  @Get('lookup')
  @RequirePermissions('products.read')
  @ApiOperation({ summary: 'Fast barcode lookup resolving unit conversion & pricing for POS' })
  lookup(@Req() req: any, @Query('barcode') barcode: string) {
    return this.productsService.lookupByBarcode(req.user.companyId, barcode);
  }

  @Get('export')
  @RequirePermissions('products.read')
  @Header('Content-Type', 'text/csv; charset=utf-8')
  @Header('Content-Disposition', 'attachment; filename="products-catalog.csv"')
  @ApiOperation({ summary: 'Export active product catalog to RFC-4180 CSV' })
  exportCsv(@Req() req: any, @Query('search') search?: string) {
    return this.productsService.exportProductsCsv(req.user.companyId, search);
  }

  @Post('import')
  @RequirePermissions('products.write')
  @ApiOperation({ summary: 'Atomically validate and import products from CSV' })
  importCsv(@Req() req: any, @Body() dto: ImportProductsCsvDto) {
    return this.productsService.importProductsCsv(
      req.user.companyId,
      req.user.tenantId,
      req.user.userId,
      dto.csvContent,
      req.ip,
    );
  }

  // ==========================================
  // Nested Categories CRUD (Before :id)
  // ==========================================

  @Get('categories')
  @RequirePermissions('products.read')
  @ApiOperation({ summary: 'List active categories with parent hierarchy and counts' })
  listCategories(@Req() req: any) {
    return this.productsService.listCategories(req.user.companyId);
  }

  @Post('categories')
  @RequirePermissions('products.write')
  @ApiOperation({ summary: 'Create a category or nested sub-category' })
  createCategory(@Req() req: any, @Body() dto: CreateCategoryDto) {
    return this.productsService.createCategory(req.user.companyId, dto, req.user.tenantId);
  }

  @Patch('categories/:id')
  @RequirePermissions('products.write')
  @ApiOperation({ summary: 'Update category with parent-cycle protection' })
  updateCategory(@Req() req: any, @Param('id') id: string, @Body() dto: UpdateCategoryDto) {
    return this.productsService.updateCategory(req.user.companyId, id, dto);
  }

  @Delete('categories/:id')
  @RequirePermissions('products.write')
  @ApiOperation({ summary: 'Delete unused category' })
  deleteCategory(@Req() req: any, @Param('id') id: string) {
    return this.productsService.deleteCategory(req.user.companyId, id);
  }

  // ==========================================
  // Brands CRUD (Before :id)
  // ==========================================

  @Get('brands')
  @RequirePermissions('products.read')
  @ApiOperation({ summary: 'List active brands' })
  listBrands(@Req() req: any) {
    return this.productsService.listBrands(req.user.companyId);
  }

  @Post('brands')
  @RequirePermissions('products.write')
  @ApiOperation({ summary: 'Create brand' })
  createBrand(@Req() req: any, @Body() dto: CreateBrandDto) {
    return this.productsService.createBrand(req.user.companyId, dto, req.user.tenantId);
  }

  @Patch('brands/:id')
  @RequirePermissions('products.write')
  @ApiOperation({ summary: 'Update brand' })
  updateBrand(@Req() req: any, @Param('id') id: string, @Body() dto: UpdateBrandDto) {
    return this.productsService.updateBrand(req.user.companyId, id, dto);
  }

  @Delete('brands/:id')
  @RequirePermissions('products.write')
  @ApiOperation({ summary: 'Delete unused brand' })
  deleteBrand(@Req() req: any, @Param('id') id: string) {
    return this.productsService.deleteBrand(req.user.companyId, id);
  }

  // ==========================================
  // Units of Measure CRUD (Before :id)
  // ==========================================

  @Get('units')
  @RequirePermissions('products.read')
  @ApiOperation({ summary: 'List units of measure configured for company' })
  listUnits(@Req() req: any) {
    return this.productsService.listUnits(req.user.companyId);
  }

  @Post('units')
  @RequirePermissions('products.write')
  @ApiOperation({ summary: 'Create unit of measure' })
  createUnit(@Req() req: any, @Body() dto: CreateUnitDto) {
    return this.productsService.createUnit(req.user.companyId, dto, req.user.tenantId);
  }

  @Patch('units/:id')
  @RequirePermissions('products.write')
  @ApiOperation({ summary: 'Update unit of measure' })
  updateUnit(@Req() req: any, @Param('id') id: string, @Body() dto: UpdateUnitDto) {
    return this.productsService.updateUnit(req.user.companyId, id, dto);
  }

  @Delete('units/:id')
  @RequirePermissions('products.write')
  @ApiOperation({ summary: 'Delete unused unit of measure' })
  deleteUnit(@Req() req: any, @Param('id') id: string) {
    return this.productsService.deleteUnit(req.user.companyId, id);
  }

  // ==========================================
  // Parameterized Product Detail, Barcodes & Conversions
  // ==========================================

  @Get(':id')
  @RequirePermissions('products.read')
  @ApiOperation({ summary: 'Get product detail with barcodes, conversions, and warehouse balances' })
  findOne(@Req() req: any, @Param('id') id: string) {
    return this.productsService.findOne(req.user.companyId, id);
  }

  @Patch(':id')
  @RequirePermissions('products.write')
  @ApiOperation({ summary: 'Update product pricing, category, brand, or expiry settings' })
  update(@Req() req: any, @Param('id') id: string, @Body() dto: UpdateProductDto) {
    return this.productsService.update(
      req.user.companyId,
      id,
      dto,
      req.user.userId,
      req.ip,
    );
  }

  @Delete(':id')
  @RequirePermissions('products.write')
  @ApiOperation({ summary: 'Soft-archive a product preserving historical transactions' })
  archive(@Req() req: any, @Param('id') id: string) {
    return this.productsService.archiveProduct(
      req.user.companyId,
      id,
      req.user.userId,
      req.ip,
    );
  }

  @Post(':id/barcodes')
  @RequirePermissions('products.write')
  @ApiOperation({ summary: 'Attach an additional unit-specific barcode to product' })
  addBarcode(@Req() req: any, @Param('id') id: string, @Body() dto: AddBarcodeDto) {
    return this.productsService.addBarcode(req.user.companyId, id, dto);
  }

  @Delete(':id/barcodes/:barcodeId')
  @RequirePermissions('products.write')
  @ApiOperation({ summary: 'Remove product barcode' })
  deleteBarcode(
    @Req() req: any,
    @Param('id') id: string,
    @Param('barcodeId') barcodeId: string,
  ) {
    return this.productsService.deleteBarcode(req.user.companyId, id, barcodeId);
  }

  @Post(':id/conversions')
  @RequirePermissions('products.write')
  @ApiOperation({ summary: 'Add or update a grocery unit conversion rule (e.g. Box = 24 pcs)' })
  upsertConversion(
    @Req() req: any,
    @Param('id') id: string,
    @Body() dto: UpsertConversionDto,
  ) {
    return this.productsService.upsertConversion(req.user.companyId, id, dto, req.user.userId);
  }

  @Delete(':id/conversions/:conversionId')
  @RequirePermissions('products.write')
  @ApiOperation({ summary: 'Delete product unit conversion rule' })
  deleteConversion(
    @Req() req: any,
    @Param('id') id: string,
    @Param('conversionId') conversionId: string,
  ) {
    return this.productsService.deleteConversion(req.user.companyId, id, conversionId);
  }
}
