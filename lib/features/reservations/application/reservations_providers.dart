import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';

final allReservationsProvider = StreamProvider<List<Reservation>>((ref) {
  return ref.watch(reservationsDaoProvider).watchAll();
});
