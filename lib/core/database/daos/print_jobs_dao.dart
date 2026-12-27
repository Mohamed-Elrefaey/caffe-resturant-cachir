import 'dart:convert';

import 'package:drift/drift.dart';
import '../database.dart';
import '../tables.dart';

part 'print_jobs_dao.g.dart';

@DriftAccessor(tables: [PrintJobs])
class PrintJobsDao extends DatabaseAccessor<AppDatabase>
    with _$PrintJobsDaoMixin {
  PrintJobsDao(super.db);

  Future<void> insertJob(PrintJobsCompanion entry) =>
      into(printJobs).insert(entry);

  Future<PrintJob?> getById(String id) =>
      (select(printJobs)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<List<PrintJob>> jobsForOrder(String orderId) =>
      (select(printJobs)
            ..where((t) => t.orderId.equals(orderId))
            ..orderBy([
              (t) => OrderingTerm.asc(t.createdAt),
              (t) => OrderingTerm.asc(t.id),
            ]))
          .get();

  Future<List<PrintJob>> jobsForBatch(String batchId) =>
      (select(printJobs)..where((t) => t.batchId.equals(batchId))).get();

  /// Atomically moves a pending/failed job to "printing". Returns false if the
  /// job is already printing/printed/cancelled, so a job is never printed twice
  /// by concurrent calls (e.g. a double-clicked Retry).
  Future<bool> claim(String id) async {
    final n =
        await (update(printJobs)..where(
              (t) =>
                  t.id.equals(id) &
                  t.status.isIn([
                    PrintJobStatus.pending.name,
                    PrintJobStatus.failed.name,
                  ]),
            ))
            .write(
              const PrintJobsCompanion(status: Value(PrintJobStatus.printing)),
            );
    return n == 1;
  }

  Future<void> markPrinted(String id) =>
      (update(printJobs)..where((t) => t.id.equals(id))).write(
        PrintJobsCompanion(
          status: const Value(PrintJobStatus.printed),
          printedAt: Value(DateTime.now().toUtc()),
          error: const Value(''),
        ),
      );

  Future<void> markFailed(String id, String error) => customUpdate(
    'UPDATE print_jobs SET status = ?, error = ? WHERE id = ?',
    variables: [
      Variable.withString(PrintJobStatus.failed.name),
      Variable.withString(error),
      Variable.withString(id),
    ],
    updates: {printJobs},
  );

  Future<void> incrementRetry(String id) => customUpdate(
    'UPDATE print_jobs SET retry_count = retry_count + 1 WHERE id = ?',
    variables: [Variable.withString(id)],
    updates: {printJobs},
  );

  /// Creates a new job that re-uses the original payload. The original job,
  /// the batch and all sent quantities stay untouched.
  Future<String> createReprint(String originalId) => transaction(() async {
    final orig = await getById(originalId);
    if (orig == null) throw StateError('print job $originalId not found');
    final existing = await (select(
      printJobs,
    )..where((t) => t.id.like('$originalId-r%'))).get();
    final id = '$originalId-r${existing.length + 1}';
    final payload = jsonDecode(orig.payload) as Map<String, dynamic>
      ..['reprintOf'] = originalId;
    await into(printJobs).insert(
      PrintJobsCompanion.insert(
        id: id,
        orderId: Value(orig.orderId),
        batchId: Value(orig.batchId),
        printerId: Value(orig.printerId),
        printerSystemName: Value(orig.printerSystemName),
        ticketType: orig.ticketType,
        department: Value(orig.department),
        payload: Value(jsonEncode(payload)),
        copies: Value(orig.copies),
        createdAt: DateTime.now().toUtc(),
      ),
    );
    return id;
  });

  Stream<List<PrintJob>> watchRecent({int limit = 200}) =>
      (select(printJobs)
            ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
            ..limit(limit))
          .watch();

  /// Jobs interrupted mid-print (app closed) are surfaced as failed on startup.
  Future<void> recoverStuckJobs() =>
      (update(printJobs)..where(
            (t) => t.status.isIn([
              PrintJobStatus.printing.name,
              PrintJobStatus.pending.name,
            ]),
          ))
          .write(
            const PrintJobsCompanion(
              status: Value(PrintJobStatus.failed),
              error: Value('توقف البرنامج أثناء الطباعة'),
            ),
          );
}
