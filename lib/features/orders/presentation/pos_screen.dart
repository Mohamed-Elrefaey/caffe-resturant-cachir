import 'dart:async';
import '../../../core/widgets/toast.dart';

import 'package:drift/drift.dart' hide Column;

import 'package:flutter/material.dart';

import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gap/gap.dart';

import 'package:uuid/uuid.dart';

import '../../../core/database/dao_providers.dart';

import '../../../core/database/daos/customers_dao.dart';

import '../../../core/database/database.dart';

import '../../../core/database/tables.dart';

import '../../../core/theme/app_colors.dart';

import '../../../core/utils/money.dart';

import '../../auth/application/auth_provider.dart';

import '../../auth/presentation/shift_button.dart';

import '../../shifts/shift_providers.dart';

import '../application/order_workflow_service.dart';

import '../../menu/application/menu_providers.dart';

import 'modifier_dialog.dart';

const _uuid = Uuid();

enum PosMode { dineIn, takeaway, delivery }

class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({
    super.key,

    this.tableId,

    this.orderId,

    this.mode = PosMode.dineIn,
  });

  final String? tableId;

  final String? orderId;

  final PosMode mode;

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen> {
  String? _orderId;

  int? _orderNumber;

  String? _tableId;

  TablesTbData? _table;

  late PosMode _mode;

  String? _selectedCategoryId;

  String _search = '';

  List<OrderItem> _items = [];

  final Map<String, List<OrderItemModifier>> _modsCache = {};

  StreamSubscription<List<OrderItem>>? _itemsSub;

  final _customerNameController = TextEditingController();

  final _customerPhoneController = TextEditingController();

  final _customerAddressController = TextEditingController();

  final _notesController = TextEditingController();

  final _taxController = TextEditingController(text: '14');

  final _discountController = TextEditingController(text: '0');

  final _deliveryFeeController = TextEditingController(text: '0');

  /// Dine-in service charge typed by the cashier (EGP), per order.
  final _serviceController = TextEditingController(text: '0');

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

    _mode = _tableId != null ? PosMode.dineIn : widget.mode;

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

    _customerAddressController.dispose();

    _notesController.dispose();

    _taxController.dispose();

    _discountController.dispose();

    _deliveryFeeController.dispose();

    _serviceController.dispose();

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

        _mode = _orderTypeToMode(existing.type);

        _customerNameController.text = existing.customerName;

        _customerPhoneController.text = existing.customerPhone;

        _customerAddressController.text = existing.customerAddress;

        _deliveryFeeController.text = _moneyText(existing.deliveryFee);

        _serviceController.text = _moneyText(existing.serviceCharge);

        _onPhoneChanged(existing.customerPhone);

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

  PosMode _orderTypeToMode(OrderType t) {
    switch (t) {
      case OrderType.dineIn:
        return PosMode.dineIn;

      case OrderType.takeaway:
        return PosMode.takeaway;

      case OrderType.delivery:
        return PosMode.delivery;
    }
  }

  OrderType get _orderType {
    switch (_mode) {
      case PosMode.dineIn:
        return OrderType.dineIn;

      case PosMode.takeaway:
        return OrderType.takeaway;

      case PosMode.delivery:
        return OrderType.delivery;
    }
  }

  Future<void> _ensureOrder() async {
    if (_orderId != null) return;

    final shift = ref.read(authProvider).shift;
    if (shift == null ||
        isShiftOverdue(
          shift,
          ref.read(clockProvider)(),
          ref.read(shiftSnoozeProvider),
        )) {
      throw StateError('no open shift');
    }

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

        type: _orderType,

        createdAt: DateTime.now().toUtc(),

        tableId: Value(_tableId),

        orderNumber: Value(orderNumber),
      ),
    );

    if (_tableId != null) {
      await ref.read(sectionsTablesDaoProvider).setOccupied(_tableId!, true);
    }

    await dao.logAudit(
      employeeId: employee.id,
      orderId: id,
      action: 'create_order',
      details: '#$orderNumber • ${_orderType.name}',
    );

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

  int get _deliveryFee =>
      _mode == PosMode.delivery ? _parseMoney(_deliveryFeeController.text) : 0;

  int get _serviceCharge =>
      _mode == PosMode.dineIn ? _parseMoney(_serviceController.text) : 0;

  int get _total {
    final t =
        _subtotal +
        _taxAmount -
        _discountAmount +
        _deliveryFee +
        _serviceCharge;

    return t < 0 ? 0 : t;
  }

  /// "25" for whole pounds, "25.50" otherwise (never "25.00").
  String _moneyText(int piastres) => piastres % 100 == 0
      ? '${piastres ~/ 100}'
      : (piastres / 100).toStringAsFixed(2);

  int _parseMoney(String text) =>
      ((double.tryParse(text.trim()) ?? 0) * 100).round();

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
          .where((i) => i.productId == product.id && i.notes.isEmpty)
          .toList();

      if (existingCandidates.isNotEmpty) {
        final item = existingCandidates.first;

        await dao.updateOrderItem(
          OrderItemsCompanion(
            id: Value(item.id),

            quantity: Value(item.quantity + 1),
          ),
        );

        await _audit('add_item', '${product.name} +1 (${item.quantity + 1})');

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

          kind: Value(m.kind),
        ),
      );
    }

    await _audit('add_item', product.name);
  }

  Future<void> _audit(String action, String details) => ref
      .read(ordersDaoProvider)
      .logAudit(
        employeeId: ref.read(authProvider).employee?.id,
        orderId: _orderId,
        action: action,
        details: details,
      );

  Future<void> _changeQuantity(OrderItem item, int delta) =>
      _setQuantity(item, item.quantity + delta);

  Future<void> _deleteItem(OrderItem item) => _setQuantity(item, 0);

  /// Reducing below what the kitchen already received needs admin/manager.
  Future<void> _setQuantity(OrderItem item, int newQty) async {
    final emp = ref.read(authProvider).employee;
    final isManager =
        emp?.role == EmployeeRole.admin || emp?.role == EmployeeRole.manager;
    if (newQty < item.sentQuantity && !isManager) {
      showToast(
        context,
        'لا يمكن تقليل صنف تم إرساله للمطبخ إلا بصلاحية مدير',
        kind: ToastKind.error,
      );
      return;
    }
    await ref
        .read(ordersDaoProvider)
        .changeItemQuantity(
          itemId: item.id,
          newQuantity: newQty,
          employeeId: emp?.id,
          allowBelowSent: isManager,
        );
    if (newQty <= 0) _modsCache.remove(item.id);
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

  bool get _hasUnsent => _items.any((i) => i.quantity > i.sentQuantity);

  Customer? _customer;
  List<String> _savedAddresses = const [];
  int _lookupSeq = 0;

  /// Matches the typed phone to a registered customer and offers their saved
  /// addresses; the typed name/address are only filled in when empty.
  Future<void> _onPhoneChanged(String phone) async {
    final seq = ++_lookupSeq;
    final dao = ref.read(customersDaoProvider);
    final c = await dao.findByPhone(phone);
    final addresses = c == null
        ? const <CustomerAddress>[]
        : await dao.addressesFor(c.id);
    if (!mounted || seq != _lookupSeq) return;
    final previous = _customer;
    setState(() {
      _customer = c;
      _savedAddresses = [for (final a in addresses) a.address];
      if (c == null) {
        // The number no longer belongs to the registered customer: drop the
        // name/address that came from them.
        if (previous != null) {
          _customerNameController.clear();
          _customerAddressController.clear();
        }
        return;
      }
      final switched = previous != null && previous.id != c.id;
      if (switched || _customerNameController.text.trim().isEmpty) {
        _customerNameController.text = c.name;
      }
      if (switched || _customerAddressController.text.trim().isEmpty) {
        _customerAddressController.text = _savedAddresses.isEmpty
            ? ''
            : _savedAddresses.first;
      }
    });
  }

  Future<void> _pickCustomer() async {
    final all = await ref.read(customersDaoProvider).watchSummaries().first;
    if (!mounted) return;
    final picked = await showDialog<CustomerSummary>(
      context: context,
      builder: (_) => _CustomerPickerDialog(customers: all),
    );
    if (picked == null) return;
    var phone = picked.phones.isEmpty ? '' : picked.phones.first;
    if (picked.phones.length > 1 && mounted) {
      phone =
          await showDialog<String>(
            context: context,
            builder: (ctx) => SimpleDialog(
              title: const Text('اختر رقم التليفون'),
              children: [
                for (final p in picked.phones)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(ctx, p),
                    child: Text(p, textDirection: TextDirection.ltr),
                  ),
              ],
            ),
          ) ??
          phone;
    }
    _customerNameController.text = picked.customer.name;
    _customerPhoneController.text = phone;
    _customerAddressController.clear();
    await _onPhoneChanged(phone);
  }

  bool _busy = false;

  /// UI-level double-click guard; the data layer is idempotent on its own.
  Future<void> _guarded(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    showToast(
      context,
      msg,
      kind: error
          ? ToastKind.error
          : (msg.startsWith('✅') ? ToastKind.success : ToastKind.info),
    );
  }

  Future<void> _saveOrderDetails() => ref
      .read(ordersDaoProvider)
      .updateOrder(
        OrdersCompanion(
          id: Value(_orderId!),
          customerName: Value(_customerNameController.text.trim()),
          customerPhone: Value(_customerPhoneController.text.trim()),
          customerAddress: Value(_customerAddressController.text.trim()),
          notes: Value(_notesController.text.trim()),
        ),
      );

  Future<void> _dineInSendToKitchen() async {
    if (_orderId == null || !_hasUnsent) {
      _snack('لا توجد أصناف جديدة لإرسالها');
      return;
    }
    await _saveOrderDetails();
    final emp = ref.read(authProvider).employee!;
    final r = await ref
        .read(orderWorkflowProvider)
        .sendNewItems(
          orderId: _orderId!,
          employeeId: emp.id,
          waiterName: ref.read(authProvider).cashierName,
        );
    if (!mounted) return;
    if (r.nothingToSend) {
      _snack('لا توجد أصناف جديدة لإرسالها');
      return;
    }
    if (r.failed > 0) {
      _snack(
        '⚠ تم الإرسال لكن فشلت طباعة ${r.failed} ريسيت — تأكد من توصيل الطابعة',
        error: true,
      );
    } else {
      _snack(
        '✅ تم إرسال ${r.batch!.batchNumber == 1 ? 'الطلب' : 'الإضافة'} للمطبخ',
      );
    }
    Navigator.pop(context);
  }

  bool _deliveryCustomerComplete() =>
      _customerNameController.text.trim().isNotEmpty &&
      _customerPhoneController.text.trim().isNotEmpty &&
      _customerAddressController.text.trim().isNotEmpty;

  /// Dine-in: receipt only. Takeaway/Delivery: Pay & Send.
  Future<void> _payAndPrint({required bool sendNewItems}) async {
    if (_orderId == null || _items.isEmpty) return;
    if (_mode == PosMode.delivery && !_deliveryCustomerComplete()) {
      _snack(
        'أدخل بيانات العميل كاملة (الاسم، التليفون، العنوان)',
        error: true,
      );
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
        _snack('المبلغ المستلم أقل من الإجمالي', error: true);
        return;
      }
      cashReceived = received;
    } else if (_paymentMethod == PaymentMethod.card) {
      cardReceived = total;
    } else {
      final cash = _parseMoney(_cashSplitController.text);
      final card = _parseMoney(_cardSplitController.text);
      if (cash + card != total) {
        _snack('مجموع النقدي والبطاقة لا يساوي الإجمالي', error: true);
        return;
      }
      cashReceived = cash;
      cardReceived = card;
    }

    final auth = ref.read(authProvider);
    final r = await ref
        .read(orderWorkflowProvider)
        .payOrder(
          orderId: _orderId!,
          employeeId: auth.employee!.id,
          cashierName: auth.cashierName,
          sendNewItems: sendNewItems,
          shiftId: auth.shift?.id,
          payment: PaymentInput(
            method: _paymentMethod,
            total: total,
            discount: _discountAmount,
            discountType: _discountType,
            deliveryFee: _deliveryFee,
            serviceCharge: _serviceCharge,
            taxBasisPoints: (_taxPercent * 100).round(),
            cashReceived: cashReceived,
            cardReceived: cardReceived,
            customerName: _customerNameController.text.trim(),
            customerPhone: _customerPhoneController.text.trim(),
            customerAddress: _customerAddressController.text.trim(),
            notes: _notesController.text.trim(),
          ),
        );
    if (!mounted) return;
    if (r.alreadyClosed) {
      _snack('هذا الطلب مغلق بالفعل');
      Navigator.pop(context);
      return;
    }
    final failed = (r.sent?.failed ?? 0) + (r.receiptPrinted ? 0 : 1);
    _snack(
      failed > 0
          ? '⚠ تم الدفع لكن فشلت طباعة $failed — تأكد من توصيل الطابعة'
          : '✅ تم الدفع وطباعة الفاتورة',
      error: failed > 0,
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);

    if (auth.shift == null) return const _NoShiftView();

    if (isShiftOverdue(
      auth.shift,
      ref.watch(clockProvider)(),
      ref.watch(shiftSnoozeProvider),
    )) {
      return const _ShiftOverView();
    }

    final role = auth.employee?.role;

    final canPay = role != EmployeeRole.waiter;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyP, control: true): () {
          if (canPay) {
            _guarded(() => _payAndPrint(sendNewItems: _mode != PosMode.dineIn));
          }
        },
      },

      child: Focus(
        autofocus: true,

        child: Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,

            leading: IconButton(
              icon: const Icon(Icons.arrow_forward),

              tooltip: 'رجوع',

              onPressed: () => Navigator.pop(context),
            ),

            title: Text(
              _mode == PosMode.dineIn
                  ? (_table?.name ?? 'صالة')
                  : (_mode == PosMode.takeaway ? 'تيك أواي' : 'دليفري'),
            ),
          ),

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
                    mode: _mode,

                    tableName: _table?.name,

                    orderNumber: _orderNumber,

                    waiterName: auth.cashierName,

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

                    deliveryFeeController: _deliveryFeeController,

                    serviceController: _serviceController,

                    serviceCharge: _serviceCharge,

                    onPhoneChanged: _onPhoneChanged,

                    onPickCustomer: _pickCustomer,

                    onSelectAddress: (a) =>
                        setState(() => _customerAddressController.text = a),

                    registeredCustomerName: _customer?.name,

                    savedAddresses: _savedAddresses,

                    deliveryFee: _deliveryFee,

                    discountType: _discountType,

                    onDiscountTypeChanged: (v) =>
                        setState(() => _discountType = v),

                    onRecalc: () => setState(() {}),

                    customerNameController: _customerNameController,

                    customerPhoneController: _customerPhoneController,

                    customerAddressController: _customerAddressController,

                    notesController: _notesController,

                    paymentMethod: _paymentMethod,

                    onPaymentMethodChanged: (v) =>
                        setState(() => _paymentMethod = v),

                    cashController: _cashController,

                    cashSplitController: _cashSplitController,

                    cardSplitController: _cardSplitController,

                    canPay: canPay,

                    loading: _loadingOrder || _busy,

                    onDineInSendToKitchen: () => _guarded(_dineInSendToKitchen),

                    onDeliveryPay: () =>
                        _guarded(() => _payAndPrint(sendNewItems: true)),

                    onTakeawayPay: () =>
                        _guarded(() => _payAndPrint(sendNewItems: true)),

                    onDineInPay: () =>
                        _guarded(() => _payAndPrint(sendNewItems: false)),

                    onBack: () => Navigator.pop(context),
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

            // Enter adds the first product matching the search.
            onSubmitted: (q) {
              final needle = q.trim().toLowerCase();
              if (needle.isEmpty) return;
              final match = (productsAsync.value ?? const <Product>[])
                  .where((p) => p.name.toLowerCase().contains(needle))
                  .firstOrNull;
              if (match != null) onProductTap(match);
            },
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
              const Expanded(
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

                      style: Theme.of(context).textTheme.bodySmall,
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
    required this.mode,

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
    required this.deliveryFeeController,
    required this.serviceController,
    required this.serviceCharge,
    required this.onPhoneChanged,
    required this.onPickCustomer,
    required this.onSelectAddress,
    required this.registeredCustomerName,
    required this.savedAddresses,
    required this.deliveryFee,

    required this.discountType,

    required this.onDiscountTypeChanged,

    required this.onRecalc,

    required this.customerNameController,

    required this.customerPhoneController,

    required this.customerAddressController,

    required this.notesController,

    required this.paymentMethod,

    required this.onPaymentMethodChanged,

    required this.cashController,

    required this.cashSplitController,

    required this.cardSplitController,

    required this.canPay,

    required this.loading,

    required this.onDineInSendToKitchen,

    required this.onDeliveryPay,

    required this.onTakeawayPay,

    required this.onDineInPay,

    required this.onBack,
  });

  final PosMode mode;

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
  final TextEditingController deliveryFeeController;
  final TextEditingController serviceController;
  final int serviceCharge;
  final ValueChanged<String> onPhoneChanged;
  final VoidCallback onPickCustomer;
  final ValueChanged<String> onSelectAddress;
  final String? registeredCustomerName;
  final List<String> savedAddresses;
  final int deliveryFee;

  final DiscountType discountType;

  final ValueChanged<DiscountType> onDiscountTypeChanged;

  final VoidCallback onRecalc;

  final TextEditingController customerNameController;

  final TextEditingController customerPhoneController;

  final TextEditingController customerAddressController;

  final TextEditingController notesController;

  final PaymentMethod paymentMethod;

  final ValueChanged<PaymentMethod> onPaymentMethodChanged;

  final TextEditingController cashController;

  final TextEditingController cashSplitController;

  final TextEditingController cardSplitController;

  final bool canPay;

  final bool loading;

  final VoidCallback onDineInSendToKitchen;

  final VoidCallback onDeliveryPay;

  final VoidCallback onTakeawayPay;

  final VoidCallback onDineInPay;

  final VoidCallback onBack;

  String _modeLabel() {
    switch (mode) {
      case PosMode.dineIn:
        return 'صالة';

      case PosMode.takeaway:
        return 'تيك أواي';

      case PosMode.delivery:
        return 'دليفري';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,

      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),

          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_forward),

                onPressed: onBack,
              ),

              Chip(label: Text(_modeLabel())),

              const Gap(8),

              if (mode == PosMode.dineIn && tableName != null)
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

        if (mode == PosMode.takeaway || mode == PosMode.delivery)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),

            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: customerNameController,

                        decoration: const InputDecoration(
                          labelText: 'اسم العميل',
                        ),
                      ),
                    ),

                    const Gap(8),

                    Expanded(
                      child: TextField(
                        controller: customerPhoneController,

                        decoration: const InputDecoration(
                          labelText: 'رقم الهاتف',
                        ),

                        keyboardType: TextInputType.phone,

                        onChanged: onPhoneChanged,
                      ),
                    ),

                    IconButton(
                      tooltip: 'اختيار عميل مسجل',
                      icon: const Icon(Icons.person_search),
                      onPressed: onPickCustomer,
                    ),
                  ],
                ),

                if (mode == PosMode.delivery) ...[
                  const Gap(8),

                  TextField(
                    controller: customerAddressController,

                    decoration: const InputDecoration(
                      labelText: 'العنوان بالكامل',
                    ),

                    minLines: 1,

                    maxLines: 3,
                  ),

                  if (registeredCustomerName != null) ...[
                    const Gap(6),
                    Row(
                      children: [
                        const Icon(
                          Icons.verified_user_outlined,
                          size: 16,
                          color: Colors.green,
                        ),
                        const Gap(4),
                        Expanded(
                          child: Text(
                            'عميل مسجل: $registeredCustomerName',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.green,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (savedAddresses.isNotEmpty) ...[
                      const Gap(4),
                      // One row so the chips never push the cart list down: saved
                      // addresses scroll, "new address" stays pinned and visible.
                      SizedBox(
                        height: 40,
                        child: Row(
                          children: [
                            Expanded(
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                children: [
                                  for (final a in savedAddresses)
                                    Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                        end: 6,
                                      ),
                                      child: ChoiceChip(
                                        // One line: the full address is already in the field above.
                                        label: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 220,
                                          ),
                                          child: Text(
                                            a,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        visualDensity: VisualDensity.compact,
                                        selected:
                                            customerAddressController.text
                                                .trim() ==
                                            a,
                                        onSelected: (_) => onSelectAddress(a),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            ActionChip(
                              visualDensity: VisualDensity.compact,
                              avatar: const Icon(
                                Icons.add_location_alt_outlined,
                                size: 16,
                              ),
                              label: const Text('عنوان جديد'),
                              onPressed: () => onSelectAddress(''),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ],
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

              if (mode == PosMode.dineIn)
                _FeeRow(
                  label: 'الخدمة',
                  controller: serviceController,
                  amount: serviceCharge,
                  onChanged: onRecalc,
                ),

              if (mode == PosMode.delivery)
                _FeeRow(
                  label: 'سعر التوصيل',
                  controller: deliveryFeeController,
                  amount: deliveryFee,
                  onChanged: onRecalc,
                ),

              const Gap(4),

              _TotalsRow(
                label: 'الإجمالي',

                value: formatMoney(total),

                emphasized: true,
              ),

              const Gap(4),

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

                    isDense: true,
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

              const Gap(8),

              ..._buildActionButtons(context),

              const Gap(12),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildActionButtons(BuildContext context) {
    switch (mode) {
      case PosMode.dineIn:
        return [
          SizedBox(
            width: double.infinity,

            child: OutlinedButton.icon(
              onPressed: loading ? null : onDineInSendToKitchen,

              icon: const Icon(Icons.soup_kitchen_outlined),

              label: const Text('إرسال للمطبخ'),
            ),
          ),

          const Gap(8),

          if (canPay)
            SizedBox(
              width: double.infinity,

              child: ElevatedButton.icon(
                onPressed: loading ? null : onDineInPay,

                icon: const Icon(Icons.print_outlined),

                label: const Text('دفع وطباعة الفاتورة'),
              ),
            ),
        ];

      case PosMode.takeaway:
        if (!canPay) return const [];

        return [
          SizedBox(
            width: double.infinity,

            child: ElevatedButton.icon(
              onPressed: loading ? null : onTakeawayPay,

              icon: const Icon(Icons.print_outlined),

              label: const Text('دفع وإرسال (Pay & Send)'),
            ),
          ),
        ];

      case PosMode.delivery:
        if (!canPay) return const [];

        return [
          SizedBox(
            width: double.infinity,

            child: ElevatedButton.icon(
              onPressed: loading ? null : onDeliveryPay,

              icon: const Icon(Icons.delivery_dining_outlined),

              label: const Text('دفع وإرسال الدليفري (Pay & Send)'),
            ),
          ),
        ];
    }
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

/// Editable per-order fee (service / delivery) with its unit always visible.
class _FeeRow extends StatelessWidget {
  const _FeeRow({
    required this.label,
    required this.controller,
    required this.amount,
    required this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final int amount;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Text(label),
          const Gap(8),
          SizedBox(
            width: 110,
            child: TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              onChanged: (_) => onChanged(),
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 8,
                ),
                suffixIcon: Padding(
                  padding: EdgeInsetsDirectional.only(end: 8),
                  child: Text('ج.م'),
                ),
                suffixIconConstraints: BoxConstraints(
                  minWidth: 0,
                  minHeight: 0,
                ),
              ),
            ),
          ),
          const Gap(8),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: Text('+ ${formatMoney(amount)}', maxLines: 1),
            ),
          ),
        ],
      ),
    );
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

            if (item.sentQuantity > 0)
              Text(
                item.quantity > item.sentQuantity
                    ? 'مطلوب ${item.quantity} • أُرسل ${item.sentQuantity} • متبقي ${item.quantity - item.sentQuantity}'
                    : 'أُرسل للمطبخ بالكامل (${item.sentQuantity})',
                style: TextStyle(
                  fontSize: 12,
                  color: item.quantity > item.sentQuantity
                      ? Colors.orange
                      : Colors.green,
                ),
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

                    style: const TextStyle(fontSize: 12),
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

class _CustomerPickerDialog extends StatefulWidget {
  const _CustomerPickerDialog({required this.customers});
  final List<CustomerSummary> customers;

  @override
  State<_CustomerPickerDialog> createState() => _CustomerPickerDialogState();
}

class _CustomerPickerDialogState extends State<_CustomerPickerDialog> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final digits = normalizePhone(_q);
    final list = widget.customers
        .where(
          (c) =>
              _q.isEmpty ||
              c.customer.name.toLowerCase().contains(_q.toLowerCase()) ||
              (digits.isNotEmpty && c.phones.any((p) => p.contains(digits))),
        )
        .toList();
    return AlertDialog(
      title: const Text('اختيار عميل مسجل'),
      content: SizedBox(
        width: 460,
        height: 420,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'بحث بالاسم أو الرقم',
              ),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
            const Gap(8),
            Expanded(
              child: list.isEmpty
                  ? const Center(child: Text('لا توجد نتائج'))
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (_, i) => ListTile(
                        leading: const Icon(Icons.person),
                        title: Text(list[i].customer.name),
                        subtitle: Text(list[i].phones.join('  •  ')),
                        trailing: Text('${list[i].ordersCount} طلب'),
                        onTap: () => Navigator.pop(context, list[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
      ],
    );
  }
}

/// Shown instead of the POS when no shift is open: orders of any type
/// (table, takeaway, delivery) can only be taken during a shift.
class _NoShiftView extends ConsumerWidget {
  const _NoShiftView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('نقطة البيع')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.lock_clock_outlined,
              size: 64,
              color: AppColors.gold,
            ),
            const Gap(16),
            Text(
              'لا توجد وردية مفتوحة',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const Gap(8),
            const Text(
              'افتح وردية أولاً لتسجيل أي طلب (صالة أو تيك أواي أو دليفري).',
            ),
            const Gap(20),
            FilledButton.icon(
              icon: const Icon(Icons.play_circle_outline),
              label: const Text('فتح وردية'),
              onPressed: () => openShiftDialog(context, ref),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown when the running shift reached its scheduled end: new orders wait
/// until the shift count (جرد) is done.
class _ShiftOverView extends ConsumerWidget {
  const _ShiftOverView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('نقطة البيع')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.alarm_on_outlined,
              size: 64,
              color: AppColors.danger,
            ),
            const Gap(16),
            Text(
              'انتهى وقت الوردية',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const Gap(8),
            const Text(
              'اعمل جرد الوردية وسلّمها للوردية التالية قبل تسجيل طلبات جديدة.',
            ),
            const Gap(20),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.dangerFill,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('جرد وإنهاء الوردية'),
              onPressed: () => endShiftDialog(context, ref),
            ),
          ],
        ),
      ),
    );
  }
}
