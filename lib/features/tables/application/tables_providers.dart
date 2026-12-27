import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';

final sectionsProvider = StreamProvider<List<Section>>((ref) {
  return ref.watch(sectionsTablesDaoProvider).watchSections();
});

final tablesForSectionProvider =
    StreamProvider.family<List<TablesTbData>, String>((ref, sectionId) {
      return ref
          .watch(sectionsTablesDaoProvider)
          .watchTablesBySection(sectionId);
    });

final openOrderForTableProvider = StreamProvider.family<Order?, String>((
  ref,
  tableId,
) {
  return ref.watch(ordersDaoProvider).watchOpenOrderForTable(tableId);
});

final upcomingReservationForTableProvider =
    StreamProvider.family<Reservation?, String>((ref, tableId) {
      return ref.watch(reservationsDaoProvider).watchUpcomingForTable(tableId);
    });
