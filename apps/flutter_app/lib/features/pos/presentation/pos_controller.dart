import 'dart:convert';
import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/providers/workspace_provider.dart';
import '../../../core/sync/sync_engine.dart';
import '../../auth/presentation/auth_provider.dart';
import '../../products/domain/product_entity.dart';
import '../domain/pos_cart_state.dart';

/// Riverpod Notifier managing POS cart items, discounts, split payments,
/// held carts, and offline-first checkout persistence.
class PosCartNotifier extends Notifier<PosCartState> {
  /// Initializes an empty POS cart state.
  @override
  PosCartState build() => PosCartState.initial();

  /// Adds a product to the active cart or increments its quantity by 1 if already present.
  void addProduct(ProductEntity product, {String? unitId}) {
    final resolvedUnitId = unitId ?? product.baseUnitId ?? 'base-unit';
    // Check whether this product is already in the cart
    final idx = state.items.indexWhere((i) => i.productId == product.id);
    if (idx >= 0) {
      // Clone list and increment existing line quantity by 1
      final updated = [...state.items];
      updated[idx] = updated[idx].copyWith(quantity: updated[idx].quantity + Decimal.one);
      state = state.copyWith(items: updated);
    } else {
      // Append new cart line item initialized with quantity 1
      state = state.copyWith(
        items: [
          ...state.items,
          PosCartItem(
            productId: product.id,
            unitId: resolvedUnitId,
            name: product.name,
            unitPrice: product.salePrice,
            quantity: Decimal.one,
            discountAmount: Decimal.zero,
            taxRate: product.taxRate,
          ),
        ],
      );
    }
  }

  /// Adjusts a cart line's quantity by [delta], removing the line if quantity drops to <= 0.
  void updateQuantity(String productId, Decimal delta) {
    final updated = <PosCartItem>[];
    // Rebuild item list applying delta to matching productId
    for (final item in state.items) {
      if (item.productId == productId) {
        final nextQty = item.quantity + delta;
        // Retain line only while quantity remains positive
        if (nextQty > Decimal.zero) {
          updated.add(item.copyWith(quantity: nextQty));
        }
      } else {
        updated.add(item);
      }
    }
    state = state.copyWith(items: updated);
  }

  /// Sets an exact quantity for [productId], removing the line if [quantity] <= 0.
  void setQuantity(String productId, Decimal quantity) {
    if (quantity <= Decimal.zero) {
      state = state.copyWith(
        items: state.items.where((i) => i.productId != productId).toList(),
      );
      return;
    }
    state = state.copyWith(
      items: [
        for (final item in state.items)
          if (item.productId == productId) item.copyWith(quantity: quantity) else item,
      ],
    );
  }

  /// Clears all items, discounts, and payments from the active cart.
  void clearCart() {
    state = PosCartState.initial().copyWith(
      heldCarts: state.heldCarts,
      lastCompletedInvoice: state.lastCompletedInvoice,
    );
  }

  /// Sets an invoice-wide discount amount on the active cart.
  void applyCartDiscount(Decimal discount) {
    // Update cartDiscount in state
    state = state.copyWith(cartDiscount: discount);
  }

  /// Appends a split payment tender entry (CASH, CARD, WALLET, or CREDIT) to the cart.
  void addPayment(String method, Decimal amount, {String? referenceNo}) {
    // Append new payment entry to existing split payments
    state = state.copyWith(
      payments: [
        ...state.payments,
        PosPaymentEntry(method: method, amount: amount, referenceNo: referenceNo),
      ],
    );
  }

  /// Attaches or clears the customer for the active sale (required for CREDIT sales).
  void setCustomer({String? customerId, String? customerName}) {
    if (customerId == null || customerId.isEmpty) {
      state = state.copyWith(clearCustomer: true);
    } else {
      state = state.copyWith(customerId: customerId, customerName: customerName);
    }
  }

  /// Clears all entered split payment entries from the active cart.
  void clearPayments() {
    // Reset payments list to empty
    state = state.copyWith(payments: []);
  }

  /// Parks the active cart items into the held carts queue and resets the current register screen.
  void holdCurrentCart() {
    // Ignore hold request when cart has no items
    if (state.items.isEmpty) return;
    // Save active items to heldCarts and reset cart state
    state = state.copyWith(
      heldCarts: [...state.heldCarts, state.items],
      items: [],
      payments: [],
      cartDiscount: Decimal.zero,
    );
  }

  /// Restores a previously held cart by index back into the active cart.
  void resumeHeldCart(int index) {
    // Guard against out-of-range held cart index
    if (index < 0 || index >= state.heldCarts.length) return;
    // Pop selected held cart and restore its items
    final held = [...state.heldCarts];
    final restored = held.removeAt(index);
    state = state.copyWith(items: restored, heldCarts: held);
  }

  Future<({String? branchId, String? warehouseId})> _resolveBranchAndWarehouse(
    Dio dio,
  ) async {
    String? branchId = ref.read(selectedBranchIdProvider);
    if (branchId == null || branchId.isEmpty) {
      final workspace = ref.read(workspaceInfoProvider).valueOrNull;
      if (workspace != null && workspace.branches.isNotEmpty) {
        final mainBranch = workspace.branches.where((b) => b.isMain).firstOrNull;
        branchId = (mainBranch ?? workspace.branches.first).id;
      }
    }
    branchId ??= ref.read(authProvider).branchId;

    String? warehouseId;
    try {
      final res = await dio.get('/warehouses');
      final list = res.data is List
          ? res.data as List<dynamic>
          : ((res.data as Map<String, dynamic>?)?['items'] as List<dynamic>? ?? []);
      final warehouses = list.whereType<Map<String, dynamic>>().toList();
      if (warehouses.isNotEmpty) {
        final byBranch = branchId != null
            ? warehouses.where((w) => w['branchId']?.toString() == branchId).firstOrNull
            : null;
        final picked = byBranch ?? warehouses.first;
        warehouseId = picked['id']?.toString();
        branchId ??= picked['branchId']?.toString();
      }
    } catch (_) {
      // Offline: warehouseId may be unavailable until sync
    }
    return (branchId: branchId, warehouseId: warehouseId);
  }

  /// Online-first with offline outbox fallback:
  /// generates unique invoice & idempotency key, posts to POST /sales when online
  /// (updating stock & customer credit ledger immediately), or queues in Drift outbox offline.
  Future<String> checkoutOfflineFirst({String? notes, DateTime? dueDate}) async {
    // Prevent checking out an empty cart
    if (state.items.isEmpty) {
      throw StateError('Cart is empty');
    }
    if (state.hasCreditPayment && (state.customerId == null || state.customerId!.isEmpty)) {
      throw StateError('Customer is required for credit sales');
    }
    // Lock checkout button during persistence
    state = state.copyWith(isSubmitting: true);

    try {
      final dio = ref.read(dioProvider);
      final loc = await _resolveBranchAndWarehouse(dio);
      final idempotencyKey = const Uuid().v4();
      final invoiceNumber = 'POS-${DateTime.now().millisecondsSinceEpoch}';

      final payloadMap = <String, dynamic>{
        if (loc.branchId != null) 'branchId': loc.branchId,
        if (loc.warehouseId != null) 'warehouseId': loc.warehouseId,
        'invoiceNumber': invoiceNumber,
        'idempotencyKey': idempotencyKey,
        'cartDiscountAmount': state.cartDiscount.toStringAsFixed(4),
        if (state.customerId != null && state.customerId!.isNotEmpty)
          'customerId': state.customerId,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        if (dueDate != null) 'dueDate': dueDate.toIso8601String(),
        'items': state.items
            .map((i) => {
                  'productId': i.productId,
                  'unitId': i.unitId,
                  'quantity': i.quantity.toString(),
                  'unitPrice': i.unitPrice.toStringAsFixed(4),
                  'discountAmount': i.discountAmount.toStringAsFixed(4),
                  'taxAmount': i.taxAmount.toStringAsFixed(4),
                })
            .toList(),
        'payments': state.payments
            .map((p) => {
                  'method': p.method,
                  'amount': p.amount.toStringAsFixed(4),
                  if (p.referenceNo != null && p.referenceNo!.isNotEmpty)
                    'referenceNo': p.referenceNo,
                })
            .toList(),
      };

      bool persistedOnline = false;
      if (loc.branchId != null && loc.warehouseId != null) {
        try {
          await dio.post('/sales', data: payloadMap);
          persistedOnline = true;
        } on DioException catch (e) {
          final status = e.response?.statusCode;
          // Surface 4xx business/validation errors (e.g. CREDIT_LIMIT_EXCEEDED, BALANCE_FROZEN)
          if (status != null && status >= 400 && status < 500) {
            final data = e.response?.data;
            final msg = (data is Map && data['message'] != null)
                ? data['message'].toString()
                : (e.message ?? 'Unable to complete sale');
            throw StateError(msg);
          }
          // Network or 5xx error -> fall back to durable Drift outbox
        }
      }

      if (!persistedOnline) {
        // Persist in durable Drift outbox so /sync/push replays with same idempotencyKey
        final outboxPayload = Map<String, dynamic>.from(payloadMap)
          ..['subtotal'] = state.subtotal.toString()
          ..['discountAmount'] = state.totalDiscount.toString()
          ..['taxAmount'] = state.taxTotal.toString()
          ..['totalAmount'] = state.grandTotal.toString()
          ..['paidAmount'] = state.paidTotal.toString();
        await ref.read(syncStatusProvider.notifier).enqueueOutbox(
              entityType: 'POS_SALE',
              entityId: invoiceNumber,
              payload: jsonDecode(jsonEncode(outboxPayload)) as Map<String, dynamic>,
            );
      }

      // Reset active cart while preserving held carts and recording last invoice number
      state = PosCartState.initial().copyWith(
        heldCarts: state.heldCarts,
        lastCompletedInvoice: invoiceNumber,
      );
      return invoiceNumber;
    } catch (e) {
      state = state.copyWith(isSubmitting: false);
      rethrow;
    }
  }
}

/// Global Riverpod provider for POS cart state and checkout actions.
final posCartProvider = NotifierProvider<PosCartNotifier, PosCartState>(
  PosCartNotifier.new,
);
