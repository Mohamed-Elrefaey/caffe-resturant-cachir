import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';
import '../../../core/database/tables.dart';
import '../../../core/theme/app_colors.dart';
import '../../orders/application/orders_list_providers.dart';
import '../../orders/presentation/pos_screen.dart';
import '../application/reservations_providers.dart';

const _uuid = Uuid();

String _reservationStatusLabel(ReservationStatus s) {
  switch (s) {
    case ReservationStatus.upcoming:
      return 'قادم';
    case ReservationStatus.seated:
      return 'تم الإجلاس';
    case ReservationStatus.cancelled:
      return 'ملغي';
  }
}

class ReservationsScreen extends ConsumerStatefulWidget {
  const ReservationsScreen({super.key});

  @override
  ConsumerState<ReservationsScreen> createState() => _ReservationsScreenState();
}

class _ReservationsScreenState extends ConsumerState<ReservationsScreen> {
  bool _calendarView = true;
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;

  @override
  Widget build(BuildContext context) {
    final reservationsAsync = ref.watch(allReservationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('الحجوزات'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_forward),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          IconButton(
            icon: Icon(
              _calendarView
                  ? Icons.view_list_outlined
                  : Icons.calendar_month_outlined,
            ),
            tooltip: _calendarView ? 'عرض القائمة' : 'عرض التقويم',
            onPressed: () => setState(() => _calendarView = !_calendarView),
          ),
          const Gap(8),
        ],
      ),
      body: reservationsAsync.when(
        data: (reservations) {
          final byDay = <DateTime, List<Reservation>>{};
          for (final r in reservations) {
            final local = r.reservedAt.toLocal();
            final day = DateTime(local.year, local.month, local.day);
            byDay.putIfAbsent(day, () => []).add(r);
          }

          List<Reservation> visible;
          if (_calendarView && _selectedDay != null) {
            final day = DateTime(
              _selectedDay!.year,
              _selectedDay!.month,
              _selectedDay!.day,
            );
            visible = byDay[day] ?? [];
          } else {
            visible = reservations;
          }
          visible = [...visible]
            ..sort((a, b) => a.reservedAt.compareTo(b.reservedAt));

          return Column(
            children: [
              if (_calendarView)
                TableCalendar<Reservation>(
                  locale: 'ar',
                  firstDay: DateTime.now().subtract(const Duration(days: 365)),
                  lastDay: DateTime.now().add(const Duration(days: 365)),
                  focusedDay: _focusedDay,
                  selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
                  eventLoader: (day) {
                    final key = DateTime(day.year, day.month, day.day);
                    return byDay[key] ?? [];
                  },
                  onDaySelected: (selected, focused) {
                    setState(() {
                      _selectedDay = selected;
                      _focusedDay = focused;
                    });
                  },
                  calendarStyle: const CalendarStyle(
                    markerDecoration: BoxDecoration(
                      color: AppColors.gold,
                      shape: BoxShape.circle,
                    ),
                    selectedDecoration: BoxDecoration(
                      color: AppColors.gold,
                      shape: BoxShape.circle,
                    ),
                    todayDecoration: BoxDecoration(
                      color: AppColors.info,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              const Divider(height: 1),
              Expanded(
                child: visible.isEmpty
                    ? const Center(child: Text('لا توجد حجوزات'))
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: visible.length,
                        itemBuilder: (context, i) =>
                            _ReservationCard(reservation: visible[i]),
                      ),
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('خطأ: $e')),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addReservationDialog(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('حجز جديد'),
      ),
    );
  }

  Future<void> _addReservationDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final tables = await ref.read(sectionsTablesDaoProvider).allTables();
    if (!context.mounted) return;
    if (tables.isEmpty) return;

    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final partySizeController = TextEditingController(text: '2');
    final notesController = TextEditingController();
    TablesTbData? selectedTable = tables.first;
    DateTime dateTime = DateTime.now().add(const Duration(hours: 1));

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('حجز جديد'),
              content: SizedBox(
                width: 380,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: nameController,
                        decoration: const InputDecoration(
                          labelText: 'اسم العميل',
                        ),
                        autofocus: true,
                      ),
                      TextField(
                        controller: phoneController,
                        decoration: const InputDecoration(
                          labelText: 'رقم الهاتف',
                        ),
                      ),
                      TextField(
                        controller: partySizeController,
                        decoration: const InputDecoration(
                          labelText: 'عدد الأفراد',
                        ),
                        keyboardType: TextInputType.number,
                      ),
                      const Gap(8),
                      DropdownButtonFormField<TablesTbData>(
                        initialValue: selectedTable,
                        decoration: const InputDecoration(labelText: 'الطاولة'),
                        items: [
                          for (final t in tables)
                            DropdownMenuItem(value: t, child: Text(t.name)),
                        ],
                        onChanged: (v) => setState(() => selectedTable = v),
                      ),
                      const Gap(8),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('التاريخ والوقت'),
                        subtitle: Text(
                          '${dateTime.year}/${dateTime.month}/${dateTime.day} - ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}',
                        ),
                        trailing: const Icon(Icons.edit_calendar_outlined),
                        onTap: () async {
                          final date = await showDatePicker(
                            context: context,
                            initialDate: dateTime,
                            firstDate: DateTime.now().subtract(
                              const Duration(days: 1),
                            ),
                            lastDate: DateTime.now().add(
                              const Duration(days: 365),
                            ),
                          );
                          if (date == null || !context.mounted) return;
                          final time = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay.fromDateTime(dateTime),
                          );
                          if (time == null) return;
                          setState(() {
                            dateTime = DateTime(
                              date.year,
                              date.month,
                              date.day,
                              time.hour,
                              time.minute,
                            );
                          });
                        },
                      ),
                      TextField(
                        controller: notesController,
                        decoration: const InputDecoration(labelText: 'ملاحظات'),
                        maxLines: 2,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('إلغاء'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('تأكيد الحجز'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || selectedTable == null) return;
    await ref
        .read(reservationsDaoProvider)
        .insertReservation(
          ReservationsCompanion.insert(
            id: _uuid.v4(),
            tableId: selectedTable!.id,
            customerName: nameController.text.trim().isEmpty
                ? 'عميل'
                : nameController.text.trim(),
            customerPhone: Value(phoneController.text.trim()),
            partySize: Value(
              int.tryParse(partySizeController.text.trim()) ?? 2,
            ),
            reservedAt: dateTime.toUtc(),
            notes: Value(notesController.text.trim()),
          ),
        );
  }
}

class _ReservationCard extends ConsumerWidget {
  const _ReservationCard({required this.reservation});

  final Reservation reservation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tableAsync = ref.watch(tableNameProvider(reservation.tableId));
    final local = reservation.reservedAt.toLocal();
    final isUpcoming = reservation.status == ReservationStatus.upcoming;
    final dateStr =
        '${local.year}/${local.month.toString().padLeft(2, '0')}/${local.day.toString().padLeft(2, '0')} - ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      color: isUpcoming ? AppColors.gold.withValues(alpha: 0.08) : null,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppColors.gold.withValues(alpha: 0.2),
          child: Text('${reservation.partySize}'),
        ),
        title: Text(
          '${reservation.customerName} · ${tableAsync.value ?? '...'}',
        ),
        subtitle: Text(
          '$dateStr${reservation.customerPhone.isNotEmpty ? ' · ${reservation.customerPhone}' : ''}',
        ),
        trailing: Chip(
          label: Text(
            _reservationStatusLabel(reservation.status),
            style: const TextStyle(fontSize: 12),
          ),
          visualDensity: VisualDensity.compact,
        ),
        onTap: isUpcoming ? () => _showActions(context, ref) : null,
      ),
    );
  }

  void _showActions(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.event_seat_outlined),
                title: const Text('إجلاس العميل'),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  await ref
                      .read(reservationsDaoProvider)
                      .updateReservation(
                        ReservationsCompanion(
                          id: Value(reservation.id),
                          status: const Value(ReservationStatus.seated),
                        ),
                      );
                  if (context.mounted) {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PosScreen(tableId: reservation.tableId),
                      ),
                    );
                  }
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.cancel_outlined,
                  color: AppColors.danger,
                ),
                title: const Text('إلغاء الحجز'),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  await ref
                      .read(reservationsDaoProvider)
                      .updateReservation(
                        ReservationsCompanion(
                          id: Value(reservation.id),
                          status: const Value(ReservationStatus.cancelled),
                        ),
                      );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
