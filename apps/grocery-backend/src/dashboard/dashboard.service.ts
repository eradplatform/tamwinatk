import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';

export interface AnalyticsQueryParams {
  range?: string;
  branchId?: string;
  from?: string;
  to?: string;
}

/**
 * Service generating real-time KPI summaries, period-over-period BI analytics,
 * operational reports, and CSV exports directly from PostgreSQL.
 */
@Injectable()
export class DashboardService {
  /**
   * Injects PrismaService for aggregate reporting queries.
   */
  constructor(private readonly prisma: PrismaService) {}

  /**
   * Resolves current and equal-length previous date windows from range/from/to parameters.
   */
  private resolveDateWindows(params: AnalyticsQueryParams) {
    const now = new Date();
    let start: Date;
    let end: Date = new Date(now);
    end.setHours(23, 59, 59, 999);

    if (params.range === 'custom' && params.from && params.to) {
      start = new Date(params.from);
      start.setHours(0, 0, 0, 0);
      end = new Date(params.to);
      end.setHours(23, 59, 59, 999);
    } else if (params.range === 'today') {
      start = new Date(now);
      start.setHours(0, 0, 0, 0);
    } else if (params.range === '7d') {
      start = new Date(now);
      start.setDate(start.getDate() - 6);
      start.setHours(0, 0, 0, 0);
    } else if (params.range === '90d') {
      start = new Date(now);
      start.setDate(start.getDate() - 89);
      start.setHours(0, 0, 0, 0);
    } else {
      // Default 30d window
      start = new Date(now);
      start.setDate(start.getDate() - 29);
      start.setHours(0, 0, 0, 0);
    }

    const durationMs = Math.max(end.getTime() - start.getTime() + 1, 86400000);
    const prevEnd = new Date(start.getTime() - 1);
    const prevStart = new Date(prevEnd.getTime() - durationMs + 1);

    return { start, end, prevStart, prevEnd };
  }

  /**
   * Computes percentage change between current and previous Decimal values.
   */
  private pctChange(current: Prisma.Decimal, previous: Prisma.Decimal): number {
    if (previous.equals(0)) {
      return current.gt(0) ? 100 : 0;
    }
    return Number(current.minus(previous).div(previous.abs()).mul(100).toFixed(1));
  }

  /**
   * Computes today's revenue, order count, active product count, expiring batch count,
   * and open cashier shift count for the authenticated company (legacy summary endpoint).
   */
  async getSummary(companyId: string) {
    const startOfDay = new Date();
    startOfDay.setHours(0, 0, 0, 0);

    const expiryCutoff = new Date();
    expiryCutoff.setDate(expiryCutoff.getDate() + 30);

    const [todaySales, totalProducts, expiringBatchesCount, openShiftsCount] = await Promise.all([
      this.prisma.salesInvoice.findMany({
        where: {
          branch: { companyId },
          isHeld: false,
          isReturn: false,
          createdAt: { gte: startOfDay },
        },
        select: { totalAmount: true },
      }),
      this.prisma.product.count({ where: { companyId, isActive: true } }),
      this.prisma.batch.count({
        where: {
          product: { companyId },
          expiryDate: { lte: expiryCutoff },
          quantity: { gt: 0 },
        },
      }),
      this.prisma.cashShift.count({
        where: { cashRegister: { branch: { companyId } }, status: 'OPEN' },
      }),
    ]);

    const dailyRevenue = todaySales.reduce(
      (sum, inv) => sum.plus(new Prisma.Decimal(inv.totalAmount)),
      new Prisma.Decimal(0),
    );

    return {
      dailyRevenue: dailyRevenue.toString(),
      dailyOrdersCount: todaySales.length,
      totalProducts,
      expiringBatchesCount,
      openShiftsCount,
    };
  }

  /**
   * Generates comprehensive real-DB Business Intelligence analytics including 10 KPIs with
   * period-over-period % comparisons, revenue trends, payment/cashier/product/category breakdowns,
   * inventory valuation/alerts, financial P&L summary, and multi-branch comparison.
   */
  async getAnalytics(companyId: string, params: AnalyticsQueryParams) {
    const { start, end, prevStart, prevEnd } = this.resolveDateWindows(params);
    const branchFilter = params.branchId ? { id: params.branchId } : undefined;
    const invoiceBranchFilter = params.branchId ? { branchId: params.branchId } : { branch: { companyId } };

    const expiryCutoff = new Date();
    expiryCutoff.setDate(expiryCutoff.getDate() + 30);

    const [
      currentInvoices,
      previousInvoices,
      currentExpenses,
      previousExpenses,
      products,
      expiringBatches,
      customersWithDebt,
      openShiftsCount,
      branches,
      users,
    ] = await Promise.all([
      this.prisma.salesInvoice.findMany({
        where: {
          ...invoiceBranchFilter,
          branch: { companyId },
          isHeld: false,
          status: { not: 'CANCELLED' },
          createdAt: { gte: start, lte: end },
        },
        include: {
          items: { include: { product: { include: { category: true } } } },
          payments: true,
        },
        orderBy: { createdAt: 'asc' },
      }),
      this.prisma.salesInvoice.findMany({
        where: {
          ...invoiceBranchFilter,
          branch: { companyId },
          isHeld: false,
          status: { not: 'CANCELLED' },
          createdAt: { gte: prevStart, lte: prevEnd },
        },
        include: {
          items: { include: { product: true } },
        },
      }),
      this.prisma.expenseIncome.findMany({
        where: {
          branch: { companyId, ...(branchFilter ?? {}) },
          type: 'EXPENSE',
          occurredAt: { gte: start, lte: end },
        },
      }),
      this.prisma.expenseIncome.findMany({
        where: {
          branch: { companyId, ...(branchFilter ?? {}) },
          type: 'EXPENSE',
          occurredAt: { gte: prevStart, lte: prevEnd },
        },
      }),
      this.prisma.product.findMany({
        where: { companyId, isActive: true },
        include: {
          category: true,
          stockBalances: params.branchId
            ? { where: { warehouse: { branchId: params.branchId } } }
            : true,
        },
      }),
      this.prisma.batch.findMany({
        where: {
          product: { companyId },
          ...(params.branchId ? { warehouse: { branchId: params.branchId } } : {}),
          expiryDate: { lte: expiryCutoff },
          quantity: { gt: 0 },
        },
        include: { product: true, warehouse: true },
        orderBy: { expiryDate: 'asc' },
        take: 15,
      }),
      this.prisma.customer.findMany({
        where: { companyId, balance: { gt: 0 } },
        select: { balance: true },
      }),
      this.prisma.cashShift.count({
        where: {
          cashRegister: { branch: { companyId, ...(branchFilter ?? {}) } },
          status: 'OPEN',
        },
      }),
      this.prisma.branch.findMany({
        where: { companyId, isActive: true },
        include: {
          warehouses: { include: { stockBalances: true } },
        },
      }),
      this.prisma.user.findMany({
        where: { companyId },
        select: { id: true, fullName: true, fullNameAr: true, username: true },
      }),
    ]);

    // Aggregate current period sales, COGS, payments, cashiers, products, and categories
    let curRevenue = new Prisma.Decimal(0);
    let curCogs = new Prisma.Decimal(0);
    let curOrders = 0;

    const paymentMap = new Map<string, { amount: Prisma.Decimal; count: number }>();
    const cashierMap = new Map<string, { orders: number; revenue: Prisma.Decimal }>();
    const productMap = new Map<
      string,
      { name: string; nameAr: string | null; sku: string; units: Prisma.Decimal; revenue: Prisma.Decimal; profit: Prisma.Decimal }
    >();
    const categoryMap = new Map<string, { name: string; nameAr: string | null; revenue: Prisma.Decimal; units: Prisma.Decimal }>();
    const dailyRevenueMap = new Map<string, { revenue: Prisma.Decimal; orders: number }>();
    const branchSalesMap = new Map<string, { revenue: Prisma.Decimal; orders: number }>();

    for (const inv of currentInvoices) {
      const invTotal = new Prisma.Decimal(inv.totalAmount);
      const sign = inv.isReturn ? -1 : 1;

      if (!inv.isReturn) {
        curOrders += 1;
      }
      curRevenue = curRevenue.plus(invTotal.mul(sign));

      const dayKey = inv.createdAt.toISOString().slice(0, 10);
      const dayBucket = dailyRevenueMap.get(dayKey) ?? { revenue: new Prisma.Decimal(0), orders: 0 };
      dayBucket.revenue = dayBucket.revenue.plus(invTotal.mul(sign));
      if (!inv.isReturn) dayBucket.orders += 1;
      dailyRevenueMap.set(dayKey, dayBucket);

      const brBucket = branchSalesMap.get(inv.branchId) ?? { revenue: new Prisma.Decimal(0), orders: 0 };
      brBucket.revenue = brBucket.revenue.plus(invTotal.mul(sign));
      if (!inv.isReturn) brBucket.orders += 1;
      branchSalesMap.set(inv.branchId, brBucket);

      const cashierBucket = cashierMap.get(inv.createdBy) ?? { orders: 0, revenue: new Prisma.Decimal(0) };
      if (!inv.isReturn) cashierBucket.orders += 1;
      cashierBucket.revenue = cashierBucket.revenue.plus(invTotal.mul(sign));
      cashierMap.set(inv.createdBy, cashierBucket);

      for (const p of inv.payments) {
        const payAmt = new Prisma.Decimal(p.amount).mul(sign);
        const payBucket = paymentMap.get(p.method) ?? { amount: new Prisma.Decimal(0), count: 0 };
        payBucket.amount = payBucket.amount.plus(payAmt);
        if (!inv.isReturn) payBucket.count += 1;
        paymentMap.set(p.method, payBucket);
      }

      for (const item of inv.items) {
        const qty = new Prisma.Decimal(item.quantity).mul(sign);
        const lineRev = new Prisma.Decimal(item.totalAmount).mul(sign);
        const unitCost = new Prisma.Decimal(item.product.costPrice);
        const lineCost = unitCost.mul(qty);
        const lineProfit = lineRev.minus(lineCost);

        curCogs = curCogs.plus(lineCost);

        const prodBucket = productMap.get(item.productId) ?? {
          name: item.product.name,
          nameAr: item.product.nameAr,
          sku: item.product.sku,
          units: new Prisma.Decimal(0),
          revenue: new Prisma.Decimal(0),
          profit: new Prisma.Decimal(0),
        };
        prodBucket.units = prodBucket.units.plus(qty);
        prodBucket.revenue = prodBucket.revenue.plus(lineRev);
        prodBucket.profit = prodBucket.profit.plus(lineProfit);
        productMap.set(item.productId, prodBucket);

        const catName = item.product.category?.name ?? 'Uncategorized';
        const catNameAr = item.product.category?.nameAr ?? 'غير مصنف';
        const catBucket = categoryMap.get(catName) ?? {
          name: catName,
          nameAr: catNameAr,
          revenue: new Prisma.Decimal(0),
          units: new Prisma.Decimal(0),
        };
        catBucket.revenue = catBucket.revenue.plus(lineRev);
        catBucket.units = catBucket.units.plus(qty);
        categoryMap.set(catName, catBucket);
      }
    }

    // Aggregate previous period revenue, COGS, and daily buckets for comparison
    let prevRevenue = new Prisma.Decimal(0);
    let prevCogs = new Prisma.Decimal(0);
    let prevOrders = 0;
    const prevDailyList: Prisma.Decimal[] = [];
    const prevDayBuckets = new Map<string, Prisma.Decimal>();

    for (const inv of previousInvoices) {
      const sign = inv.isReturn ? -1 : 1;
      const amt = new Prisma.Decimal(inv.totalAmount).mul(sign);
      prevRevenue = prevRevenue.plus(amt);
      if (!inv.isReturn) prevOrders += 1;

      const dayKey = inv.createdAt.toISOString().slice(0, 10);
      prevDayBuckets.set(dayKey, (prevDayBuckets.get(dayKey) ?? new Prisma.Decimal(0)).plus(amt));

      for (const item of inv.items) {
        const qty = new Prisma.Decimal(item.quantity).mul(sign);
        prevCogs = prevCogs.plus(new Prisma.Decimal(item.product.costPrice).mul(qty));
      }
    }
    for (const val of prevDayBuckets.values()) {
      prevDailyList.push(val);
    }

    const curExpenseTotal = currentExpenses.reduce(
      (s, e) => s.plus(new Prisma.Decimal(e.amount)),
      new Prisma.Decimal(0),
    );
    const prevExpenseTotal = previousExpenses.reduce(
      (s, e) => s.plus(new Prisma.Decimal(e.amount)),
      new Prisma.Decimal(0),
    );

    const curGrossProfit = curRevenue.minus(curCogs);
    const prevGrossProfit = prevRevenue.minus(prevCogs);
    const curNetProfit = curGrossProfit.minus(curExpenseTotal);
    const prevNetProfit = prevGrossProfit.minus(prevExpenseTotal);

    const curAov = curOrders > 0 ? curRevenue.div(curOrders) : new Prisma.Decimal(0);
    const prevAov = prevOrders > 0 ? prevRevenue.div(prevOrders) : new Prisma.Decimal(0);

    const curMargin = curRevenue.gt(0) ? curGrossProfit.div(curRevenue).mul(100) : new Prisma.Decimal(0);
    const prevMargin = prevRevenue.gt(0) ? prevGrossProfit.div(prevRevenue).mul(100) : new Prisma.Decimal(0);

    // Inventory valuation & low stock alerts
    let totalValuation = new Prisma.Decimal(0);
    const lowStockItems: Array<{
      productId: string;
      name: string;
      nameAr: string | null;
      sku: string;
      stockQty: string;
      minStockLevel: string;
    }> = [];

    for (const prod of products) {
      const qty = prod.stockBalances.reduce(
        (s, b) => s.plus(new Prisma.Decimal(b.quantity)),
        new Prisma.Decimal(0),
      );
      totalValuation = totalValuation.plus(qty.mul(new Prisma.Decimal(prod.costPrice)));
      const minLvl = new Prisma.Decimal(prod.minStockLevel);
      if (qty.lte(minLvl)) {
        lowStockItems.push({
          productId: prod.id,
          name: prod.name,
          nameAr: prod.nameAr,
          sku: prod.sku,
          stockQty: qty.toFixed(2),
          minStockLevel: minLvl.toFixed(2),
        });
      }
    }

    const outstandingDebtTotal = customersWithDebt.reduce(
      (s, c) => s.plus(new Prisma.Decimal(c.balance)),
      new Prisma.Decimal(0),
    );

    // Build contiguous daily series across current window
    const revenueSeries: Array<{ date: string; revenue: number; previousRevenue: number; orders: number }> = [];
    const cursor = new Date(start);
    let idx = 0;
    while (cursor <= end) {
      const key = cursor.toISOString().slice(0, 10);
      const dayData = dailyRevenueMap.get(key);
      const prevVal = prevDailyList[idx] ?? new Prisma.Decimal(0);
      revenueSeries.push({
        date: key,
        revenue: Number((dayData?.revenue ?? new Prisma.Decimal(0)).toFixed(2)),
        previousRevenue: Number(prevVal.toFixed(2)),
        orders: dayData?.orders ?? 0,
      });
      cursor.setDate(cursor.getDate() + 1);
      idx += 1;
    }

    const userMap = new Map(users.map((u) => [u.id, u]));
    const productList = Array.from(productMap.entries()).map(([productId, v]) => ({
      productId,
      name: v.name,
      nameAr: v.nameAr,
      sku: v.sku,
      unitsSold: Number(v.units.toFixed(2)),
      revenue: Number(v.revenue.toFixed(2)),
      profit: Number(v.profit.toFixed(2)),
    }));
    const sortedByRev = [...productList].sort((a, b) => b.revenue - a.revenue);

    return {
      period: {
        range: params.range ?? '30d',
        from: start.toISOString(),
        to: end.toISOString(),
      },
      kpis: {
        totalRevenue: {
          value: curRevenue.toFixed(2),
          previousValue: prevRevenue.toFixed(2),
          changePercent: this.pctChange(curRevenue, prevRevenue),
        },
        netProfit: {
          value: curNetProfit.toFixed(2),
          previousValue: prevNetProfit.toFixed(2),
          changePercent: this.pctChange(curNetProfit, prevNetProfit),
        },
        totalSales: {
          value: curOrders,
          previousValue: prevOrders,
          changePercent: this.pctChange(new Prisma.Decimal(curOrders), new Prisma.Decimal(prevOrders)),
        },
        averageOrderValue: {
          value: curAov.toFixed(2),
          previousValue: prevAov.toFixed(2),
          changePercent: this.pctChange(curAov, prevAov),
        },
        grossProfitMargin: {
          value: curMargin.toFixed(1),
          previousValue: prevMargin.toFixed(1),
          changePercent: Number(curMargin.minus(prevMargin).toFixed(1)),
        },
        totalProducts: {
          value: products.length,
          previousValue: products.length,
          changePercent: 0,
        },
        lowStockProducts: {
          value: lowStockItems.length,
          previousValue: lowStockItems.length,
          changePercent: 0,
        },
        expiringProducts: {
          value: expiringBatches.length,
          previousValue: expiringBatches.length,
          changePercent: 0,
        },
        outstandingCustomerDebts: {
          value: outstandingDebtTotal.toFixed(2),
          previousValue: outstandingDebtTotal.toFixed(2),
          changePercent: 0,
        },
        openCashSessions: {
          value: openShiftsCount,
          previousValue: openShiftsCount,
          changePercent: 0,
        },
      },
      revenueSeries,
      salesByPaymentMethod: Array.from(paymentMap.entries()).map(([method, v]) => ({
        method,
        amount: Number(v.amount.toFixed(2)),
        count: v.count,
      })),
      salesByCashier: Array.from(cashierMap.entries()).map(([userId, v]) => {
        const user = userMap.get(userId);
        return {
          userId,
          name: user?.fullName ?? user?.username ?? 'Cashier',
          nameAr: user?.fullNameAr ?? user?.fullName ?? 'كاشير',
          orders: v.orders,
          revenue: Number(v.revenue.toFixed(2)),
        };
      }),
      topProducts: sortedByRev.slice(0, 5),
      leastProducts: [...sortedByRev].reverse().slice(0, 5),
      categoryPerformance: Array.from(categoryMap.values())
        .map((c) => ({
          category: c.name,
          categoryAr: c.nameAr,
          revenue: Number(c.revenue.toFixed(2)),
          unitsSold: Number(c.units.toFixed(2)),
        }))
        .sort((a, b) => b.revenue - a.revenue),
      inventoryAnalytics: {
        totalValuation: totalValuation.toFixed(2),
        lowStockItems: lowStockItems.slice(0, 10),
        expiringBatches: expiringBatches.map((b) => ({
          batchId: b.id,
          batchNumber: b.batchNumber,
          productName: b.product.name,
          productNameAr: b.product.nameAr,
          warehouseName: b.warehouse.name,
          quantity: b.quantity.toString(),
          expiryDate: b.expiryDate?.toISOString() ?? null,
        })),
      },
      financialSummary: {
        revenue: curRevenue.toFixed(2),
        cogs: curCogs.toFixed(2),
        grossProfit: curGrossProfit.toFixed(2),
        expenses: curExpenseTotal.toFixed(2),
        netProfit: curNetProfit.toFixed(2),
      },
      branchPerformance: branches.map((b) => {
        const sales = branchSalesMap.get(b.id);
        const stockUnits = b.warehouses.reduce(
          (wSum, w) =>
            wSum.plus(
              w.stockBalances.reduce((bSum, sb) => bSum.plus(new Prisma.Decimal(sb.quantity)), new Prisma.Decimal(0)),
            ),
          new Prisma.Decimal(0),
        );
        return {
          branchId: b.id,
          name: b.name,
          nameAr: b.nameAr,
          revenue: Number((sales?.revenue ?? new Prisma.Decimal(0)).toFixed(2)),
          orders: sales?.orders ?? 0,
          stockUnits: Number(stockUnits.toFixed(2)),
        };
      }),
    };
  }
}
