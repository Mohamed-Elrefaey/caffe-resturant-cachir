import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database.dart';
import '../tables.dart';

part 'customers_dao.g.dart';

const _uuid = Uuid();

class CustomerSummary {
  final Customer customer;
  final List<String> phones;
  final int ordersCount;
  final int totalSpent;
  const CustomerSummary(
    this.customer,
    this.phones,
    this.ordersCount,
    this.totalSpent,
  );
}

/// Digits only, so "010 1234-5678" and "01012345678" are the same number.
String normalizePhone(String p) => p.replaceAll(RegExp(r'[^0-9+]'), '');

@DriftAccessor(tables: [Customers, CustomerPhones, CustomerAddresses, Orders])
class CustomersDao extends DatabaseAccessor<AppDatabase>
    with _$CustomersDaoMixin {
  CustomersDao(super.db);

  Stream<List<CustomerSummary>> watchSummaries() {
    return customSelect(
      '''
      SELECT c.id, c.name, c.notes, c.created_at,
        (SELECT group_concat(phone, '|') FROM customer_phones p WHERE p.customer_id = c.id) AS phones,
        (SELECT COUNT(*) FROM orders o WHERE o.customer_id = c.id AND o.status != 'cancelled') AS orders_count,
        (SELECT COALESCE(SUM(total_amount), 0) FROM orders o WHERE o.customer_id = c.id AND o.status = 'paid') AS spent
      FROM customers c ORDER BY c.name COLLATE NOCASE
      ''',
      readsFrom: {customers, customerPhones, orders},
    ).watch().map(
      (rows) => [
        for (final r in rows)
          CustomerSummary(
            Customer(
              id: r.read<String>('id'),
              name: r.read<String>('name'),
              notes: r.read<String>('notes'),
              createdAt: r.read<DateTime>('created_at'),
            ),
            (r.readNullable<String>('phones') ?? '')
                .split('|')
                .where((p) => p.isNotEmpty)
                .toList(),
            r.read<int>('orders_count'),
            r.read<int>('spent'),
          ),
      ],
    );
  }

  Future<Customer?> getById(String id) =>
      (select(customers)..where((t) => t.id.equals(id))).getSingleOrNull();

  Stream<Customer?> watchById(String id) =>
      (select(customers)..where((t) => t.id.equals(id))).watchSingleOrNull();

  Future<Customer?> findByPhone(String phone) async {
    final p = normalizePhone(phone);
    if (p.isEmpty) return null;
    final row = await (select(
      customerPhones,
    )..where((t) => t.phone.equals(p))).getSingleOrNull();
    return row == null ? null : getById(row.customerId);
  }

  Future<List<String>> phonesFor(String customerId) async =>
      (await (select(
            customerPhones,
          )..where((t) => t.customerId.equals(customerId))).get())
          .map((p) => p.phone)
          .toList();

  Stream<List<CustomerPhone>> watchPhones(String customerId) => (select(
    customerPhones,
  )..where((t) => t.customerId.equals(customerId))).watch();

  Future<List<CustomerAddress>> addressesFor(String customerId) =>
      (select(customerAddresses)
            ..where((t) => t.customerId.equals(customerId))
            ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
          .get();

  Stream<List<CustomerAddress>> watchAddresses(String customerId) =>
      (select(customerAddresses)
            ..where((t) => t.customerId.equals(customerId))
            ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
          .watch();

  Stream<List<Order>> watchOrders(String customerId) =>
      (select(orders)
            ..where((t) => t.customerId.equals(customerId))
            ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
          .watch();

  Future<String> createCustomer(String name) async {
    final id = _uuid.v4();
    await into(customers).insert(
      CustomersCompanion.insert(
        id: id,
        name: name.trim(),
        createdAt: DateTime.now().toUtc(),
      ),
    );
    return id;
  }

  Future<void> updateCustomer(
    String id, {
    required String name,
    String? notes,
  }) => (update(customers)..where((t) => t.id.equals(id))).write(
    CustomersCompanion(
      name: Value(name.trim()),
      notes: notes == null ? const Value.absent() : Value(notes.trim()),
    ),
  );

  /// Adds a phone. Returns false if it's empty or already belongs to someone.
  Future<bool> addPhone(String customerId, String phone) async {
    final p = normalizePhone(phone);
    if (p.isEmpty) return false;
    final existing = await (select(
      customerPhones,
    )..where((t) => t.phone.equals(p))).getSingleOrNull();
    if (existing != null) return existing.customerId == customerId;
    await into(customerPhones).insert(
      CustomerPhonesCompanion.insert(
        id: _uuid.v4(),
        customerId: customerId,
        phone: p,
      ),
    );
    return true;
  }

  Future<void> deletePhone(String phoneId) =>
      (delete(customerPhones)..where((t) => t.id.equals(phoneId))).go();

  /// Adds an address unless the customer already has the same text.
  Future<void> addAddress(String customerId, String address) async {
    final a = address.trim();
    if (a.isEmpty) return;
    final dup =
        await (select(customerAddresses)..where(
              (t) => t.customerId.equals(customerId) & t.address.equals(a),
            ))
            .getSingleOrNull();
    if (dup != null) return;
    await into(customerAddresses).insert(
      CustomerAddressesCompanion.insert(
        id: _uuid.v4(),
        customerId: customerId,
        address: a,
        createdAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> updateAddress(String addressId, String address) =>
      (update(customerAddresses)..where((t) => t.id.equals(addressId))).write(
        CustomerAddressesCompanion(address: Value(address.trim())),
      );

  Future<void> deleteAddress(String addressId) =>
      (delete(customerAddresses)..where((t) => t.id.equals(addressId))).go();

  /// Deletes the customer and their phones/addresses. Their past orders are
  /// kept (name/phone/address are stored on each order) and just unlinked.
  Future<void> deleteCustomer(String id) => transaction(() async {
    await (delete(customerPhones)..where((t) => t.customerId.equals(id))).go();
    await (delete(
      customerAddresses,
    )..where((t) => t.customerId.equals(id))).go();
    await (update(orders)..where((t) => t.customerId.equals(id))).write(
      const OrdersCompanion(customerId: Value(null)),
    );
    await (delete(customers)..where((t) => t.id.equals(id))).go();
  });

  /// Finds the customer by phone (or creates one), remembers a new address,
  /// and returns the customer id. Used when an order with a phone is paid.
  Future<String?> upsertFromOrder({
    required String name,
    required String phone,
    required String address,
  }) => transaction(() async {
    if (normalizePhone(phone).isEmpty) return null;
    var customer = await findByPhone(phone);
    final id =
        customer?.id ?? await createCustomer(name.isEmpty ? phone : name);
    if (customer == null) await addPhone(id, phone);
    // Only fill in a name that was missing; never overwrite a saved one.
    if (customer != null &&
        name.trim().isNotEmpty &&
        customer.name == normalizePhone(phone)) {
      await updateCustomer(id, name: name);
    }
    await addAddress(id, address);
    return id;
  });
}
