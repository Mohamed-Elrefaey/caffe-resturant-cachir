import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';
import '../../../core/database/tables.dart';
import '../../auth/application/auth_provider.dart';
import '../../orders/application/order_workflow_service.dart';

final _jobsProvider = StreamProvider<List<PrintJob>>(
  (ref) => ref.watch(printJobsDaoProvider).watchRecent(),
);

final _auditProvider = StreamProvider<List<AuditLog>>(
  (ref) => ref.watch(ordersDaoProvider).watchAuditLogs(),
);

final _employeeNamesProvider = StreamProvider<Map<String, String>>(
  (ref) => ref
      .watch(employeesDaoProvider)
      .watchAll()
      .map((list) => {for (final e in list) e.id: e.name}),
);

String _fmt(DateTime d) {
  final l = d.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
}

String _ticketLabel(String type) => switch (type) {
      'kitchen' => 'تذكرة مطبخ',
      'bar' => 'تذكرة بار',
      'category' => 'تذكرة قسم',
      'receipt' => 'فاتورة عميل',
      'delivery_receipt' => 'ريسيت دليفري',
      _ => type,
    };

class PrintJobsScreen extends ConsumerWidget {
  const PrintJobsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobs = ref.watch(_jobsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('سجل الطباعة')),
      body: jobs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (list) => list.isEmpty
            ? const Center(child: Text('لا توجد مهام طباعة'))
            : ListView.separated(
                itemCount: list.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) => _JobTile(job: list[i]),
              ),
      ),
    );
  }
}

class _JobTile extends ConsumerStatefulWidget {
  const _JobTile({required this.job});
  final PrintJob job;

  @override
  ConsumerState<_JobTile> createState() => _JobTileState();
}

class _JobTileState extends ConsumerState<_JobTile> {
  bool _working = false;

  @override
  Widget build(BuildContext context) {
    final j = widget.job;
    final (color, text) = switch (j.status) {
      PrintJobStatus.printed => (Colors.green, 'تمت'),
      PrintJobStatus.failed => (Colors.red, 'فشلت'),
      PrintJobStatus.printing => (Colors.blue, 'جاري الطباعة'),
      PrintJobStatus.pending => (Colors.orange, 'في الانتظار'),
      PrintJobStatus.cancelled => (Colors.grey, 'ملغاة'),
    };
    final isReprint = j.id.contains('-r');
    return ListTile(
      leading: Icon(Icons.print, color: color),
      title: Text('${_ticketLabel(j.ticketType)}${isReprint ? ' (إعادة طباعة)' : ''} • '
          '${j.printerSystemName.isEmpty ? 'الطابعة الافتراضية' : j.printerSystemName}'),
      subtitle: Text([
        _fmt(j.createdAt),
        if (j.retryCount > 0) 'محاولات إعادة: ${j.retryCount}',
        if (j.error.isNotEmpty) j.error,
      ].join('  •  ')),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Chip(label: Text(text), backgroundColor: color.withValues(alpha: 0.15)),
          if (j.status == PrintJobStatus.failed)
            TextButton(onPressed: _working ? null : _retry, child: const Text('إعادة المحاولة')),
          if (j.status == PrintJobStatus.printed)
            TextButton(onPressed: _working ? null : _reprint, child: const Text('إعادة طباعة')),
        ],
      ),
    );
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _working = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _retry() => _run(() => ref
      .read(orderWorkflowProvider)
      .retryJob(widget.job.id, employeeId: ref.read(authProvider).employee?.id));

  Future<void> _reprint() => _run(() => ref
      .read(orderWorkflowProvider)
      .reprintJob(widget.job.id, employeeId: ref.read(authProvider).employee?.id));
}

String _actionLabel(String a) => switch (a) {
      'create_order' => 'إنشاء طلب',
      'add_item' => 'إضافة صنف',
      'modify_item' => 'تعديل صنف',
      'send_to_kitchen' => 'إرسال للمطبخ',
      'send_additional' => 'إرسال إضافة',
      'pay_order' => 'دفع',
      'discount' => 'خصم',
      'reprint' => 'إعادة طباعة',
      'print_retry' => 'إعادة محاولة طباعة',
      'cancel_order' => 'إلغاء طلب',
      'cancel_sent_item' => 'إلغاء صنف مُرسل',
      'price_change' => 'تغيير سعر',
      'table_transfer' => 'نقل طاولة',
      'table_merge' => 'دمج طاولات',
      _ => a,
    };

class AuditLogScreen extends ConsumerWidget {
  const AuditLogScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logs = ref.watch(_auditProvider);
    final names = ref.watch(_employeeNamesProvider).value ?? const {};
    return Scaffold(
      appBar: AppBar(title: const Text('سجل العمليات')),
      body: logs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (list) => list.isEmpty
            ? const Center(child: Text('لا توجد عمليات مسجلة'))
            : ListView.separated(
                itemCount: list.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final l = list[i];
                  return ListTile(
                    dense: true,
                    title: Text('${_actionLabel(l.action)} • ${names[l.employeeId] ?? '-'}'),
                    subtitle: Text(l.details),
                    trailing: Text(_fmt(l.createdAt)),
                  );
                },
              ),
      ),
    );
  }
}
