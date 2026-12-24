import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/theme/app_theme.dart';
import 'package:grocery_erp/features/accounting/presentation/accounting_screen.dart';
import 'package:grocery_erp/features/customers/presentation/customers_screen.dart';
import 'package:grocery_erp/features/inventory/domain/inventory_models.dart';
import 'package:grocery_erp/features/inventory/presentation/inventory_screen.dart';
import 'package:grocery_erp/features/purchasing/domain/purchasing_models.dart';
import 'package:grocery_erp/features/purchasing/presentation/purchasing_screen.dart';
import 'package:grocery_erp/features/sales/presentation/sales_screen.dart';

void main() {
  testWidgets('Inventory, Purchasing, Sales, Customers, and Accounting screens render and switch tabs',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Widget wrap(Widget child) => ProviderScope(
          key: UniqueKey(),
          overrides: [
            // Inventory overrides
            inventoryBalancesProvider.overrideWith(
              (ref) async => const [
                StockBalanceRow(
                  id: 'sb-1',
                  productName: 'Fresh Milk 1L',
                  sku: 'SKU-0001',
                  warehouseName: 'Main Warehouse',
                  quantity: 42,
                ),
              ],
            ),
            inventoryBatchesProvider.overrideWith((ref) async => const []),
            expiringBatchesProvider.overrideWith((ref) async => const []),
            inventoryTransfersProvider.overrideWith((ref) async => const []),
            inventoryStocktakesProvider.overrideWith((ref) async => const []),

            // Purchasing overrides
            purchaseOrdersProvider.overrideWith((ref) async => const []),
            purchaseInvoicesProvider.overrideWith((ref) async => const []),
            purchasingSuppliersProvider.overrideWith(
              (ref) async => const [
                PurchasingSupplierOption(
                  id: 'sup-1',
                  name: 'Almarai Distributors',
                  code: 'SUP-01',
                  balance: 250,
                ),
              ],
            ),

            // Sales overrides
            salesInvoicesProvider.overrideWith(
              (ref) async => [
                {
                  'id': 'inv-1',
                  'invoiceNumber': 'INV-1001',
                  'status': 'PAID',
                  'isReturn': false,
                  'totalAmount': '125.50',
                  'paidAmount': '125.50',
                  'customer': {'name': 'Ahmed Hassan'},
                  'items': [],
                },
              ],
            ),
            heldSalesProvider.overrideWith(
              (ref) async => [
                {
                  'id': 'hold-1',
                  'invoiceNumber': 'HOLD-1001',
                  'status': 'DRAFT',
                  'totalAmount': '48.00',
                  'customer': null,
                },
              ],
            ),

            // Customers overrides
            customersDirectoryProvider.overrideWith(
              (ref) async => [
                {
                  'id': 'cust-1',
                  'code': 'CUST-01',
                  'name': 'Ahmed Hassan',
                  'creditLimit': '500.00',
                  'balance': '120.00',
                },
              ],
            ),

            // Accounting overrides
            trialBalanceProvider.overrideWith(
              (ref) async => [
                {
                  'accountId': 'acc-1',
                  'code': '1000',
                  'name': 'Cash on Hand',
                  'type': 'ASSET',
                  'debit': '1400',
                  'credit': '0',
                  'balance': '1400',
                },
              ],
            ),
            journalEntriesProvider.overrideWith((ref) async => const []),
            profitLossProvider.overrideWith(
              (ref) async => {
                'revenue': '1000',
                'expense': '600',
                'netProfit': '400',
                'accounts': [],
              },
            ),
            balanceSheetProvider.overrideWith(
              (ref) async => {
                'assets': {'total': '1400'},
                'liabilities': {'total': '1000'},
                'equity': {'total': '400', 'retainedEarnings': '400'},
                'balanced': true,
              },
            ),
            accountingPeriodsProvider.overrideWith(
              (ref) async => [
                {'id': 'per-1', 'name': '2026-Q4', 'status': 'OPEN'},
              ],
            ),
            expensesIncomeProvider.overrideWith((ref) async => const []),
          ],
          child: MaterialApp(theme: AppTheme.light(), home: Scaffold(body: child)),
        );

    // 1. InventoryScreen
    await tester.pumpWidget(wrap(const InventoryScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Inventory & Warehousing'), findsOneWidget);
    expect(find.text('Fresh Milk 1L'), findsOneWidget);

    // 2. PurchasingScreen
    await tester.pumpWidget(wrap(const PurchasingScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Procurement & Suppliers'), findsOneWidget);
    await tester.tap(find.text('Suppliers'));
    await tester.pumpAndSettle();
    expect(find.text('Almarai Distributors'), findsOneWidget);

    // 3. SalesScreen
    await tester.pumpWidget(wrap(const SalesScreen()));
    await tester.pumpAndSettle();
    expect(find.text('INV-1001'), findsOneWidget);
    await tester.tap(find.text('Held Carts').last);
    await tester.pumpAndSettle();
    expect(find.text('HOLD-1001'), findsOneWidget);

    // 4. CustomersScreen
    await tester.pumpWidget(wrap(const CustomersScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Ahmed Hassan'), findsOneWidget);

    // 5. AccountingScreen
    await tester.pumpWidget(wrap(const AccountingScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Cash on Hand'), findsOneWidget);
    await tester.tap(find.text('Profit & Loss'));
    await tester.pumpAndSettle();
    expect(find.text('Net Profit'), findsOneWidget);
    expect(find.text('400'), findsOneWidget);
    await tester.tap(find.text('Balance Sheet'));
    await tester.pumpAndSettle();
    expect(find.text('BALANCED (Assets = L + E)'), findsOneWidget);
    await tester.tap(find.text('Periods & Expenses'));
    await tester.pumpAndSettle();
    expect(find.text('2026-Q4'), findsOneWidget);
  });
}
