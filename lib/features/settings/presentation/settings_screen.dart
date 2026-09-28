import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../../../core/database/database_provider.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../auth/application/auth_provider.dart';
import '../../customers/presentation/customers_screen.dart';
import '../../employees/presentation/employees_screen.dart';
import '../../expenses/presentation/expenses_screen.dart';
import '../../menu_management/presentation/menu_management_screen.dart';
import '../../orders/presentation/orders_screen.dart';
import '../../printers/presentation/print_jobs_screen.dart';
import '../../printers/presentation/printers_screen.dart';
import '../../reports/presentation/reports_screen.dart';
import '../application/db_backup_service.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  int _section = 0;
  bool _collapsed = false;

  late TextEditingController _businessNameController;
  late TextEditingController _addressController;
  late TextEditingController _phoneController;
  late TextEditingController _taxNumberController;
  late TextEditingController _commercialRegController;
  late TextEditingController _footerController;
  late TextEditingController _currencyController;
  late TextEditingController _taxPercentController;
  final Map<String, TextEditingController> _contact = {};
  bool _initialized = false;

  @override
  void dispose() {
    if (_initialized) {
      _businessNameController.dispose();
      _addressController.dispose();
      _phoneController.dispose();
      _taxNumberController.dispose();
      _commercialRegController.dispose();
      _footerController.dispose();
      _currencyController.dispose();
      _taxPercentController.dispose();
      for (final c in _contact.values) {
        c.dispose();
      }
    }
    super.dispose();
  }

  void _initControllers(AppSettings s) {
    if (_initialized) return;
    _businessNameController = TextEditingController(text: s.businessName);
    _addressController = TextEditingController(text: s.address);
    _phoneController = TextEditingController(text: s.phone);
    _taxNumberController = TextEditingController(text: s.taxNumber);
    _commercialRegController = TextEditingController(
      text: s.commercialRegistration,
    );
    _footerController = TextEditingController(text: s.footerMessage);
    _currencyController = TextEditingController(text: s.currencySymbol);
    _taxPercentController = TextEditingController(
      text: s.defaultTaxPercent.toStringAsFixed(0),
    );
    _contact
      ..['secondaryPhone'] = TextEditingController(text: s.secondaryPhone)
      ..['whatsapp'] = TextEditingController(text: s.whatsapp)
      ..['website'] = TextEditingController(text: s.website)
      ..['facebook'] = TextEditingController(text: s.facebook)
      ..['instagram'] = TextEditingController(text: s.instagram);
    _initialized = true;
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    _initControllers(settings);

    final sections = <_AdminSection>[
      _AdminSection(
        Icons.settings_outlined,
        'الإعدادات العامة',
        () => Scaffold(
          appBar: AppBar(
            title: const Text('الإعدادات العامة'),
            automaticallyImplyLeading: false,
          ),
          body: _GeneralTab(
            businessNameController: _businessNameController,
            addressController: _addressController,
            phoneController: _phoneController,
            taxNumberController: _taxNumberController,
            commercialRegController: _commercialRegController,
            footerController: _footerController,
            currencyController: _currencyController,
            taxPercentController: _taxPercentController,
            contactControllers: _contact,
            onSave: _save,
            onPickLogo: _pickLogo,
          ),
        ),
      ),
      _AdminSection(
        Icons.print_outlined,
        'الطابعات',
        () => const PrintersScreen(),
      ),
      _AdminSection(
        Icons.restaurant_menu_outlined,
        'القائمة والأصناف',
        () => const MenuManagementScreen(),
      ),
      _AdminSection(
        Icons.bar_chart_outlined,
        'التقارير',
        () => const ReportsScreen(),
      ),
      _AdminSection(
        Icons.badge_outlined,
        'الموظفون',
        () => const EmployeesScreen(),
      ),
      _AdminSection(
        Icons.people_alt_outlined,
        'العملاء',
        () => const CustomersScreen(),
      ),
      _AdminSection(
        Icons.request_quote_outlined,
        'المصروفات',
        () => const ExpensesScreen(),
      ),
      _AdminSection(
        Icons.receipt_long_outlined,
        'الطلبات',
        () => const OrdersScreen(),
      ),
      _AdminSection(
        Icons.print_disabled_outlined,
        'سجل الطباعة',
        () => const PrintJobsScreen(),
      ),
      _AdminSection(
        Icons.history,
        'سجل العمليات',
        () => const AuditLogScreen(),
      ),
    ];

    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AdminDrawer(
            sections: sections,
            selected: _section,
            onSelect: (i) => setState(() => _section = i),
            collapsed: _collapsed,
            onToggle: () => setState(() => _collapsed = !_collapsed),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: KeyedSubtree(
              key: ValueKey(_section),
              child: sections[_section].builder(),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickLogo() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
    );
    if (files.isEmpty) return;
    final path = files.first.path;
    if (path == null) return;
    final current = ref.read(settingsProvider);
    await ref
        .read(settingsProvider.notifier)
        .update(current.copyWith(logoPath: path));
  }

  Future<void> _save() async {
    final current = ref.read(settingsProvider);
    await ref
        .read(settingsProvider.notifier)
        .update(
          current.copyWith(
            businessName: _businessNameController.text.trim(),
            address: _addressController.text.trim(),
            phone: _phoneController.text.trim(),
            secondaryPhone: _contact['secondaryPhone']!.text.trim(),
            whatsapp: _contact['whatsapp']!.text.trim(),
            website: _contact['website']!.text.trim(),
            facebook: _contact['facebook']!.text.trim(),
            instagram: _contact['instagram']!.text.trim(),
            taxNumber: _taxNumberController.text.trim(),
            commercialRegistration: _commercialRegController.text.trim(),
            footerMessage: _footerController.text.trim(),
            currencySymbol: _currencyController.text.trim(),
            defaultTaxPercent:
                double.tryParse(_taxPercentController.text.trim()) ??
                current.defaultTaxPercent,
          ),
        );
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تم حفظ الإعدادات')));
    }
  }
}

// ─── Tab 1: General Settings ──────────────────────────────────────────────────

class _GeneralTab extends ConsumerWidget {
  const _GeneralTab({
    required this.businessNameController,
    required this.addressController,
    required this.phoneController,
    required this.taxNumberController,
    required this.commercialRegController,
    required this.footerController,
    required this.currencyController,
    required this.taxPercentController,
    required this.contactControllers,
    required this.onSave,
    required this.onPickLogo,
  });

  final TextEditingController businessNameController;
  final TextEditingController addressController;
  final TextEditingController phoneController;
  final TextEditingController taxNumberController;
  final TextEditingController commercialRegController;
  final TextEditingController footerController;
  final TextEditingController currencyController;
  final TextEditingController taxPercentController;
  final Map<String, TextEditingController> contactControllers;
  final Future<void> Function() onSave;
  final Future<void> Function() onPickLogo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final auth = ref.watch(authProvider);

    final store = _SectionCard(
      title: 'بيانات المحل',
      children: [
        Row(
          children: [
            if (settings.logoPath.isNotEmpty &&
                File(settings.logoPath).existsSync())
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(
                  File(settings.logoPath),
                  width: 80,
                  height: 80,
                  fit: BoxFit.contain,
                ),
              )
            else
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.image_outlined,
                  size: 40,
                  color: Colors.grey,
                ),
              ),
            const Gap(12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ElevatedButton.icon(
                  onPressed: onPickLogo,
                  icon: const Icon(Icons.upload_outlined, size: 16),
                  label: const Text('رفع لوجو'),
                ),
                if (settings.logoPath.isNotEmpty) ...[
                  const Gap(6),
                  TextButton.icon(
                    onPressed: () => ref
                        .read(settingsProvider.notifier)
                        .update(settings.copyWith(logoPath: '')),
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text('حذف'),
                    style: TextButton.styleFrom(foregroundColor: Colors.red),
                  ),
                ],
              ],
            ),
          ],
        ),
        const Gap(12),
        TextField(
          controller: businessNameController,
          decoration: const InputDecoration(labelText: 'اسم المحل / الكافيه'),
        ),
        const Gap(10),
        TextField(
          controller: addressController,
          minLines: 1,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'العنوان (يمكن أكثر من سطر)',
          ),
        ),
        const Gap(10),
        TextField(
          controller: phoneController,
          decoration: const InputDecoration(labelText: 'رقم الهاتف'),
        ),
        for (final (key, label) in const [
          ('secondaryPhone', 'رقم هاتف إضافي (اختياري)'),
          ('whatsapp', 'واتساب (اختياري)'),
          ('website', 'الموقع الإلكتروني (اختياري)'),
          ('facebook', 'فيسبوك (اختياري)'),
          ('instagram', 'إنستجرام (اختياري)'),
        ]) ...[
          const Gap(10),
          TextField(
            controller: contactControllers[key],
            decoration: InputDecoration(labelText: label),
          ),
        ],
        const Gap(10),
        TextField(
          controller: taxNumberController,
          decoration: const InputDecoration(labelText: 'الرقم الضريبي'),
        ),
        const Gap(10),
        TextField(
          controller: commercialRegController,
          decoration: const InputDecoration(labelText: 'السجل التجاري'),
        ),
      ],
    );
    final invoice = _SectionCard(
      title: 'الفاتورة والضريبة',
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: currencyController,
                decoration: const InputDecoration(labelText: 'رمز العملة'),
              ),
            ),
            const Gap(10),
            Expanded(
              child: TextField(
                controller: taxPercentController,
                decoration: const InputDecoration(
                  labelText: 'نسبة الضريبة الافتراضية %',
                ),
                keyboardType: TextInputType.number,
              ),
            ),
          ],
        ),
        const Gap(10),
        TextField(
          controller: footerController,
          decoration: const InputDecoration(labelText: 'رسالة تذييل الفاتورة'),
          maxLines: 2,
        ),
      ],
    );
    final others = <Widget>[
      _SectionCard(
        title: 'اللغة',
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'ar', label: Text('العربية')),
              ButtonSegment(value: 'en', label: Text('English')),
            ],
            selected: {settings.language},
            onSelectionChanged: (v) => ref
                .read(settingsProvider.notifier)
                .update(settings.copyWith(language: v.first)),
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
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.danger,
              ),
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
                  onPressed: () => backupDatabaseToFile(),
                  icon: const Icon(Icons.upload_outlined),
                  label: const Text('نسخ احتياطي'),
                ),
              ),
              const Gap(10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _restoreDialog(context, ref),
                  icon: const Icon(Icons.download_outlined),
                  label: const Text('استعادة'),
                ),
              ),
            ],
          ),
        ],
      ),
    ];
    final save = Align(
      alignment: AlignmentDirectional.centerEnd,
      child: ElevatedButton.icon(
        onPressed: onSave,
        icon: const Icon(Icons.save_outlined),
        label: const Text('حفظ الإعدادات'),
      ),
    );

    // Uses the full width: two columns on wide screens, stacked when narrow.
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: wide
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: store),
                        const Gap(20),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [invoice, const Gap(16), ...others],
                          ),
                        ),
                      ],
                    ),
                    const Gap(16),
                    save,
                    const Gap(24),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    store,
                    const Gap(16),
                    invoice,
                    const Gap(16),
                    save,
                    const Gap(16),
                    ...others,
                    const Gap(24),
                  ],
                ),
        );
      },
    );
  }

  String _fmt(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  Future<void> _endShiftDialog(BuildContext context, WidgetRef ref) async {
    final shift = ref.read(authProvider).shift;
    if (shift == null) return;
    final expected = shift.openingCash + shift.totalSales;
    final controller = TextEditingController(
      text: (expected / 100).toStringAsFixed(2),
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          final counted = ((double.tryParse(controller.text.trim()) ?? 0) * 100)
              .round();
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
                  decoration: const InputDecoration(
                    labelText: 'المبلغ الفعلي بالدرج',
                  ),
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  autofocus: true,
                ),
                const Gap(8),
                Text(
                  diff == 0
                      ? 'مطابق'
                      : (diff > 0
                            ? 'زيادة ${formatMoney(diff)}'
                            : 'عجز ${formatMoney(-diff)}'),
                  style: TextStyle(
                    color: diff == 0 ? AppColors.success : AppColors.danger,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.danger,
                ),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('تأكيد وإنهاء'),
              ),
            ],
          );
        },
      ),
    );
    if (confirmed != true) return;
    final counted = ((double.tryParse(controller.text.trim()) ?? 0) * 100)
        .round();
    await ref.read(authProvider.notifier).endShift(counted);
  }

  Future<void> _restoreDialog(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('استعادة نسخة احتياطية؟'),
        content: const Text(
          'سيتم استبدال البيانات الحالية بالكامل، وسيُطلب منك إعادة تشغيل التطبيق.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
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
    await restoreDatabaseFromFile(db);
  }
}

// ─── Admin side drawer ────────────────────────────────────────────────────────

class _AdminSection {
  const _AdminSection(this.icon, this.title, this.builder);
  final IconData icon;
  final String title;
  final Widget Function() builder;
}

/// Always-visible side drawer: one click switches the admin section.
/// Can collapse to icons only to give the content more room.
class _AdminDrawer extends ConsumerWidget {
  const _AdminDrawer({
    required this.sections,
    required this.selected,
    required this.onSelect,
    required this.collapsed,
    required this.onToggle,
  });

  final List<_AdminSection> sections;
  final int selected;
  final ValueChanged<int> onSelect;
  final bool collapsed;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final hasLogo =
        settings.logoPath.isNotEmpty && File(settings.logoPath).existsSync();
    return SizedBox(
      width: collapsed ? 72 : 240,
      child: Material(
        elevation: 2,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: collapsed
                          ? MainAxisAlignment.center
                          : MainAxisAlignment.spaceBetween,
                      children: [
                        if (!collapsed)
                          Icon(
                            Icons.admin_panel_settings_outlined,
                            color: AppColors.gold,
                            size: 28,
                          ),
                        IconButton(
                          tooltip: collapsed
                              ? 'تكبير القائمة'
                              : 'تصغير القائمة',
                          icon: Icon(collapsed ? Icons.menu_open : Icons.menu),
                          onPressed: onToggle,
                        ),
                      ],
                    ),
                    if (!collapsed) ...[
                      if (hasLogo)
                        Image.file(
                          File(settings.logoPath),
                          height: 56,
                          fit: BoxFit.contain,
                        ),
                      const Gap(6),
                      Text(
                        settings.businessName,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        'لوحة الإدارة',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  children: [
                    for (final (i, s) in sections.indexed)
                      Tooltip(
                        message: collapsed ? s.title : '',
                        child: ListTile(
                          selected: i == selected,
                          selectedTileColor: AppColors.gold.withValues(
                            alpha: 0.15,
                          ),
                          leading: Icon(
                            s.icon,
                            color: i == selected ? AppColors.gold : null,
                          ),
                          title: collapsed ? null : Text(s.title),
                          onTap: () => onSelect(i),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.home_outlined),
                title: collapsed ? null : const Text('رجوع للرئيسية'),
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Shared Widgets ───────────────────────────────────────────────────────────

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
