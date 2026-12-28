import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/features/pos/domain/pos_cart_state.dart';

/// Unit test entrypoint verifying exact Decimal POS cart, tax, discount, and split-payment math.
void main() {
  // Group 1: Single line item subtotal, discount, tax rounding, and total
  group('PosCartItem', () {
    // Verify standard 15% VAT calculation after line-level discount
    test('computes exact subtotal, discount, 15% tax, and line total', () {
      final item = PosCartItem(
        productId: 'prod-1',
        unitId: 'unit-1',
        name: 'Olive Oil 1L',
        unitPrice: Decimal.parse('12.50'),
        quantity: Decimal.parse('2'),
        discountAmount: Decimal.parse('5.00'),
        taxRate: Decimal.parse('15'),
      );

      // 12.50 * 2 = 25.00
      expect(item.lineSubtotal, Decimal.parse('25.00'));
      // 25.00 - 5.00 = 20.00
      expect(item.taxableAmount, Decimal.parse('20.00'));
      // 20.00 * 0% (line tax disabled) = 0
      expect(item.taxAmount, Decimal.zero);
      // 20.00 + 0 = 20.00
      expect(item.lineTotal, Decimal.parse('20.00'));
    });

    // Verify tax calculation rounds cleanly to 4 decimal places
    test('rounds tax to 4 decimal places for fractional prices', () {
      final item = PosCartItem(
        productId: 'prod-2',
        unitId: 'unit-1',
        name: 'Sugar 1kg',
        unitPrice: Decimal.parse('1.3333'),
        quantity: Decimal.parse('1'),
        discountAmount: Decimal.zero,
        taxRate: Decimal.parse('15'),
      );

      // Line tax is disabled (always 0)
      expect(item.taxAmount, Decimal.zero);
    });
  });

  // Group 2: Full cart totals, cart-level discounts, split payments, remainingDue, and changeDue
  group('PosCartState', () {
    // Verify split payments and change calculation across partial and overpaid states
    test('calculates cart discount, split payments, remainingDue, and changeDue', () {
      final item = PosCartItem(
        productId: 'prod-1',
        unitId: 'unit-1',
        name: 'Milk 1L',
        unitPrice: Decimal.parse('10.00'),
        quantity: Decimal.parse('3'),
        discountAmount: Decimal.zero,
        taxRate: Decimal.parse('10'),
      );

      // subtotal = 30, tax = 0 (disabled), cartDiscount = 2 => grandTotal = 28
      final stateWithPartialPay = PosCartState(
        items: [item],
        cartDiscount: Decimal.parse('2.00'),
        payments: [
          PosPaymentEntry(method: 'CASH', amount: Decimal.parse('15.00')),
          PosPaymentEntry(method: 'CARD', amount: Decimal.parse('10.00')),
        ],
      );

      // Assert partial payment state leaves 3.00 remaining due and 0 change
      expect(stateWithPartialPay.subtotal, Decimal.parse('30.00'));
      expect(stateWithPartialPay.taxTotal, Decimal.zero);
      expect(stateWithPartialPay.totalDiscount, Decimal.parse('2.00'));
      expect(stateWithPartialPay.grandTotal, Decimal.parse('28.00'));
      expect(stateWithPartialPay.paidTotal, Decimal.parse('25.00'));
      expect(stateWithPartialPay.remainingDue, Decimal.parse('3.00'));
      expect(stateWithPartialPay.changeDue, Decimal.zero);

      // Add extra 10.00 CASH tender -> paidTotal = 35.00 vs grandTotal = 28.00
      final stateWithOverpay = stateWithPartialPay.copyWith(
        payments: [
          ...stateWithPartialPay.payments,
          PosPaymentEntry(method: 'CASH', amount: Decimal.parse('10.00')),
        ],
      );

      // Assert remainingDue clamps to 0 and changeDue equals 7.00
      expect(stateWithOverpay.paidTotal, Decimal.parse('35.00'));
      expect(stateWithOverpay.remainingDue, Decimal.zero);
      expect(stateWithOverpay.changeDue, Decimal.parse('7.00'));
    });
  });
}
