import 'package:flutter/material.dart';
import '../../../core/widgets/toast.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/daos/customers_dao.dart';
import '../../../core/database/database.dart';
import '../../../core/database/tables.dart';
import '../../../core/utils/money.dart';
import '../../auth/application/auth_provider.dart';

final _summariesProvider = StreamProvider<List<CustomerSummary>>(
  (ref) => ref.watch(customersDaoProvider).watchSummaries(),
);
final _customerProvider = StreamProvider.family<Customer?, String>(
  (ref, id) => ref.watch(customersDaoProvider).watchById(id),
);
final _phonesProvider = StreamProvider.family<List<CustomerPhone>, String>(
  (ref, id) => ref.watch(customersDaoProvider).watchPhones(id),
);
final _addressesProvider = StreamProvider.family<List<CustomerAddress>, String>(
  (ref, id) => ref.watch(customersDaoProvider).watchAddresses(id),
);
final _ordersProvider = StreamProvider.family<List<Order>, String>(
  (ref, id) => ref.watch(customersDaoProvider).watchOrders(id),
);

String _date(DateTime d) {
  final l = d.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(l.day)}/${two(l.month)}/${l.year}  ${two(l.hour)}:${two(l.minute)}';
}

String _typeLabel(OrderType t) => switch (t) {
  OrderType.dineIn => 'صالة',
  OrderType.takeaway => 'تيك أواي',
  OrderType.delivery => 'دليفري',
};

String _statusLabel(OrderStatus s) => switch (s) {
  OrderStatus.open => 'مفتوح',
  OrderStatus.inKitchen => 'في المطبخ',
  OrderStatus.ready => 'جاهز',
  OrderStatus.paid => 'مدفوع',
  OrderStatus.cancelled => 'ملغي',
};

Future<String?> _askText(
  BuildContext context, {
  required String title,
  String initial = '',
  String label = '',
  bool phone = false,
}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: phone ? TextInputType.phone : TextInputType.multiline,
        minLines: 1,
        maxLines: phone ? 1 : 3,
        decoration: InputDecoration(labelText: label),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, c.text.trim()),
          child: const Text('حفظ'),
        ),
      ],
    ),
  );
}

void _snack(BuildContext context, String msg) =>
    showToast(context, msg, kind: ToastKind.warning);

class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_summariesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('العملاء')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('عميل جديد'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'بحث بالاسم أو رقم التليفون',
              ),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
          ),
          Expanded(
            child: async.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('$e')),
              data: (all) {
                final q = normalizePhone(_q);
                final list = _q.isEmpty
                    ? all
                    : all
                          .where(
                            (c) =>
                                c.customer.name.toLowerCase().contains(
                                  _q.toLowerCase(),
                                ) ||
                                (q.isNotEmpty &&
                                    c.phones.any((p) => p.contains(q))),
                          )
                          .toList();
                if (list.isEmpty) {
                  return Center(
                    child: Text(
                      all.isEmpty ? 'لا يوجد عملاء بعد' : 'لا توجد نتائج',
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.only(bottom: 80),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final c = list[i];
                    return ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.person)),
                      title: Text(c.customer.name),
                      subtitle: Text(
                        c.phones.isEmpty ? 'بدون رقم' : c.phones.join('  •  '),
                      ),
                      trailing: Text(
                        '${c.ordersCount} طلب  •  ${formatMoney(c.totalSpent)}',
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              CustomerDetailScreen(customerId: c.customer.id),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _add() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final address = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('عميل جديد'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'الاسم'),
              ),
              const Gap(8),
              TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'رقم التليفون'),
              ),
              const Gap(8),
              TextField(
                controller: address,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'العنوان بالكامل (اختياري)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (name.text.trim().isEmpty) {
      _snack(context, 'أدخل اسم العميل');
      return;
    }
    final dao = ref.read(customersDaoProvider);
    if (phone.text.trim().isNotEmpty &&
        await dao.findByPhone(phone.text) != null) {
      if (mounted) _snack(context, 'رقم التليفون مسجل لعميل آخر');
      return;
    }
    final id = await dao.createCustomer(name.text);
    await dao.addPhone(id, phone.text);
    await dao.addAddress(id, address.text);
    if (mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => CustomerDetailScreen(customerId: id)),
      );
    }
  }
}

class CustomerDetailScreen extends ConsumerWidget {
  const CustomerDetailScreen({super.key, required this.customerId});
  final String customerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customer = ref.watch(_customerProvider(customerId)).value;
    final phones = ref.watch(_phonesProvider(customerId)).value ?? const [];
    final addresses =
        ref.watch(_addressesProvider(customerId)).value ?? const [];
    final orders = ref.watch(_ordersProvider(customerId)).value ?? const [];
    final dao = ref.read(customersDaoProvider);
    final role = ref.watch(authProvider).employee?.role;
    final canDelete =
        role == EmployeeRole.admin || role == EmployeeRole.manager;
    final paid = orders.where((o) => o.status == OrderStatus.paid);
    final spent = paid.fold<int>(0, (s, o) => s + o.totalAmount);

    if (customer == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('العميل غير موجود')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(customer.name),
        actions: [
          IconButton(
            tooltip: 'تعديل الاسم',
            icon: const Icon(Icons.edit),
            onPressed: () async {
              final v = await _askText(
                context,
                title: 'تعديل الاسم',
                initial: customer.name,
                label: 'الاسم',
              );
              if (v != null && v.isNotEmpty) {
                await dao.updateCustomer(customerId, name: v);
              }
            },
          ),
          if (canDelete)
            IconButton(
              tooltip: 'حذف العميل',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('حذف العميل؟'),
                    content: const Text(
                      'سيتم حذف أرقامه وعناوينه. طلباته السابقة تبقى في السجل.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء'),
                      ),
                      ElevatedButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('حذف'),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await dao.deleteCustomer(customerId);
                  if (context.mounted) Navigator.pop(context);
                }
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              Chip(
                avatar: const Icon(Icons.receipt_long, size: 18),
                label: Text('${orders.length} طلب'),
              ),
              Chip(
                avatar: const Icon(Icons.payments_outlined, size: 18),
                label: Text(formatMoney(spent)),
              ),
              Chip(
                avatar: const Icon(Icons.event, size: 18),
                label: Text(
                  'عميل منذ ${_date(customer.createdAt).split(' ').first}',
                ),
              ),
            ],
          ),
          const Gap(16),
          _Section(
            title: 'أرقام التليفون',
            onAdd: () async {
              final v = await _askText(
                context,
                title: 'إضافة رقم',
                label: 'رقم التليفون',
                phone: true,
              );
              if (v == null || v.isEmpty) return;
              if (!await dao.addPhone(customerId, v) && context.mounted) {
                _snack(context, 'الرقم مسجل لعميل آخر');
              }
            },
            children: [
              if (phones.isEmpty) const Text('لا توجد أرقام'),
              for (final p in phones)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.phone),
                  title: Text(p.phone, textDirection: TextDirection.ltr),
                  trailing: IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => dao.deletePhone(p.id),
                  ),
                ),
            ],
          ),
          _Section(
            title: 'العناوين',
            onAdd: () async {
              final v = await _askText(
                context,
                title: 'إضافة عنوان',
                label: 'العنوان بالكامل',
              );
              if (v != null && v.isNotEmpty) {
                await dao.addAddress(customerId, v);
              }
            },
            children: [
              if (addresses.isEmpty) const Text('لا توجد عناوين'),
              for (final a in addresses)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.location_on_outlined),
                  title: Text(a.address),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit, size: 18),
                        onPressed: () async {
                          final v = await _askText(
                            context,
                            title: 'تعديل العنوان',
                            initial: a.address,
                            label: 'العنوان بالكامل',
                          );
                          if (v != null && v.isNotEmpty) {
                            await dao.updateAddress(a.id, v);
                          }
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => dao.deleteAddress(a.id),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          _Section(
            title: 'الطلبات',
            children: [
              if (orders.isEmpty) const Text('لا توجد طلبات'),
              for (final o in orders)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.receipt_outlined),
                  title: Text('طلب #${o.orderNumber} • ${_typeLabel(o.type)}'),
                  subtitle: Text(
                    '${_date(o.createdAt)}${o.customerAddress.isNotEmpty ? '\n${o.customerAddress}' : ''}',
                  ),
                  isThreeLine: o.customerAddress.isNotEmpty,
                  trailing: Text(
                    '${formatMoney(o.totalAmount)}  •  ${_statusLabel(o.status)}',
                  ),
                  onTap: () => _showOrder(context, ref, o),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showOrder(BuildContext context, WidgetRef ref, Order o) async {
    final full = await ref.read(ordersDaoProvider).getFullOrder(o.id);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('طلب #${o.orderNumber}'),
        content: SizedBox(
          width: 420,
          child: ListView(
            shrinkWrap: true,
            children: [
              Text(
                '${_typeLabel(o.type)} • ${_statusLabel(o.status)} • ${_date(o.createdAt)}',
              ),
              if (o.customerAddress.isNotEmpty)
                Text('العنوان: ${o.customerAddress}'),
              const Divider(),
              for (final it in full.items)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${it.item.quantity} × ${it.item.name}'),
                  subtitle: it.modifiers.isEmpty
                      ? null
                      : Text(
                          it.modifiers.map((m) => m.modifierName).join('، '),
                        ),
                ),
              const Divider(),
              if (o.deliveryFee > 0)
                Text('التوصيل: ${formatMoney(o.deliveryFee)}'),
              Text(
                'الإجمالي: ${formatMoney(o.totalAmount)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children, this.onAdd});
  final String title;
  final List<Widget> children;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 16),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              if (onAdd != null)
                TextButton.icon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة'),
                ),
            ],
          ),
          ...children,
        ],
      ),
    ),
  );
}
