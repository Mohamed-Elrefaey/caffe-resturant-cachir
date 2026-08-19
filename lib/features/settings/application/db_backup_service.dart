import 'dart:io';

import 'package:file_picker/file_picker.dart';

import '../../../core/database/connection/connection.dart';
import '../../../core/database/database.dart';

class BackupResult {
  final bool success;
  final String message;
  const BackupResult(this.success, this.message);
}

Future<BackupResult> backupDatabaseToFile() async {
  final dbFile = await databaseFile();
  if (!await dbFile.exists()) {
    return const BackupResult(false, 'لا توجد قاعدة بيانات لنسخها احتياطيًا');
  }

  final timestamp = DateTime.now().millisecondsSinceEpoch;
  final savePath = await FilePicker.platform.saveFile(
    dialogTitle: 'اختر مكان حفظ النسخة الاحتياطية',
    fileName: 'cafe_pos_backup_$timestamp.sqlite',
  );

  if (savePath == null) return const BackupResult(false, 'تم إلغاء العملية');

  await dbFile.copy(savePath);
  return BackupResult(true, 'تم حفظ النسخة الاحتياطية في: $savePath');
}

/// Restores the database from a user-picked backup file. Closes [db] first
/// since the sqlite file is locked while a connection is open; the caller
/// must prompt the user to restart the app afterwards to reopen it.
Future<BackupResult> restoreDatabaseFromFile(AppDatabase db) async {
  final picked = await FilePicker.platform.pickFiles(
    dialogTitle: 'اختر ملف النسخة الاحتياطية',
    type: FileType.custom,
    allowedExtensions: ['sqlite', 'db'],
  );

  if (picked == null || picked.files.single.path == null) {
    return const BackupResult(false, 'تم إلغاء العملية');
  }

  final sourcePath = picked.files.single.path!;
  final dbFile = await databaseFile();

  await db.close();
  await File(sourcePath).copy(dbFile.path);

  return const BackupResult(true, 'تم استعادة النسخة الاحتياطية. أعد تشغيل التطبيق لتفعيلها.');
}
