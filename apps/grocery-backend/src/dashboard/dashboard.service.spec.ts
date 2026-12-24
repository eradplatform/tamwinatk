import { Prisma } from '@prisma/client';
import { DashboardService } from './dashboard.service';

/**
 * Unit test suite for DashboardService verifying real BI analytics aggregation
 * and empty-state safety.
 */
describe('DashboardService', () => {
  let service: DashboardService;
  let prismaMock: any;

  beforeEach(() => {
    prismaMock = {
      salesInvoice: { findMany: jest.fn().mockResolvedValue([]) },
      expenseIncome: { findMany: jest.fn().mockResolvedValue([]) },
      product: { findMany: jest.fn().mockResolvedValue([]), count: jest.fn().mockResolvedValue(0) },
      batch: { findMany: jest.fn().mockResolvedValue([]), count: jest.fn().mockResolvedValue(0) },
      customer: { findMany: jest.fn().mockResolvedValue([]) },
      cashShift: { count: jest.fn().mockResolvedValue(0) },
      branch: { findMany: jest.fn().mockResolvedValue([]) },
      user: { findMany: jest.fn().mockResolvedValue([]) },
    };
    service = new DashboardService(prismaMock);
  });

  it('should return zeroed KPIs and valid series when database has no transactions', async () => {
    const res = await service.getAnalytics('comp-1', { range: '7d' });

    expect(res.kpis.totalRevenue.value).toBe('0.00');
    expect(res.kpis.netProfit.value).toBe('0.00');
    expect(res.kpis.totalSales.value).toBe(0);
    expect(res.revenueSeries.length).toBe(7);
    expect(res.financialSummary.netProfit).toBe('0.00');
  });

  it('should compute accurate revenue, COGS, gross margin, net profit, and payment breakdown', async () => {
    const now = new Date();
    prismaMock.salesInvoice.findMany
      .mockResolvedValueOnce([
        {
          id: 'inv-1',
          branchId: 'br-1',
          createdBy: 'u-1',
          isReturn: false,
          totalAmount: new Prisma.Decimal('150.00'),
          createdAt: now,
          payments: [
            { method: 'CASH', amount: new Prisma.Decimal('100.00') },
            { method: 'CARD', amount: new Prisma.Decimal('50.00') },
          ],
          items: [
            {
              productId: 'p-1',
              quantity: new Prisma.Decimal('2'),
              totalAmount: new Prisma.Decimal('150.00'),
              product: {
                name: 'Olive Oil',
                nameAr: 'زيت زيتون',
                sku: 'OIL-1',
                costPrice: new Prisma.Decimal('40.00'),
                category: { name: 'Oils', nameAr: 'زيوت' },
              },
            },
          ],
        },
      ])
      .mockResolvedValueOnce([
        {
          isReturn: false,
          totalAmount: new Prisma.Decimal('100.00'),
          createdAt: new Date(now.getTime() - 10 * 86400000),
          items: [],
        },
      ]);

    prismaMock.expenseIncome.findMany
      .mockResolvedValueOnce([{ amount: new Prisma.Decimal('20.00') }])
      .mockResolvedValueOnce([]);

    prismaMock.product.findMany.mockResolvedValue([
      {
        id: 'p-1',
        name: 'Olive Oil',
        nameAr: 'زيت زيتون',
        sku: 'OIL-1',
        costPrice: new Prisma.Decimal('40.00'),
        minStockLevel: new Prisma.Decimal('5'),
        stockBalances: [{ quantity: new Prisma.Decimal('3') }],
      },
    ]);

    prismaMock.customer.findMany.mockResolvedValue([{ balance: new Prisma.Decimal('45.00') }]);
    prismaMock.cashShift.count.mockResolvedValue(1);
    prismaMock.user.findMany.mockResolvedValue([
      { id: 'u-1', fullName: 'Admin', fullNameAr: 'مدير', username: 'admin' },
    ]);
    prismaMock.branch.findMany.mockResolvedValue([
      {
        id: 'br-1',
        name: 'Main Branch',
        nameAr: 'الفرع الرئيسي',
        warehouses: [{ stockBalances: [{ quantity: new Prisma.Decimal('3') }] }],
      },
    ]);

    const res = await service.getAnalytics('comp-1', { range: '7d' });

    expect(res.kpis.totalRevenue.value).toBe('150.00');
    expect(res.kpis.totalRevenue.changePercent).toBe(50);
    // Gross profit = 150 - (2 * 40) = 70; Net profit = 70 - 20 = 50
    expect(res.financialSummary.cogs).toBe('80.00');
    expect(res.financialSummary.grossProfit).toBe('70.00');
    expect(res.financialSummary.netProfit).toBe('50.00');
    expect(res.kpis.lowStockProducts.value).toBe(1);
    expect(res.kpis.outstandingCustomerDebts.value).toBe('45.00');
    expect(res.kpis.openCashSessions.value).toBe(1);
    expect(res.salesByPaymentMethod).toHaveLength(2);
    expect(res.topProducts[0].name).toBe('Olive Oil');
  });
});
