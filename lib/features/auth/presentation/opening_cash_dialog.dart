import 'package:flutter/material.dart';
import 'package:gap/gap.dart';

/// Shows a dialog asking for the opening cash amount (in EGP, converted to
/// piastres on return). Returns null if the user cancels.
Future<int?> showOpeningCashDialog(BuildContext context) {
  final controller = TextEditingController(text: '0');
  return showDialog<int>(
    context: context,
    barrierDismissible: false,
    builder: (context) {
      return AlertDialog(
        title: const Text('بدء الوردية'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('أدخل رصيد الدرج الافتتاحي (بالجنيه)'),
            const Gap(12),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(prefixIcon: Icon(Icons.payments_outlined)),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () {
              final value = double.tryParse(controller.text.trim()) ?? 0;
              Navigator.of(context).pop((value * 100).round());
            },
            child: const Text('بدء الوردية'),
          ),
        ],
      );
    },
  );
}
