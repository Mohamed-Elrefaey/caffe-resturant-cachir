import 'dart:async';

import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';
import '../../../core/database/tables.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../auth/application/auth_provider.dart';
import '../../invoice/application/receipt_service.dart';
import '../../kitchen/application/kitchen_ticket_service.dart';
import '../../menu/application/menu_providers.dart';
import 'modifier_dialog.dart';

const _uuid = Uuid();

class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key, this.tableId, this.orderId});

  final String? tableId;
  final String? orderId;

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen> {
  String? _orderId;
  int? _orderNumber;
  String? _tableId;
  TablesTbData? _table;

  String? _selectedCategoryId;
  String _search = '';

  List<OrderItem> _items = [];
  final Map<String, List<OrderItemModifier>> _modsCache = {};
  StreamSubscription<List<OrderItem>>? _itemsSub;

  final _customerNameController = TextEditingController();
  final _customerPhoneController = TextEditingController();
  final _notesController = TextEditingController();
  final _taxController = TextEditingController(text: '14');
  final _discountController = TextEditingController(text: '0');
  DiscountType _discountType = DiscountType.fixed;

  PaymentMethod _paymentMethod = PaymentMethod.cash;
  final _cashController = TextEditingController();
  final _cashSplitController = TextEditingController(text: '0');
  final _cardSplitController = TextEditingController(text: '0');

  bool _loadingOrder = false;

  @override
  void initState() {
    super.initState();
    _tableId = widget.tableId;
    _loadExisting();
    if (_tableId != null) {
      ref.read(sectionsTablesDaoProvider).getTable(_tableId!).then((t) {
        if (mounted) setState(() => _table = t);
      });
    }
  }

  @override
  void dispose() {
    _itemsSub?.cancel();
    _customerNameController.dispose();
    _customerPhoneController.dispose();
    _notesController.dispose();
    _taxController.dispose();
    _discountController.dispose();
    _cashController.dispose();
    _cashSplitController.dispose();
    _cardSplitController.dispose();
    super.dispose();
  }

  Future<void> _loadExisting() async {
    final dao = ref.read(ordersDaoProvider);
    Order? existing;
    if (widget.orderId != null) {
      existing = await dao.getOrderById(widget.orderId!);
    } else if (_tableId != null) {
      existing = await dao.getOpenOrderForTable(_tableId!);
    }
    if (existing != null && mounted) {
      setState(() {
        _orderId = existing!.id;
        _orderNumber = existing.orderNumber;
        _tableId = existing.tableId;
        _customerNameController.text = existing.customerName;
        _customerPhoneController.text = existing.customerPhone;
        _notesController.text = existing.notes;
        _discountType = existing.discountType;
        _discountController.text = _discountType == DiscountType.fixed
            ? (existing.discount / 100).toStringAsFixed(2)
            : existing.discount.toString();
        _taxController.text = (existing.tax / 100).toStringAsFixed(0);
      });
      if (_tableId != null && _table == null) {
        final table = await ref
            .read(sectionsTablesDaoProvider)
            .getTable(_tableId!);
        if (mounted) setState(() => _table = table);
      }
      _listenItems();
    }
  }

  Future<void> _ensureOrder() async {
    if (_orderId != null) return;
    setState(() => _loadingOrder = true);
    final dao = ref.read(ordersDaoProvider);
    final auth = ref.read(authProvider);
    final employee = auth.employee!;
    final id = _uuid.v4();
    final orderNumber = await dao.nextOrderNumber();
    await dao.insertOrder(
      OrdersCompanion.insert(
        id: id,
        employeeId: employee.id,
        type: _tableId != null ? OrderType.dineIn : OrderType.takeaway,
        createdAt: DateTime.now().toUtc(),
        tableId: Value(_tableId),
        orderNumber: Value(orderNumber),
      ),
    );
    if (_tableId != null) {
      await ref.read(sectionsTablesDaoProvider).setOccupied(_tableId!, true);
    }
    if (!mounted) return;
    setState(() {
      _orderId = id;
      _orderNumber = orderNumber;
      _loadingOrder = false;
    });
    _listenItems();
  }

  void _listenItems() {
    _itemsSub?.cancel();
    _itemsSub = ref
        .read(ordersDaoProvider)
        .watchItemsForOrder(_orderId!)
        .listen((items) async {
          final dao = ref.read(ordersDaoProvider);
          for (final item in items) {
            if (!_modsCache.containsKey(item.id)) {
              _modsCache[item.id] = await dao.modifiersForItem(item.id);
            }
          }
          if (mounted) setState(() => _items = items);
        });
  }

  int get _subtotal => _items.fold<int>(0, (sum, item) {
    final extra = (_modsCache[item.id] ?? const []).fold<int>(
      0,
      (s, m) => s + m.extraPrice,
    );
    return sum + (item.price + extra) * item.quantity;
  });

  double get _taxPercent => double.tryParse(_taxController.text.trim()) ?? 0;

  int get _taxAmount => (_subtotal * _taxPercent / 100).round();

  double get _discountInput =>
      double.tryParse(_discountController.text.trim()) ?? 0;

  int get _discountAmount {
    if (_discountType == DiscountType.percent) {
      return (_subtotal * _discountInput / 100).round();
    }
    return (_discountInput * 100).round();
  }

  int get _total {
    final t = _subtotal + _taxAmount - _discountAmount;
    return t < 0 ? 0 : t;
  }

  int _parseMoney(String text) =>
      ((double.tryParse(text.trim()) ?? 0) * 100).round();

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.danger),
    );
  }

  Future<void> _addToCart(Product product) async {
    final groups = await ref.read(
      modifierGroupsForProductProvider(product.id).future,
    );
    List<SelectedModifier> mods = const [];
    String notes = '';

    if (groups.isNotEmpty) {
      if (!mounted) return;
      final result = await showModifierDialog(
        context,
        product: product,
        groups: groups,
      );
      if (result == null) return;
      mods = result.modifiers;
      notes = result.notes;
    }

    await _ensureOrder();
    final dao = ref.read(ordersDaoProvider);

    if (groups.isEmpty) {
      final existingCandidates = _items
          .where(
            (i) =>
                i.productId == product.id &&
                !i.sentToKitchen &&
                i.notes.isEmpty,
          )
          .toList();
      if (existingCandidates.isNotEmpty) {
        final item = existingCandidates.first;
        await dao.updateOrderItem(
          OrderItemsCompanion(
            id: Value(item.id),
            quantity: Value(item.quantity + 1),
          ),
        );
        return;
      }
    }

    final itemId = _uuid.v4();
    await dao.insertOrderItem(
      OrderItemsCompanion.insert(
        id: itemId,
        orderId: _orderId!,
        productId: product.id,
        name: product.name,
        price: product.price,
        quantity: const Value(1),
        notes: Value(notes),
      ),
    );
    for (final m in mods) {
      await dao.insertOrderItemModifier(
        OrderItemModifiersCompanion.insert(
          id: _uuid.v4(),
          orderItemId: itemId,
          modifierName: m.name,
          extraPrice: Value(m.extraPrice),
        ),
      );
    }
  }

  Future<void> _changeQuantity(OrderItem item, int delta) async {
    final dao = ref.read(ordersDaoProvider);
    final newQty = item.quantity + delta;
    if (newQty <= 0) {
      await dao.deleteModifiersForItem(item.id);
      await dao.deleteOrderItem(item.id);
      _modsCache.remove(item.id);
      return;
    }
    await dao.updateOrderItem(
      OrderItemsCompanion(id: Value(item.id), quantity: Value(newQty)),
    );
  }

  Future<void> _deleteItem(OrderItem item) async {
    final dao = ref.read(ordersDaoProvider);
    await dao.deleteModifiersForItem(item.id);
    await dao.deleteOrderItem(item.id);
    _modsCache.remove(item.id);
  }

  Future<void> _editItemNotes(OrderItem item) async {
    final controller = TextEditingController(text: item.notes);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('ملاحظات الصنف'),
        content: TextField(
          controller: controller,
          maxLines: 3,
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (result == null) return;
    await ref
        .read(ordersDaoProvider)
        .updateOrderItem(
          OrderItemsCompanion(id: Value(item.id), notes: Value(result)),
        );
  }

  Future<void> _sendToKitchen() async {
    if (_orderId == null) return;
    final pendingItems = _items.where((i) => !i.sentToKitchen).toList();
    if (pendingItems.isEmpty) {
      _showError('لا توجد أصناف جديدة لإرسالها');
      return;
    }
    final dao = ref.read(ordersDaoProvider);
    final sentAt = DateTime.now().toUtc();
    await dao.markItemsSentToKitchen(pendingItems.map((i) => i.id).toList());
    await dao.updateOrder(
      OrdersCompanion(
        id: Value(_orderId!),
        status: const Value(OrderStatus.inKitchen),
      ),
    );

    final auth = ref.read(authProvider);
    final label = _tableId != null
        ? (_table?.name ?? 'صالة')
        : 'تيك أواي${_customerNameController.text.trim().isNotEmpty ? ' - ${_customerNameController.text.trim()}' : ''}';

    await printKitchenTicket(
      orderNumber: _orderNumber ?? 0,
      tableOrCustomerLabel: label,
      waiterName: auth.employee?.name ?? '',
      sentAt: sentAt,
      items: [
        for (final item in pendingItems)
          KitchenTicketItem(
            name: item.name,
            quantity: item.quantity,
            modifiers: (_modsCache[item.id] ?? const [])
                .map((m) => m.modifierName)
                .toList(),
            notes: item.notes,
          ),
      ],
    );

    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('تم الإرسال للمطبخ')));
  }

  Future<void> _saveHold() async {
    if (_orderId == null) {
      context.go('/home');
      return;
    }
    final dao = ref.read(ordersDaoProvider);
    await dao.updateOrder(
      OrdersCompanion(
        id: Value(_orderId!),
        totalAmount: Value(_total),
        discount: Value(_discountAmount),
        discountType: Value(_discountType),
        tax: Value((_taxPercent * 100).round()),
        customerName: Value(_customerNameController.text.trim()),
        customerPhone: Value(_customerPhoneController.text.trim()),
        notes: Value(_notesController.text.trim()),
      ),
    );
    if (!mounted) return;
    context.go('/home');
  }

  Future<void> _printAndPay() async {
    if (_orderId == null || _items.isEmpty) {
      _showError('السلة فارغة');
      return;
    }
    final total = _total;
    int? cashReceived;
    int? cardReceived;

    if (_paymentMethod == PaymentMethod.cash) {
      final received = _cashController.text.trim().isEmpty
          ? total
          : _parseMoney(_cashController.text);
      if (received < total) {
        _showError('المبلغ المستلم أقل من الإجمالي');
        return;
      }
      cashReceived = received;
    } else if (_paymentMethod == PaymentMethod.card) {
      cardReceived = total;
    } else {
      final cash = _parseMoney(_cashSplitController.text);
      final card = _parseMoney(_cardSplitController.text);
      if (cash + card != total) {
        _showError('مجموع الدفع النقدي والبطاقة لا يساوي الإجمالي');
        return;
      }
      cashReceived = cash;
      cardReceived = card;
    }

    final paidAt = DateTime.now().toUtc();
    final dao = ref.read(ordersDaoProvider);
    await dao.updateOrder(
      OrdersCompanion(
        id: Value(_orderId!),
        status: const Value(OrderStatus.paid),
        paidAt: Value(paidAt),
        totalAmount: Value(total),
        discount: Value(_discountAmount),
        discountType: Value(_discountType),
        tax: Value((_taxPercent * 100).round()),
        paymentMethod: Value(_paymentMethod),
        customerName: Value(_customerNameController.text.trim()),
        customerPhone: Value(_customerPhoneController.text.trim()),
        cashReceived: Value(cashReceived),
        cardReceived: Value(cardReceived),
      ),
    );

    if (_tableId != null) {
      await ref.read(sectionsTablesDaoProvider).setOccupied(_tableId!, false);
    }
    final auth = ref.read(authProvider);
    final shift = auth.shift;
    if (shift != null) {
      await ref.read(employeesDaoProvider).incrementShiftSales(shift.id, total);
    }

    final label = _tableId != null
        ? (_table?.name ?? 'صالة')
        : 'تيك أواي${_customerNameController.text.trim().isNotEmpty ? ' - ${_customerNameController.text.trim()}' : ''}';

    await printCustomerReceipt(
      settings: ref.read(settingsProvider),
      receiptNumber: _orderNumber ?? 0,
      dateTime: paidAt,
      cashierName: auth.employee?.name ?? '',
      tableOrCustomerLabel: label,
      items: [
        for (final item in _items)
          ReceiptItem(
            name: item.name,
            quantity: item.quantity,
            unitPrice: item.price,
            lineTotal:
                (item.price +
                    (_modsCache[item.id] ?? const []).fold<int>(
                      0,
                      (s, m) => s + m.extraPrice,
                    )) *
                item.quantity,
            modifiers: (_modsCache[item.id] ?? const [])
                .map(
                  (m) => m.extraPrice > 0
                      ? '${m.modifierName} (+${formatMoney(m.extraPrice)})'
                      : m.modifierName,
                )
                .toList(),
          ),
      ],
      subtotal: _subtotal,
      taxAmount: _taxAmount,
      discountAmount: _discountAmount,
      total: total,
      paymentMethodLabel: _paymentMethodLabel(_paymentMethod),
      cashReceived: cashReceived,
      cardReceived: cardReceived,
    );

    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('تم الدفع بنجاح')));
    context.go('/home');
  }

  String _paymentMethodLabel(PaymentMethod m) {
    switch (m) {
      case PaymentMethod.cash:
        return 'نقدي';
      case PaymentMethod.card:
        return 'بطاقة';
      case PaymentMethod.split:
        return 'مقسم';
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final role = auth.employee?.role;
    final canPay = role != EmployeeRole.waiter;
    final isDineIn = _tableId != null;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyP, control: true): () {
          if (canPay) _printAndPay();
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 6,
                  child: _MenuPane(
                    onProductTap: _addToCart,
                    search: _search,
                    selectedCategoryId: _selectedCategoryId,
                    onSearchChanged: (v) => setState(() => _search = v),
                    onCategoryChanged: (v) =>
                        setState(() => _selectedCategoryId = v),
                  ),
                ),
                Container(width: 1, color: Theme.of(context).dividerColor),
                Expanded(
                  flex: 4,
                  child: _OrderPanel(
                    isDineIn: isDineIn,
                    tableName: _table?.name,
                    orderNumber: _orderNumber,
                    waiterName: auth.employee?.name ?? '',
                    items: _items,
                    modsCache: _modsCache,
                    onQuantityChange: _changeQuantity,
                    onDelete: _deleteItem,
                    onEditNotes: _editItemNotes,
                    subtotal: _subtotal,
                    taxAmount: _taxAmount,
                    discountAmount: _discountAmount,
                    total: _total,
                    taxController: _taxController,
                    discountController: _discountController,
                    discountType: _discountType,
                    onDiscountTypeChanged: (v) =>
                        setState(() => _discountType = v),
                    onRecalc: () => setState(() {}),
                    customerNameController: _customerNameController,
                    customerPhoneController: _customerPhoneController,
                    notesController: _notesController,
                    paymentMethod: _paymentMethod,
                    onPaymentMethodChanged: (v) =>
                        setState(() => _paymentMethod = v),
                    cashController: _cashController,
                    cashSplitController: _cashSplitController,
                    cardSplitController: _cardSplitController,
                    canPay: canPay,
                    loading: _loadingOrder,
                    onSendToKitchen: _sendToKitchen,
                    onSaveHold: _saveHold,
                    onPrintAndPay: _printAndPay,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuPane extends ConsumerWidget {
  const _MenuPane({
    required this.onProductTap,
    required this.search,
    required this.selectedCategoryId,
    required this.onSearchChanged,
    required this.onCategoryChanged,
  });

  final ValueChanged<Product> onProductTap;
  final String search;
  final String? selectedCategoryId;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String?> onCategoryChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesAsync = ref.watch(activeCategoriesProvider);

    final productsAsync = search.trim().isNotEmpty
        ? ref.watch(allActiveProductsProvider)
        : (selectedCategoryId == null
              ? ref.watch(allActiveProductsProvider)
              : ref.watch(productsByCategoryProvider(selectedCategoryId!)));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'ابحث عن صنف...',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: onSearchChanged,
          ),
        ),
        SizedBox(
          height: 48,
          child: categoriesAsync.when(
            data: (categories) => ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: const Text('الكل'),
                    selected: selectedCategoryId == null,
                    onSelected: (_) => onCategoryChanged(null),
                  ),
                ),
                for (final cat in categories)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      avatar: Text(cat.icon),
                      label: Text(cat.name),
                      selected: selectedCategoryId == cat.id,
                      onSelected: (_) => onCategoryChanged(cat.id),
                    ),
                  ),
              ],
            ),
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
          ),
        ),
        const Gap(8),
        Expanded(
          child: productsAsync.when(
            data: (products) {
              final filtered = search.trim().isEmpty
                  ? products
                  : products
                        .where(
                          (p) => p.name.toLowerCase().contains(
                            search.trim().toLowerCase(),
                          ),
                        )
                        .toList();
              if (filtered.isEmpty) {
                return const Center(child: Text('لا توجد أصناف'));
              }
              return GridView.builder(
                padding: const EdgeInsets.all(12),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.95,
                ),
                itemCount: filtered.length,
                itemBuilder: (context, i) => _ProductCard(
                  product: filtered[i],
                  onTap: () => onProductTap(filtered[i]),
                ),
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('خطأ: $e')),
          ),
        ),
      ],
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.onTap});

  final Product product;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Center(
                  child: Icon(
                    Icons.fastfood_outlined,
                    size: 36,
                    color: AppColors.gold,
                  ),
                ),
              ),
              Text(
                product.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const Gap(4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    formatMoney(product.price),
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: AppColors.gold),
                  ),
                  if (product.preparationTime > 0)
                    Text(
                      '${product.preparationTime}د',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrderPanel extends StatelessWidget {
  const _OrderPanel({
    required this.isDineIn,
    required this.tableName,
    required this.orderNumber,
    required this.waiterName,
    required this.items,
    required this.modsCache,
    required this.onQuantityChange,
    required this.onDelete,
    required this.onEditNotes,
    required this.subtotal,
    required this.taxAmount,
    required this.discountAmount,
    required this.total,
    required this.taxController,
    required this.discountController,
    required this.discountType,
    required this.onDiscountTypeChanged,
    required this.onRecalc,
    required this.customerNameController,
    required this.customerPhoneController,
    required this.notesController,
    required this.paymentMethod,
    required this.onPaymentMethodChanged,
    required this.cashController,
    required this.cashSplitController,
    required this.cardSplitController,
    required this.canPay,
    required this.loading,
    required this.onSendToKitchen,
    required this.onSaveHold,
    required this.onPrintAndPay,
  });

  final bool isDineIn;
  final String? tableName;
  final int? orderNumber;
  final String waiterName;
  final List<OrderItem> items;
  final Map<String, List<OrderItemModifier>> modsCache;
  final void Function(OrderItem, int) onQuantityChange;
  final void Function(OrderItem) onDelete;
  final void Function(OrderItem) onEditNotes;
  final int subtotal;
  final int taxAmount;
  final int discountAmount;
  final int total;
  final TextEditingController taxController;
  final TextEditingController discountController;
  final DiscountType discountType;
  final ValueChanged<DiscountType> onDiscountTypeChanged;
  final VoidCallback onRecalc;
  final TextEditingController customerNameController;
  final TextEditingController customerPhoneController;
  final TextEditingController notesController;
  final PaymentMethod paymentMethod;
  final ValueChanged<PaymentMethod> onPaymentMethodChanged;
  final TextEditingController cashController;
  final TextEditingController cashSplitController;
  final TextEditingController cardSplitController;
  final bool canPay;
  final bool loading;
  final VoidCallback onSendToKitchen;
  final VoidCallback onSaveHold;
  final VoidCallback onPrintAndPay;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Chip(label: Text(isDineIn ? 'صالة' : 'تيك أواي')),
              const Gap(8),
              if (isDineIn && tableName != null)
                Text(
                  tableName!,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              const Spacer(),
              if (orderNumber != null)
                Text(
                  'طلب #$orderNumber',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
            ],
          ),
        ),
        if (!isDineIn)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: customerNameController,
                    decoration: const InputDecoration(labelText: 'اسم العميل'),
                  ),
                ),
                const Gap(8),
                Expanded(
                  child: TextField(
                    controller: customerPhoneController,
                    decoration: const InputDecoration(labelText: 'رقم الهاتف'),
                    keyboardType: TextInputType.phone,
                  ),
                ),
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ExpansionTile(
              title: const Text('بيانات العميل (اختياري)'),
              tilePadding: EdgeInsets.zero,
              children: [
                TextField(
                  controller: customerNameController,
                  decoration: const InputDecoration(labelText: 'اسم العميل'),
                ),
                const Gap(8),
                TextField(
                  controller: customerPhoneController,
                  decoration: const InputDecoration(labelText: 'رقم الهاتف'),
                ),
              ],
            ),
          ),
        const Divider(),
        Expanded(
          child: items.isEmpty
              ? const Center(child: Text('لا توجد أصناف في السلة'))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final item = items[i];
                    final mods = modsCache[item.id] ?? const [];
                    return _CartItemTile(
                      item: item,
                      modifiers: mods,
                      onQuantityChange: (d) => onQuantityChange(item, d),
                      onDelete: () => onDelete(item),
                      onEditNotes: () => onEditNotes(item),
                    );
                  },
                ),
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              _TotalsRow(
                label: 'الإجمالي الفرعي',
                value: formatMoney(subtotal),
              ),
              Row(
                children: [
                  const Text('الضريبة %'),
                  const Gap(8),
                  SizedBox(
                    width: 60,
                    child: TextField(
                      controller: taxController,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => onRecalc(),
                      decoration: const InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(formatMoney(taxAmount)),
                ],
              ),
              Row(
                children: [
                  const Text('الخصم'),
                  const Gap(8),
                  SizedBox(
                    width: 70,
                    child: TextField(
                      controller: discountController,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => onRecalc(),
                      decoration: const InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                      ),
                    ),
                  ),
                  const Gap(8),
                  DropdownButton<DiscountType>(
                    value: discountType,
                    items: const [
                      DropdownMenuItem(
                        value: DiscountType.fixed,
                        child: Text('جنيه'),
                      ),
                      DropdownMenuItem(
                        value: DiscountType.percent,
                        child: Text('%'),
                      ),
                    ],
                    onChanged: (v) =>
                        v != null ? onDiscountTypeChanged(v) : null,
                  ),
                  const Spacer(),
                  Text('- ${formatMoney(discountAmount)}'),
                ],
              ),
              const Gap(4),
              _TotalsRow(
                label: 'الإجمالي',
                value: formatMoney(total),
                emphasized: true,
              ),
              const Gap(12),
              if (canPay)
                RadioGroup<PaymentMethod>(
                  groupValue: paymentMethod,
                  onChanged: (v) =>
                      v != null ? onPaymentMethodChanged(v) : null,
                  child: Row(
                    children: [
                      for (final m in PaymentMethod.values)
                        Expanded(
                          child: RadioListTile<PaymentMethod>(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              _paymentLabel(m),
                              style: const TextStyle(fontSize: 12),
                            ),
                            value: m,
                          ),
                        ),
                    ],
                  ),
                ),
              if (canPay && paymentMethod == PaymentMethod.cash)
                TextField(
                  controller: cashController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'المبلغ المستلم (اتركه فارغًا للمبلغ بالضبط)',
                  ),
                ),
              if (canPay && paymentMethod == PaymentMethod.split)
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: cashSplitController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'نقدي'),
                      ),
                    ),
                    const Gap(8),
                    Expanded(
                      child: TextField(
                        controller: cardSplitController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'بطاقة'),
                      ),
                    ),
                  ],
                ),
              const Gap(12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: loading ? null : onSendToKitchen,
                      child: const Text('إرسال للمطبخ'),
                    ),
                  ),
                  const Gap(8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: loading ? null : onSaveHold,
                      child: const Text('حفظ / تعليق'),
                    ),
                  ),
                ],
              ),
              const Gap(8),
              if (canPay)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: loading ? null : onPrintAndPay,
                    icon: const Icon(Icons.print_outlined),
                    label: const Text('طباعة ودفع'),
                  ),
                ),
              const Gap(16),
            ],
          ),
        ),
      ],
    );
  }

  String _paymentLabel(PaymentMethod m) {
    switch (m) {
      case PaymentMethod.cash:
        return 'نقدي';
      case PaymentMethod.card:
        return 'بطاقة';
      case PaymentMethod.split:
        return 'مقسم';
    }
  }
}

class _TotalsRow extends StatelessWidget {
  const _TotalsRow({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final style = emphasized
        ? Theme.of(context).textTheme.titleLarge?.copyWith(
            color: AppColors.gold,
            fontWeight: FontWeight.bold,
          )
        : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(value, style: style),
        ],
      ),
    );
  }
}

class _CartItemTile extends StatelessWidget {
  const _CartItemTile({
    required this.item,
    required this.modifiers,
    required this.onQuantityChange,
    required this.onDelete,
    required this.onEditNotes,
  });

  final OrderItem item;
  final List<OrderItemModifier> modifiers;
  final void Function(int delta) onQuantityChange;
  final VoidCallback onDelete;
  final VoidCallback onEditNotes;

  String _statusLabel(OrderItemStatus s) {
    switch (s) {
      case OrderItemStatus.pending:
        return 'قيد الانتظار';
      case OrderItemStatus.inKitchen:
        return 'في المطبخ';
      case OrderItemStatus.ready:
        return 'جاهز';
      case OrderItemStatus.served:
        return 'تم التقديم';
    }
  }

  Color _statusColor(OrderItemStatus s) {
    switch (s) {
      case OrderItemStatus.pending:
        return AppColors.warning;
      case OrderItemStatus.inKitchen:
        return AppColors.info;
      case OrderItemStatus.ready:
        return AppColors.success;
      case OrderItemStatus.served:
        return AppColors.gold;
    }
  }

  @override
  Widget build(BuildContext context) {
    final extra = modifiers.fold<int>(0, (s, m) => s + m.extraPrice);
    final lineTotal = (item.price + extra) * item.quantity;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.name,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
                Text(
                  formatMoney(lineTotal),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 18),
                  color: AppColors.danger,
                  onPressed: onDelete,
                ),
              ],
            ),
            for (final m in modifiers)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 8),
                child: Text(
                  m.extraPrice > 0
                      ? '${m.modifierName} (+${formatMoney(m.extraPrice)})'
                      : m.modifierName,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            if (item.notes.isNotEmpty)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 8),
                child: Text(
                  'ملاحظة: ${item.notes}',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic),
                ),
              ),
            Row(
              children: [
                Chip(
                  label: Text(
                    _statusLabel(item.status),
                    style: const TextStyle(fontSize: 11),
                  ),
                  backgroundColor: _statusColor(
                    item.status,
                  ).withValues(alpha: 0.18),
                  visualDensity: VisualDensity.compact,
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.note_alt_outlined, size: 18),
                  onPressed: onEditNotes,
                ),
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline, size: 18),
                  onPressed: () => onQuantityChange(-1),
                ),
                Text(
                  '${item.quantity}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                IconButton(
                  icon: const Icon(Icons.add_circle_outline, size: 18),
                  onPressed: () => onQuantityChange(1),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
