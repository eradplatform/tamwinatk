import { BadRequestException, Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';

/** Report families supported by the reports workspace. */
export type ReportType =
  | 'sales'
  | 'purchases'
  | 'profit'
  | 'inventory'
  | 'customers'
  | 'suppliers'
  | 'expenses'
  | 'summary';

export const REPORT_TYPES: ReportType[] = [
  'sales',
  'purchases',
  'profit',
  'inventory',
  'customers',
  'suppliers',
  'expenses',
  'summary',
];

interface ReportQuery {
  from?: string;
  to?: string;
  branchId?: string;
  timezone?: string;
  period?: string;
}

/**
 * Builds the eight operational and financial reports (sales, purchases, profit,
 * inventory, customers, suppliers, expenses, financial summary) from live
 * PostgreSQL aggregates, plus RFC-4180 CSV exports.
 */
@Injectable()
export class ReportsService {
  /**
   * Injects PrismaService for scoped report queries.
   */
  constructor(private readonly prisma: PrismaService) {}

  /**
   * Resolves an inclusive [start, end] window; defaults to the last 30 days.
   */
  private resolveRange(query: ReportQuery) {
    const now = new Date();
    let end: Date;
    if (query.to) {
      end = new Date(query.to);
      if (Number.isNaN(end.getTime())) {
        throw new BadRequestException('Invalid "to" date parameter');
      }
      if (!query.to.includes('T')) {
        end.setHours(23, 59, 59, 999);
      }
    } else {
      end = new Date(now);
      end.setHours(23, 59, 59, 999);
    }

    let start: Date;
    if (query.from) {
      start = new Date(query.from);
      if (Number.isNaN(start.getTime())) {
        throw new BadRequestException('Invalid "from" date parameter');
      }
      if (!query.from.includes('T')) {
        start.setHours(0, 0, 0, 0);
      }
    } else {
      start = new Date(end);
      start.setDate(start.getDate() - 29);
      start.setHours(0, 0, 0, 0);
    }

    if (start.getTime() > end.getTime()) {
      throw new BadRequestException('"from" date must not be after "to" date');
    }

    return { start, end };
  }

  /** Converts a Decimal/number/string to a rounded JS number. */
  private n(value: Prisma.Decimal | number | string | null | undefined): number {
    return Number(new Prisma.Decimal(value ?? 0).toFixed(2));
  }

  /** Day key (yyyy-MM-dd) for a date used in series buckets. */
  private dayKey(date: Date): string {
    return date.toISOString().slice(0, 10);
  }

  /**
   * Generates the requested report for one company, optionally scoped to a branch.
   */
  async getReport(companyId: string, type: string, query: ReportQuery = {}) {
    const { start, end } = this.resolveRange(query);
    const period = { from: start.toISOString(), to: end.toISOString() };

    switch (type) {
      case 'sales':
        return this.salesReport(companyId, query.branchId, start, end, period);
      case 'purchases':
        return this.purchasesReport(companyId, query.branchId, start, end, period);
      case 'profit':
        return this.profitReport(companyId, query.branchId, start, end, period);
      case 'inventory':
        return this.inventoryReport(companyId, query.branchId, period);
      case 'customers':
        return this.customersReport(companyId, start, end, period);
      case 'suppliers':
        return this.suppliersReport(companyId, start, end, period);
      case 'expenses':
        return this.expensesReport(companyId, query.branchId, start, end, period);
      case 'summary':
        return this.summaryReport(companyId, query.branchId, start, end, period);
      default:
        return {
          type,
          period,
          summary: {},
          series: [],
          breakdown: [],
          rows: [],
        };
    }
  }

  /** Sales report: net revenue, returns, collections, daily trend, payment mix. */
  private async salesReport(
    companyId: string,
    branchId: string | undefined,
    start: Date,
    end: Date,
    period: { from: string; to: string },
  ) {
    const invoices = await this.prisma.salesInvoice.findMany({
      where: {
        branch: { companyId, ...(branchId ? { id: branchId } : {}) },
        isHeld: false,
        status: { not: 'CANCELLED' },
        createdAt: { gte: start, lte: end },
      },
      include: {
        customer: { select: { name: true, nameAr: true } },
        items: { include: { product: { select: { name: true, nameAr: true, sku: true } } } },
        payments: true,
      },
      orderBy: { createdAt: 'desc' },
    });

    let gross = new Prisma.Decimal(0);
    let returns = new Prisma.Decimal(0);
    let paid = new Prisma.Decimal(0);
    let tax = new Prisma.Decimal(0);
    let discount = new Prisma.Decimal(0);
    let invoiceCount = 0;
    let returnCount = 0;

    const daily = new Map<string, { value: number; orders: number }>();
    const payments = new Map<string, number>();
    const products = new Map<string, { label: string; labelAr: string; sku: string; qty: number; revenue: number }>();

    for (const inv of invoices) {
      const sign = inv.isReturn ? -1 : 1;
      const total = new Prisma.Decimal(inv.totalAmount);
      if (inv.isReturn) {
        returns = returns.plus(total);
        returnCount += 1;
      } else {
        gross = gross.plus(total);
        invoiceCount += 1;
      }
      paid = paid.plus(new Prisma.Decimal(inv.paidAmount).mul(sign));
      tax = tax.plus(new Prisma.Decimal(inv.taxAmount).mul(sign));
      discount = discount.plus(new Prisma.Decimal(inv.discountAmount).mul(sign));

      const key = this.dayKey(inv.createdAt);
      const bucket = daily.get(key) ?? { value: 0, orders: 0 };
      bucket.value = Number((bucket.value + this.n(total.mul(sign))).toFixed(2));
      if (!inv.isReturn) bucket.orders += 1;
      daily.set(key, bucket);

      for (const p of inv.payments) {
        payments.set(p.method, Number(((payments.get(p.method) ?? 0) + this.n(p.amount) * sign).toFixed(2)));
      }

      for (const item of inv.items) {
        const bucket = products.get(item.productId) ?? {
          label: item.product.name,
          labelAr: item.product.nameAr ?? item.product.name,
          sku: item.product.sku,
          qty: 0,
          revenue: 0,
        };
        bucket.qty = Number((bucket.qty + this.n(item.quantity) * sign).toFixed(2));
        bucket.revenue = Number((bucket.revenue + this.n(item.totalAmount) * sign).toFixed(2));
        products.set(item.productId, bucket);
      }
    }

    const net = gross.minus(returns);

    return {
      type: 'sales',
      period,
      summary: {
        netSales: this.n(net),
        grossSales: this.n(gross),
        returns: this.n(returns),
        collected: this.n(paid),
        outstanding: Math.max(0, this.n(net.minus(paid))),
        tax: this.n(tax),
        discount: this.n(discount),
        invoices: invoiceCount,
        returnCount,
        averageInvoice: invoiceCount > 0 ? this.n(net.div(invoiceCount)) : 0,
      },
      series: this.fillDailySeries(daily, start, end),
      breakdown: Array.from(payments.entries())
        .map(([method, value]) => ({ label: method, labelAr: method, value }))
        .sort((a, b) => b.value - a.value),
      rows: invoices.map((inv) => ({
        reference: inv.invoiceNumber,
        date: inv.createdAt.toISOString(),
        party: inv.customer?.name ?? 'Walk-in',
        partyAr: inv.customer?.nameAr ?? inv.customer?.name ?? 'عميل نقدي',
        kind: inv.isReturn ? 'RETURN' : 'SALE',
        status: inv.status,
        total: this.n(inv.totalAmount),
        paid: this.n(inv.paidAmount),
        remaining: Math.max(0, this.n(new Prisma.Decimal(inv.totalAmount).minus(inv.paidAmount))),
      })),
    };
  }

  /** Purchases report: net purchases, returns, payables, daily trend, supplier mix. */
  private async purchasesReport(
    companyId: string,
    branchId: string | undefined,
    start: Date,
    end: Date,
    period: { from: string; to: string },
  ) {
    const invoices = await this.prisma.purchaseInvoice.findMany({
      where: {
        branch: { companyId, ...(branchId ? { id: branchId } : {}) },
        status: { not: 'CANCELLED' },
        createdAt: { gte: start, lte: end },
      },
      include: {
        supplier: { select: { name: true, nameAr: true } },
        items: { include: { product: { select: { name: true, nameAr: true, sku: true } } } },
      },
      orderBy: { createdAt: 'desc' },
    });

    let gross = new Prisma.Decimal(0);
    let returns = new Prisma.Decimal(0);
    let paid = new Prisma.Decimal(0);
    let tax = new Prisma.Decimal(0);
    let invoiceCount = 0;
    let returnCount = 0;

    const daily = new Map<string, { value: number; orders: number }>();
    const suppliers = new Map<string, number>();
    const products = new Map<string, { label: string; labelAr: string; sku: string; qty: number; cost: number }>();

    for (const inv of invoices) {
      const sign = inv.isReturn ? -1 : 1;
      const total = new Prisma.Decimal(inv.totalAmount);
      if (inv.isReturn) {
        returns = returns.plus(total);
        returnCount += 1;
      } else {
        gross = gross.plus(total);
        invoiceCount += 1;
      }
      paid = paid.plus(new Prisma.Decimal(inv.paidAmount).mul(sign));
      tax = tax.plus(new Prisma.Decimal(inv.taxAmount).mul(sign));

      const key = this.dayKey(inv.createdAt);
      const bucket = daily.get(key) ?? { value: 0, orders: 0 };
      bucket.value = Number((bucket.value + this.n(total.mul(sign))).toFixed(2));
      if (!inv.isReturn) bucket.orders += 1;
      daily.set(key, bucket);

      const supplierBucket = suppliers.get(inv.supplierId) ?? 0;
      suppliers.set(inv.supplierId, Number((supplierBucket + this.n(total.mul(sign))).toFixed(2)));

      for (const item of inv.items) {
        const bucket = products.get(item.productId) ?? {
          label: item.product.name,
          labelAr: item.product.nameAr ?? item.product.name,
          sku: item.product.sku,
          qty: 0,
          cost: 0,
        };
        bucket.qty = Number((bucket.qty + this.n(item.quantity) * sign).toFixed(2));
        bucket.cost = Number((bucket.cost + this.n(item.totalAmount) * sign).toFixed(2));
        products.set(item.productId, bucket);
      }
    }

    const net = gross.minus(returns);
    const supplierNames = await this.prisma.supplier.findMany({
      where: { id: { in: Array.from(suppliers.keys()) } },
      select: { id: true, name: true, nameAr: true },
    });
    const supplierNameMap = new Map(supplierNames.map((s) => [s.id, s]));

    return {
      type: 'purchases',
      period,
      summary: {
        netPurchases: this.n(net),
        grossPurchases: this.n(gross),
        returns: this.n(returns),
        paid: this.n(paid),
        payables: this.n(net.minus(paid)),
        tax: this.n(tax),
        invoices: invoiceCount,
        returnCount,
        averageInvoice: invoiceCount > 0 ? this.n(net.div(invoiceCount)) : 0,
      },
      series: this.fillDailySeries(daily, start, end),
      breakdown: Array.from(suppliers.entries())
        .map(([id, value]) => {
          const supplier = supplierNameMap.get(id);
          return {
            label: supplier?.name ?? id,
            labelAr: supplier?.nameAr ?? supplier?.name ?? id,
            value,
          };
        })
        .sort((a, b) => b.value - a.value)
        .slice(0, 10),
      rows: invoices.map((inv) => ({
        reference: inv.invoiceNumber,
        date: inv.createdAt.toISOString(),
        party: inv.supplier.name,
        partyAr: inv.supplier.nameAr ?? inv.supplier.name,
        kind: inv.isReturn ? 'RETURN' : 'PURCHASE',
        status: inv.status,
        total: this.n(inv.totalAmount),
        paid: this.n(inv.paidAmount),
        remaining: Math.max(0, this.n(new Prisma.Decimal(inv.totalAmount).minus(inv.paidAmount))),
      })),
    };
  }

  /** Profit report: revenue vs COGS snapshot vs expenses, by day and by product. */
  private async profitReport(
    companyId: string,
    branchId: string | undefined,
    start: Date,
    end: Date,
    period: { from: string; to: string },
  ) {
    const [sales, expenses] = await Promise.all([
      this.prisma.salesInvoice.findMany({
        where: {
          branch: { companyId, ...(branchId ? { id: branchId } : {}) },
          isHeld: false,
          status: { not: 'CANCELLED' },
          createdAt: { gte: start, lte: end },
        },
        include: { items: { include: { product: { select: { name: true, nameAr: true, sku: true, costPrice: true } } } } },
      }),
      this.prisma.expenseIncome.findMany({
        where: {
          branch: { companyId, ...(branchId ? { id: branchId } : {}) },
          occurredAt: { gte: start, lte: end },
        },
      }),
    ]);

    let revenue = new Prisma.Decimal(0);
    let cogs = new Prisma.Decimal(0);
    let otherIncome = new Prisma.Decimal(0);
    let expenseTotal = new Prisma.Decimal(0);

    const dailyRevenue = new Map<string, number>();
    const dailyProfit = new Map<string, number>();
    const products = new Map<string, { label: string; labelAr: string; sku: string; qty: number; revenue: number; cogs: number }>();

    for (const inv of sales) {
      const sign = inv.isReturn ? -1 : 1;
      const key = this.dayKey(inv.createdAt);
      const invTotal = new Prisma.Decimal(inv.totalAmount).mul(sign);
      revenue = revenue.plus(invTotal);
      dailyRevenue.set(key, Number(((dailyRevenue.get(key) ?? 0) + this.n(invTotal)).toFixed(2)));

      let invCogs = new Prisma.Decimal(0);
      for (const item of inv.items) {
        const qty = new Prisma.Decimal(item.quantity).mul(sign);
        const lineCost = new Prisma.Decimal(item.product.costPrice).mul(qty);
        invCogs = invCogs.plus(lineCost);
        const bucket = products.get(item.productId) ?? {
          label: item.product.name,
          labelAr: item.product.nameAr ?? item.product.name,
          sku: item.product.sku,
          qty: 0,
          revenue: 0,
          cogs: 0,
        };
        bucket.qty = Number((bucket.qty + this.n(qty)).toFixed(2));
        bucket.revenue = Number((bucket.revenue + this.n(item.totalAmount) * sign).toFixed(2));
        bucket.cogs = Number((bucket.cogs + this.n(lineCost)).toFixed(2));
        products.set(item.productId, bucket);
      }
      cogs = cogs.plus(invCogs);
      const invProfit = invTotal.minus(invCogs);
      dailyProfit.set(key, Number(((dailyProfit.get(key) ?? 0) + this.n(invProfit)).toFixed(2)));
    }

    for (const entry of expenses) {
      const amount = new Prisma.Decimal(entry.amount);
      if (entry.type === 'INCOME') {
        otherIncome = otherIncome.plus(amount);
      } else {
        expenseTotal = expenseTotal.plus(amount);
        const key = this.dayKey(entry.occurredAt);
        dailyProfit.set(key, Number(((dailyProfit.get(key) ?? 0) - this.n(amount)).toFixed(2)));
      }
    }

    const grossProfit = revenue.minus(cogs);
    const netProfit = grossProfit.plus(otherIncome).minus(expenseTotal);
    const margin = revenue.gt(0) ? Number(grossProfit.div(revenue).mul(100).toFixed(1)) : 0;

    const series: Array<{ date: string; value: number; secondary: number }> = [];
    const cursor = new Date(start);
    while (cursor <= end) {
      const key = this.dayKey(cursor);
      series.push({
        date: key,
        value: dailyRevenue.get(key) ?? 0,
        secondary: dailyProfit.get(key) ?? 0,
      });
      cursor.setDate(cursor.getDate() + 1);
    }

    const productRows = Array.from(products.values()).map((p) => {
      const profit = Number((p.revenue - p.cogs).toFixed(2));
      return {
        product: p.label,
        productAr: p.labelAr,
        sku: p.sku,
        qty: p.qty,
        revenue: p.revenue,
        cogs: p.cogs,
        profit,
        margin: p.revenue > 0 ? Number(((profit / p.revenue) * 100).toFixed(1)) : 0,
      };
    });

    return {
      type: 'profit',
      period,
      summary: {
        revenue: this.n(revenue),
        cogs: this.n(cogs),
        grossProfit: this.n(grossProfit),
        expenses: this.n(expenseTotal),
        otherIncome: this.n(otherIncome),
        netProfit: this.n(netProfit),
        margin,
      },
      series,
      breakdown: productRows
        .slice()
        .sort((a, b) => b.profit - a.profit)
        .slice(0, 10)
        .map((p) => ({ label: p.product, labelAr: p.productAr, value: p.profit })),
      rows: productRows.sort((a, b) => b.profit - a.profit),
    };
  }

  /** Inventory report: valuation at cost and retail, by product and warehouse. */
  private async inventoryReport(
    companyId: string,
    branchId: string | undefined,
    period: { from: string; to: string },
  ) {
    const products = await this.prisma.product.findMany({
      where: { companyId, isActive: true },
      include: {
        stockBalances: {
          where: branchId ? { warehouse: { branchId } } : {},
          include: { warehouse: { select: { name: true, nameAr: true } } },
        },
      },
      orderBy: { name: 'asc' },
    });

    let totalUnits = new Prisma.Decimal(0);
    let costValue = new Prisma.Decimal(0);
    let retailValue = new Prisma.Decimal(0);
    let lowStockCount = 0;
    let outOfStockCount = 0;
    const warehouses = new Map<string, { label: string; labelAr: string; value: number }>();

    const rows: Array<Record<string, unknown>> = [];

    for (const product of products) {
      const qty = product.stockBalances.reduce(
        (sum, b) => sum.plus(new Prisma.Decimal(b.quantity)),
        new Prisma.Decimal(0),
      );
      const minStock = new Prisma.Decimal(product.minStockLevel);
      if (qty.lte(0)) outOfStockCount += 1;
      else if (qty.lte(minStock)) lowStockCount += 1;

      totalUnits = totalUnits.plus(qty);
      costValue = costValue.plus(qty.mul(new Prisma.Decimal(product.costPrice)));
      retailValue = retailValue.plus(qty.mul(new Prisma.Decimal(product.salePrice)));

      for (const balance of product.stockBalances) {
        const bQty = new Prisma.Decimal(balance.quantity);
        const key = balance.warehouseId;
        const bucket = warehouses.get(key) ?? {
          label: balance.warehouse.name,
          labelAr: balance.warehouse.nameAr ?? balance.warehouse.name,
          value: 0,
        };
        bucket.value = Number((bucket.value + this.n(bQty.mul(new Prisma.Decimal(product.costPrice)))).toFixed(2));
        warehouses.set(key, bucket);

        rows.push({
          product: product.name,
          productAr: product.nameAr ?? product.name,
          sku: product.sku,
          warehouse: balance.warehouse.name,
          warehouseAr: balance.warehouse.nameAr ?? balance.warehouse.name,
          qty: this.n(bQty),
          cost: this.n(product.costPrice),
          costValue: this.n(bQty.mul(new Prisma.Decimal(product.costPrice))),
          retailValue: this.n(bQty.mul(new Prisma.Decimal(product.salePrice))),
          minStock: this.n(minStock),
          status: bQty.lte(0) ? 'OUT' : bQty.lte(minStock) ? 'LOW' : 'OK',
        });
      }

      if (product.stockBalances.length === 0) {
        rows.push({
          product: product.name,
          productAr: product.nameAr ?? product.name,
          sku: product.sku,
          warehouse: '-',
          warehouseAr: '-',
          qty: 0,
          cost: this.n(product.costPrice),
          costValue: 0,
          retailValue: 0,
          minStock: this.n(minStock),
          status: 'OUT',
        });
      }
    }

    return {
      type: 'inventory',
      period,
      summary: {
        products: products.length,
        warehouses: warehouses.size,
        totalUnits: this.n(totalUnits),
        costValue: this.n(costValue),
        retailValue: this.n(retailValue),
        potentialProfit: this.n(retailValue.minus(costValue)),
        lowStock: lowStockCount,
        outOfStock: outOfStockCount,
      },
      series: [],
      breakdown: Array.from(warehouses.values()).sort((a, b) => b.value - a.value),
      rows,
    };
  }

  /** Customers report: receivables, credit limits, loyalty, top debtors. */
  private async customersReport(
    companyId: string,
    start: Date,
    end: Date,
    period: { from: string; to: string },
  ) {
    const customers = await this.prisma.customer.findMany({
      where: { companyId },
      include: { group: { select: { name: true, nameAr: true } } },
      orderBy: { name: 'asc' },
    });

    let receivables = new Prisma.Decimal(0);
    let creditLimits = new Prisma.Decimal(0);
    let loyalty = new Prisma.Decimal(0);
    let activeCount = 0;
    let frozenCount = 0;

    for (const c of customers) {
      const balance = new Prisma.Decimal(c.balance);
      if (balance.gt(0)) receivables = receivables.plus(balance);
      creditLimits = creditLimits.plus(new Prisma.Decimal(c.creditLimit));
      loyalty = loyalty.plus(new Prisma.Decimal(c.loyaltyPoints));
      if (c.isActive) activeCount += 1;
      if (c.isBalanceFrozen) frozenCount += 1;
    }

    const payments = await this.prisma.customerTransaction.aggregate({
      where: {
        customer: { companyId },
        type: 'CUSTOMER_PAYMENT',
        createdAt: { gte: start, lte: end },
      },
      _sum: { amount: true },
      _count: true,
    });

    const rows = customers.map((c) => ({
      code: c.code,
      customer: c.name,
      customerAr: c.nameAr ?? c.name,
      phone: c.phone ?? '-',
      group: c.group?.name ?? '-',
      groupAr: c.group?.nameAr ?? c.group?.name ?? '-',
      balance: this.n(c.balance),
      creditLimit: this.n(c.creditLimit),
      loyalty: this.n(c.loyaltyPoints),
      status: c.isActive ? 'ACTIVE' : 'INACTIVE',
    }));

    return {
      type: 'customers',
      period,
      summary: {
        customers: customers.length,
        activeCustomers: activeCount,
        frozenAccounts: frozenCount,
        receivables: this.n(receivables),
        creditLimits: this.n(creditLimits),
        loyaltyPoints: this.n(loyalty),
        paymentsCollected: this.n(new Prisma.Decimal(payments._sum.amount ?? 0).abs()),
        paymentCount: payments._count,
      },
      series: [],
      breakdown: rows
        .filter((r) => r.balance > 0)
        .sort((a, b) => b.balance - a.balance)
        .slice(0, 10)
        .map((r) => ({ label: r.customer, labelAr: r.customerAr, value: r.balance })),
      rows,
    };
  }

  /** Suppliers report: payables, purchase volume, payments in period. */
  private async suppliersReport(
    companyId: string,
    start: Date,
    end: Date,
    period: { from: string; to: string },
  ) {
    const suppliers = await this.prisma.supplier.findMany({
      where: { companyId },
      include: {
        purchases: {
          where: { status: { not: 'CANCELLED' }, createdAt: { gte: start, lte: end } },
          select: { totalAmount: true, isReturn: true },
        },
        payments: {
          where: { createdAt: { gte: start, lte: end } },
          select: { amount: true },
        },
      },
      orderBy: { name: 'asc' },
    });

    let payables = new Prisma.Decimal(0);
    let purchaseTotal = new Prisma.Decimal(0);
    let paymentsTotal = new Prisma.Decimal(0);
    let activeCount = 0;

    const rows = suppliers.map((s) => {
      if (s.isActive) activeCount += 1;
      if (new Prisma.Decimal(s.balance).gt(0)) payables = payables.plus(new Prisma.Decimal(s.balance));

      const purchases = s.purchases.reduce(
        (sum, p) => sum.plus(new Prisma.Decimal(p.totalAmount).mul(p.isReturn ? -1 : 1)),
        new Prisma.Decimal(0),
      );
      const supplierPayments = s.payments.reduce(
        (sum, p) => sum.plus(new Prisma.Decimal(p.amount)),
        new Prisma.Decimal(0),
      );
      purchaseTotal = purchaseTotal.plus(purchases);
      paymentsTotal = paymentsTotal.plus(supplierPayments);

      return {
        code: s.code,
        supplier: s.name,
        supplierAr: s.nameAr ?? s.name,
        phone: s.phone ?? '-',
        balance: this.n(s.balance),
        purchases: this.n(purchases),
        payments: this.n(supplierPayments),
        invoiceCount: s.purchases.length,
        status: s.isActive ? 'ACTIVE' : 'INACTIVE',
      };
    });

    return {
      type: 'suppliers',
      period,
      summary: {
        suppliers: suppliers.length,
        activeSuppliers: activeCount,
        payables: this.n(payables),
        purchases: this.n(purchaseTotal),
        payments: this.n(paymentsTotal),
      },
      series: [],
      breakdown: rows
        .filter((r) => r.balance > 0)
        .sort((a, b) => b.balance - a.balance)
        .slice(0, 10)
        .map((r) => ({ label: r.supplier, labelAr: r.supplierAr, value: r.balance })),
      rows,
    };
  }

  /** Expenses report: expenses, income, daily trend, distribution by GL account. */
  private async expensesReport(
    companyId: string,
    branchId: string | undefined,
    start: Date,
    end: Date,
    period: { from: string; to: string },
  ) {
    const [entries, accounts] = await Promise.all([
      this.prisma.expenseIncome.findMany({
        where: {
          branch: { companyId, ...(branchId ? { id: branchId } : {}) },
          occurredAt: { gte: start, lte: end },
        },
        orderBy: { occurredAt: 'desc' },
      }),
      this.prisma.account.findMany({
        where: { companyId },
        select: { id: true, name: true, nameAr: true, code: true },
      }),
    ]);

    const accountMap = new Map(accounts.map((a) => [a.id, a]));
    let expenses = new Prisma.Decimal(0);
    let income = new Prisma.Decimal(0);
    const daily = new Map<string, { value: number; orders: number }>();
    const byAccount = new Map<string, number>();

    for (const entry of entries) {
      const amount = new Prisma.Decimal(entry.amount);
      const account = accountMap.get(entry.accountId);
      const label = account?.name ?? entry.accountId;
      if (entry.type === 'INCOME') {
        income = income.plus(amount);
      } else {
        expenses = expenses.plus(amount);
        const key = this.dayKey(entry.occurredAt);
        const bucket = daily.get(key) ?? { value: 0, orders: 0 };
        bucket.value = Number((bucket.value + this.n(amount)).toFixed(2));
        bucket.orders += 1;
        daily.set(key, bucket);
        byAccount.set(label, Number(((byAccount.get(label) ?? 0) + this.n(amount)).toFixed(2)));
      }
    }

    return {
      type: 'expenses',
      period,
      summary: {
        expenses: this.n(expenses),
        income: this.n(income),
        net: this.n(income.minus(expenses)),
        entries: entries.length,
        average: entries.length > 0 ? this.n(expenses.div(entries.length)) : 0,
      },
      series: this.fillDailySeries(daily, start, end),
      breakdown: Array.from(byAccount.entries())
        .map(([label, value]) => {
          const account = accounts.find((a) => a.name === label);
          return { label, labelAr: account?.nameAr ?? label, value };
        })
        .sort((a, b) => b.value - a.value),
      rows: entries.map((entry) => {
        const account = accountMap.get(entry.accountId);
        return {
          date: entry.occurredAt.toISOString(),
          type: entry.type,
          account: account?.name ?? '-',
          accountAr: account?.nameAr ?? account?.name ?? '-',
          description: entry.description,
          amount: this.n(entry.amount),
        };
      }),
    };
  }

  /** Financial summary: income statement, receivables/payables, cash and stock. */
  private async summaryReport(
    companyId: string,
    branchId: string | undefined,
    start: Date,
    end: Date,
    period: { from: string; to: string },
  ) {
    const salesFilter = {
      branch: { companyId, ...(branchId ? { id: branchId } : {}) },
      isHeld: false,
      status: { not: 'CANCELLED' as const },
      createdAt: { gte: start, lte: end },
    };

    const [sales, purchases, entries, customers, suppliers, products] = await Promise.all([
      this.prisma.salesInvoice.findMany({
        where: salesFilter,
        include: { items: { include: { product: { select: { costPrice: true } } } } },
      }),
      this.prisma.purchaseInvoice.findMany({
        where: {
          branch: { companyId, ...(branchId ? { id: branchId } : {}) },
          status: { not: 'CANCELLED' },
          createdAt: { gte: start, lte: end },
        },
        select: { totalAmount: true, isReturn: true, paidAmount: true },
      }),
      this.prisma.expenseIncome.findMany({
        where: {
          branch: { companyId, ...(branchId ? { id: branchId } : {}) },
          occurredAt: { gte: start, lte: end },
        },
        select: { type: true, amount: true },
      }),
      this.prisma.customer.findMany({ where: { companyId }, select: { balance: true } }),
      this.prisma.supplier.findMany({ where: { companyId }, select: { balance: true } }),
      this.prisma.product.findMany({
        where: { companyId, isActive: true },
        include: {
          stockBalances: {
            where: branchId ? { warehouse: { branchId } } : {},
            select: { quantity: true },
          },
        },
      }),
    ]);

    let revenue = new Prisma.Decimal(0);
    let returns = new Prisma.Decimal(0);
    let cogs = new Prisma.Decimal(0);
    let collected = new Prisma.Decimal(0);
    let expenses = new Prisma.Decimal(0);
    let otherIncome = new Prisma.Decimal(0);

    const dailyRevenue = new Map<string, number>();
    const dailyExpense = new Map<string, number>();

    for (const inv of sales) {
      const sign = inv.isReturn ? -1 : 1;
      const total = new Prisma.Decimal(inv.totalAmount);
      if (inv.isReturn) returns = returns.plus(total);
      else revenue = revenue.plus(total);
      collected = collected.plus(new Prisma.Decimal(inv.paidAmount).mul(sign));
      const key = this.dayKey(inv.createdAt);
      dailyRevenue.set(key, Number(((dailyRevenue.get(key) ?? 0) + this.n(total.mul(sign))).toFixed(2)));
      for (const item of inv.items) {
        cogs = cogs.plus(
          new Prisma.Decimal(item.product.costPrice).mul(new Prisma.Decimal(item.quantity)).mul(sign),
        );
      }
    }

    let purchasesTotal = new Prisma.Decimal(0);
    let purchasesPaid = new Prisma.Decimal(0);
    for (const inv of purchases) {
      const sign = inv.isReturn ? -1 : 1;
      purchasesTotal = purchasesTotal.plus(new Prisma.Decimal(inv.totalAmount).mul(sign));
      purchasesPaid = purchasesPaid.plus(new Prisma.Decimal(inv.paidAmount).mul(sign));
    }

    for (const entry of entries) {
      const amount = new Prisma.Decimal(entry.amount);
      if (entry.type === 'INCOME') {
        otherIncome = otherIncome.plus(amount);
      } else {
        expenses = expenses.plus(amount);
      }
    }

    // Expenses are bucketed by occurredAt for an accurate daily trend.
    const expenseRows = await this.prisma.expenseIncome.findMany({
      where: {
        branch: { companyId, ...(branchId ? { id: branchId } : {}) },
        type: 'EXPENSE',
        occurredAt: { gte: start, lte: end },
      },
      select: { occurredAt: true, amount: true },
    });
    for (const entry of expenseRows) {
      const key = this.dayKey(entry.occurredAt);
      dailyExpense.set(key, Number(((dailyExpense.get(key) ?? 0) + this.n(entry.amount)).toFixed(2)));
    }

    let receivables = new Prisma.Decimal(0);
    for (const c of customers) {
      if (new Prisma.Decimal(c.balance).gt(0)) receivables = receivables.plus(new Prisma.Decimal(c.balance));
    }
    let payables = new Prisma.Decimal(0);
    for (const s of suppliers) {
      if (new Prisma.Decimal(s.balance).gt(0)) payables = payables.plus(new Prisma.Decimal(s.balance));
    }

    let stockValue = new Prisma.Decimal(0);
    for (const product of products) {
      const qty = product.stockBalances.reduce(
        (sum, b) => sum.plus(new Prisma.Decimal(b.quantity)),
        new Prisma.Decimal(0),
      );
      stockValue = stockValue.plus(qty.mul(new Prisma.Decimal(product.costPrice)));
    }

    const netRevenue = revenue.minus(returns);
    const grossProfit = netRevenue.minus(cogs);
    const netProfit = grossProfit.plus(otherIncome).minus(expenses);

    const series: Array<{ date: string; value: number; secondary: number }> = [];
    const cursor = new Date(start);
    while (cursor <= end) {
      const key = this.dayKey(cursor);
      series.push({
        date: key,
        value: dailyRevenue.get(key) ?? 0,
        secondary: dailyExpense.get(key) ?? 0,
      });
      cursor.setDate(cursor.getDate() + 1);
    }

    return {
      type: 'summary',
      period,
      summary: {
        revenue: this.n(netRevenue),
        cogs: this.n(cogs),
        grossProfit: this.n(grossProfit),
        expenses: this.n(expenses),
        otherIncome: this.n(otherIncome),
        netProfit: this.n(netProfit),
        purchases: this.n(purchasesTotal),
        purchasesPaid: this.n(purchasesPaid),
        collected: this.n(collected),
        receivables: this.n(receivables),
        payables: this.n(payables),
        stockValue: this.n(stockValue),
        cashPosition: this.n(collected.minus(purchasesPaid).minus(expenses)),
      },
      series,
      breakdown: [
        { key: 'Revenue', label: 'Revenue', labelAr: 'الإيرادات', value: this.n(netRevenue) },
        { key: 'Cogs', label: 'Cost of Goods Sold', labelAr: 'تكلفة البضاعة المباعة', value: this.n(cogs) },
        { key: 'GrossProfit', label: 'Gross Profit', labelAr: 'الربح الإجمالي', value: this.n(grossProfit) },
        { key: 'Expenses', label: 'Expenses', labelAr: 'المصروفات', value: this.n(expenses) },
        { key: 'OtherIncome', label: 'Other Income', labelAr: 'إيرادات أخرى', value: this.n(otherIncome) },
        { key: 'NetProfit', label: 'Net Profit', labelAr: 'صافي الربح', value: this.n(netProfit) },
      ],
      rows: [
        { key: 'Revenue', amount: this.n(netRevenue) },
        { key: 'Cogs', amount: this.n(cogs) },
        { key: 'GrossProfit', amount: this.n(grossProfit) },
        { key: 'Expenses', amount: this.n(expenses) },
        { key: 'OtherIncome', amount: this.n(otherIncome) },
        { key: 'NetProfit', amount: this.n(netProfit) },
        { key: 'Purchases', amount: this.n(purchasesTotal) },
        { key: 'Receivables', amount: this.n(receivables) },
        { key: 'Payables', amount: this.n(payables) },
        { key: 'StockValue', amount: this.n(stockValue) },
      ],
    };
  }

  /** Fills a contiguous daily series from a date -> amount map. */
  private fillDailySeries(
    daily: Map<string, { value: number; orders: number }>,
    start: Date,
    end: Date,
  ) {
    const series: Array<{ date: string; value: number; secondary: number }> = [];
    const cursor = new Date(start);
    while (cursor <= end) {
      const key = this.dayKey(cursor);
      const bucket = daily.get(key);
      series.push({
        date: key,
        value: bucket?.value ?? 0,
        secondary: bucket?.orders ?? 0,
      });
      cursor.setDate(cursor.getDate() + 1);
    }
    return series;
  }

  /**
   * Serializes a report's rows into RFC-4180 CSV text.
   */
  async exportCsv(companyId: string, type: string, query: ReportQuery = {}): Promise<string> {
    const report = await this.getReport(companyId, type, query);
    const rows = Array.isArray(report.rows) ? (report.rows as Array<Record<string, unknown>>) : [];
    if (rows.length === 0) {
      const summary = (report.summary ?? {}) as Record<string, unknown>;
      const keys = Object.keys(summary);
      return ['metric,value', ...keys.map((k) => `${JSON.stringify(k)},${JSON.stringify(summary[k] ?? '')}`)].join('\n');
    }
    const headers = Object.keys(rows[0]).filter((k) => typeof rows[0][k] !== 'object');
    const lines = [
      headers.join(','),
      ...rows.map((row) => headers.map((h) => JSON.stringify(row[h] ?? '')).join(',')),
    ];
    return lines.join('\n');
  }
}
