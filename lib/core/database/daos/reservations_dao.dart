import 'package:drift/drift.dart';
import '../database.dart';
import '../tables.dart';

part 'reservations_dao.g.dart';

@DriftAccessor(tables: [Reservations])
class ReservationsDao extends DatabaseAccessor<AppDatabase>
    with _$ReservationsDaoMixin {
  ReservationsDao(super.db);

  Stream<List<Reservation>> watchAll() {
    return (select(
      reservations,
    )..orderBy([(t) => OrderingTerm(expression: t.reservedAt)])).watch();
  }

  Stream<List<Reservation>> watchUpcoming() {
    return (select(reservations)
          ..where((t) => t.status.equalsValue(ReservationStatus.upcoming))
          ..orderBy([(t) => OrderingTerm(expression: t.reservedAt)]))
        .watch();
  }

  Future<int> insertReservation(ReservationsCompanion entry) =>
      into(reservations).insert(entry);

  Future<bool> updateReservation(ReservationsCompanion entry) async {
    final rows = await (update(
      reservations,
    )..where((t) => t.id.equals(entry.id.value))).write(entry);
    return rows > 0;
  }

  Future<int> deleteReservation(String id) =>
      (delete(reservations)..where((t) => t.id.equals(id))).go();

  Stream<Reservation?> watchUpcomingForTable(String tableId) {
    return (select(reservations)
          ..where(
            (t) =>
                t.tableId.equals(tableId) &
                t.status.equalsValue(ReservationStatus.upcoming),
          )
          ..orderBy([(t) => OrderingTerm(expression: t.reservedAt)]))
        .watchSingleOrNull();
  }
}
