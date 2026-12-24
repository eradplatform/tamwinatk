import 'package:decimal/decimal.dart';

/// Immutable value object representing a single line item inside the POS cart.
class PosCartItem {
  /// Product UUID
  final String productId;
  /// Unit of measure UUID for this line
  final String unitId;
  /// Display product name
  final String name;
  /// Unit selling price using exact Decimal precision
  final Decimal unitPrice;
  /// Quantity added to the cart
  final Decimal quantity;
  /// Line-level discount amount
  final Decimal discountAmount;
  /// Percentage tax rate (e.g., 15 for 15%)
  final Decimal taxRate;

  /// Constructs a PosCartItem with required pricing and tax fields.
  const PosCartItem({
    required this.productId,
    required this.unitId,
    required this.name,
    required this.unitPrice,
    required this.quantity,
    required this.discountAmount,
    required this.taxRate,
  });

  /// Gross line subtotal before discount and tax (unitPrice * quantity).
  Decimal get lineSubtotal => unitPrice * quantity;
  /// Net taxable line amount after subtracting line discount.
  Decimal get taxableAmount => lineSubtotal - discountAmount;
  /// Line tax rounded to 4 decimal places for exact financial consistency.
  Decimal get taxAmount =>
      (taxableAmount * taxRate * Decimal.parse('0.01')).round(scale: 4);
  /// Final payable line total including tax.
  Decimal get lineTotal => taxableAmount + taxAmount;

  /// Returns a copy of this line item with updated quantity or discount.
  PosCartItem copyWith({Decimal? quantity, Decimal? discountAmount}) {
    // Construct updated PosCartItem keeping unchanged fields
    return PosCartItem(
      productId: productId,
      unitId: unitId,
      name: name,
      unitPrice: unitPrice,
      quantity: quantity ?? this.quantity,
      discountAmount: discountAmount ?? this.discountAmount,
      taxRate: taxRate,
    );
  }
}

/// Immutable split-payment tender record entered during POS checkout.
class PosPaymentEntry {
  /// Payment method: CASH, CARD, WALLET, or CREDIT
  final String method;
  /// Tendered monetary amount
  final Decimal amount;
  /// Optional external authorization or reference number
  final String? referenceNo;

  /// Constructs a PosPaymentEntry record.
  const PosPaymentEntry({
    required this.method,
    required this.amount,
    this.referenceNo,
  });
}

/// Immutable POS register state tracking active lines, discounts, split payments, and held carts.
class PosCartState {
  /// Active cart line items
  final List<PosCartItem> items;
  /// Invoice-wide discount amount
  final Decimal cartDiscount;
  /// List of split payments applied to the current sale
  final List<PosPaymentEntry> payments;
  /// Optional attached customer UUID (required for credit sales)
  final String? customerId;
  /// Optional attached customer display name for POS UI & receipt
  final String? customerName;
  /// Stack of parked/held carts awaiting resumption
  final List<List<PosCartItem>> heldCarts;
  /// True while local checkout persistence is in progress
  final bool isSubmitting;
  /// Receipt number of the most recently completed sale
  final String? lastCompletedInvoice;

  /// Constructs a PosCartState snapshot.
  const PosCartState({
    this.items = const [],
    required this.cartDiscount,
    this.payments = const [],
    this.customerId,
    this.customerName,
    this.heldCarts = const [],
    this.isSubmitting = false,
    this.lastCompletedInvoice,
  });

  /// Creates a clean initial empty cart with zero cart-level discount.
  factory PosCartState.initial() => PosCartState(cartDiscount: Decimal.zero);

  /// Sum of gross line subtotals across all cart items.
  Decimal get subtotal => items.fold(Decimal.zero, (acc, i) => acc + i.lineSubtotal);
  /// Sum of line-level discounts across all cart items.
  Decimal get itemDiscounts => items.fold(Decimal.zero, (acc, i) => acc + i.discountAmount);
  /// Combined item-level and cart-level discounts.
  Decimal get totalDiscount => itemDiscounts + cartDiscount;
  /// Sum of calculated tax across all cart items.
  Decimal get taxTotal => items.fold(Decimal.zero, (acc, i) => acc + i.taxAmount);
  /// Final grand total payable by the customer.
  Decimal get grandTotal => subtotal - totalDiscount + taxTotal;
  /// Total amount allocated to deferred customer credit (CREDIT).
  Decimal get creditTotal => payments
      .where((p) => p.method == 'CREDIT')
      .fold(Decimal.zero, (acc, p) => acc + p.amount);

  /// True when any payment entry uses deferred customer credit.
  bool get hasCreditPayment => payments.any((p) => p.method == 'CREDIT');

  /// Total amount tendered across all split payment entries.
  Decimal get paidTotal => payments.fold(Decimal.zero, (acc, p) => acc + p.amount);

  /// Remaining unpaid balance due (clamped at zero if overpaid).
  Decimal get remainingDue {
    final diff = grandTotal - paidTotal;
    return diff > Decimal.zero ? diff : Decimal.zero;
  }

  /// Cash change owed back to the customer when paidTotal exceeds grandTotal (clamped at zero).
  Decimal get changeDue {
    final diff = paidTotal - grandTotal;
    return diff > Decimal.zero ? diff : Decimal.zero;
  }

  /// Returns an updated PosCartState replacing only the specified fields.
  PosCartState copyWith({
    List<PosCartItem>? items,
    Decimal? cartDiscount,
    List<PosPaymentEntry>? payments,
    String? customerId,
    String? customerName,
    bool clearCustomer = false,
    List<List<PosCartItem>>? heldCarts,
    bool? isSubmitting,
    String? lastCompletedInvoice,
  }) {
    // Construct new immutable cart state
    return PosCartState(
      items: items ?? this.items,
      cartDiscount: cartDiscount ?? this.cartDiscount,
      payments: payments ?? this.payments,
      customerId: clearCustomer ? null : (customerId ?? this.customerId),
      customerName: clearCustomer ? null : (customerName ?? this.customerName),
      heldCarts: heldCarts ?? this.heldCarts,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      lastCompletedInvoice: lastCompletedInvoice ?? this.lastCompletedInvoice,
    );
  }
}
