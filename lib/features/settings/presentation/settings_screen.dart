import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';

import '../../../core/database/database_provider.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../auth/application/auth_provider.dart';
import '../application/db_backup_service.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late TextEditingController _businessNameController;
  late TextEditingController _addressController;
  late TextEditingController _phoneController;
  late TextEditingController _taxNumberController;
  late TextEditingController _footerController;
  late TextEditingController _currencyController;
  late TextEditingController _taxPercentController;
  bool _initialized = false;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    if (!_initialized) {
      _businessNameController = TextEditingController(text: settings.businessName);
      _addressController = TextEditingController(text: settings.address);
      _phoneController = TextEditingController(text: settings.phone);
      _taxNumberController = TextEditingController(text: settings.taxNumber);
      _footerController = TextEditingController(text: settings.footerMessage);
      _currencyController = TextEditingController(text: settings.currencySymbol);
      _taxPercentController = TextEditingController(text: settings.defaultTaxPercent.toStringAsFixed(0));
      _initialized = true;
    }

    final auth = ref.watch(authProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('الإعدادات'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_forward),
          onPressed: () => context.go('/home'),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SectionCard(
                title: 'بيانات المحل',
                children: [
                  TextField(controller: _businessNameController, decoration: const InputDecoration(labelText: 'اسم المحل')),
                  const Gap(10),
                  TextField(controller: _addressController, decoration: const InputDecoration(labelText: 'العنوان')),
                  const Gap(10),
                  TextField(controller: _phoneController, decoration: const InputDecoration(labelText: 'الهاتف')),
                  const Gap(10),
                  TextField(controller: _taxNumberController, decoration: const InputDecoration(labelText: 'الرقم الضريبي')),
                ],
              ),
              const Gap(16),
              _SectionCard(
                title: 'الفاتورة والضريبة',
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(controller: _currencyController, decoration: const InputDecoration(labelText: 'رمز العملة')),
                      ),
                      const Gap(10),
                      Expanded(
                        child: TextField(
                          controller: _taxPercentController,
                          decoration: const InputDecoration(labelText: 'نسبة الضريبة الافتراضية %'),
                          keyboardType: TextInputType.number,
                        ),
                      ),
                    ],
                  ),
                  const Gap(10),
                  TextField(
                    controller: _footerController,
                    decoration: const InputDecoration(labelText: 'رسالة تذييل الفاتورة'),
                    maxLines: 2,
                  ),
                  const Gap(10),
                  const ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.print_outlined),
                    title: Text('الطابعة'),
                    subtitle: Text('حراري 80مم (الافتراضي) — يمكن تغييره من نافذة الطباعة عند كل عملية'),
                  ),
                  const Gap(8),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: ElevatedButton(
                      onPressed: () => _save(),
                      child: const Text('حفظ الإعدادات'),
                    ),
                  ),
                ],
              ),
              const Gap(16),
              _SectionCard(
                title: 'اللغة',
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'ar', label: Text('العربية')),
                      ButtonSegment(value: 'en', label: Text('English')),
                    ],
                    selected: {settings.language},
                    onSelectionChanged: (v) => ref.read(settingsProvider.notifier).update(
                          settings.copyWith(language: v.first),
                        ),
                  ),
                ],
              ),
              const Gap(16),
              _SectionCard(
                title: 'الوردية',
                children: [
                  if (auth.shift != null) ...[
                    Text('بدأت الساعة: ${_fmt(auth.shift!.startedAt.toLocal())}'),
                    Text('الرصيد الافتتاحي: ${formatMoney(auth.shift!.openingCash)}'),
                    Text('المبيعات حتى الآن: ${formatMoney(auth.shift!.totalSales)}'),
                    const Gap(12),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
                      onPressed: () => _endShiftDialog(context, ref),
                      icon: const Icon(Icons.logout),
                      label: const Text('إنهاء الوردية'),
                    ),
                  ] else
                    const Text('لا توجد وردية نشطة'),
                ],
              ),
              const Gap(16),
              _SectionCard(
                title: 'النسخ الاحتياطي',
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _backup(context),
                          icon: const Icon(Icons.upload_outlined),
                          label: const Text('نسخ احتياطي'),
                        ),
                      ),
                      const Gap(10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _restore(context),
                          icon: const Icon(Icons.download_outlined),
                          label: const Text('استعادة'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const Gap(24),
            ],
          ),
        ),
      ),
    );
  }

  String _fmt(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  Future<void> _save() async {
    final current = ref.read(settingsProvider);
    await ref.read(settingsProvider.notifier).update(current.copyWith(
          businessName: _businessNameController.text.trim(),
          address: _addressController.text.trim(),
          phone: _phoneController.text.trim(),
          taxNumber: _taxNumberController.text.trim(),
          footerMessage: _footerController.text.trim(),
          currencySymbol: _currencyController.text.trim(),
          defaultTaxPercent: double.tryParse(_taxPercentController.text.trim()) ?? current.defaultTaxPercent,
        ));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ الإعدادات')));
    }
  }

  Future<void> _endShiftDialog(BuildContext context, WidgetRef ref) async {
    final shift = ref.read(authProvider).shift;
    if (shift == null) return;
    final expected = shift.openingCash + shift.totalSales;
    final controller = TextEditingController(text: (expected / 100).toStringAsFixed(2));

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            final counted = ((double.tryParse(controller.text.trim()) ?? 0) * 100).round();
            final diff = counted - expected;
            return AlertDialog(
              title: const Text('تسوية الدرج وإنهاء الوردية'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('الرصيد الافتتاحي: ${formatMoney(shift.openingCash)}'),
                  Text('المبيعات: ${formatMoney(shift.totalSales)}'),
                  Text('المتوقع في الدرج: ${formatMoney(expected)}'),
                  const Gap(12),
                  TextField(
                    controller: controller,
                    decoration: const InputDecoration(labelText: 'المبلغ الفعلي بالدرج'),
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    autofocus: true,
                  ),
                  const Gap(8),
                  Text(
                    diff == 0 ? 'مطابق' : (diff > 0 ? 'زيادة ${formatMoney(diff)}' : 'عجز ${formatMoney(-diff)}'),
                    style: TextStyle(color: diff == 0 ? AppColors.success : AppColors.danger, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              actions: [
                TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('إلغاء')),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('تأكيد وإنهاء'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true) return;
    final counted = ((double.tryParse(controller.text.trim()) ?? 0) * 100).round();
    await ref.read(authProvider.notifier).endShift(counted);
  }

  Future<void> _backup(BuildContext context) async {
    final result = await backupDatabaseToFile();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(result.message), backgroundColor: result.success ? AppColors.success : AppColors.danger),
    );
  }

  Future<void> _restore(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('استعادة نسخة احتياطية؟'),
        content: const Text('سيتم استبدال البيانات الحالية بالكامل، وسيُطلب منك إعادة تشغيل التطبيق.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('استعادة'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final db = ref.read(appDatabaseProvider);
    final result = await restoreDatabaseFromFile(db);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(result.message), backgroundColor: result.success ? AppColors.success : AppColors.danger),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const Gap(12),
            ...children,
          ],
        ),
      ),
    );
  }
}
