import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:time_personeli/data/app_database.dart';
import 'package:time_personeli/data/repository.dart';
import 'package:time_personeli/models/jalali_month.dart';
import 'package:time_personeli/models/law_parameters.dart';
import 'package:time_personeli/models/law_version.dart';
import 'package:time_personeli/models/monthly_calc.dart';
import 'package:time_personeli/models/payroll_result.dart';
import 'package:time_personeli/services/law_version_service.dart';

/// The snapshot rule is enforced in [LawVersionService], so these tests drive
/// it against a real (temporary) SQLite file.
void main() {
  late Directory tempDir;
  late AppDatabase database;
  late Repository repository;
  late LawVersionService service;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('time_personeli_rules_');
    database = await AppDatabase.open(path: p.join(tempDir.path, 'test.db'));
    repository = Repository(database);
    service = LawVersionService(repository);
  });

  tearDown(() async {
    await database.close();
    tempDir.deleteSync(recursive: true);
  });

  LawVersion version(String label, {int id = 0}) => LawVersion(
        id: id == 0 ? null : id,
        label: label,
        effectiveFrom: DateTime(2025, 3, 21),
        parameters: LawParameters.initial(),
        note: '',
        createdAt: DateTime(2025, 3, 21),
      );

  /// Saves a monthly snapshot that points at [lawVersionId], which is what
  /// locks a version.
  Future<void> saveSnapshotFor(int lawVersionId) async {
    const JalaliMonth month = JalaliMonth(1404, 1);
    final PayrollResult result = PayrollResult(
      monthKey: month.key,
      ruleVersionLabel: 'locked',
      computedAt: DateTime(2025, 4, 1),
      workedDays: 0,
      missionDays: 0,
      paidLeaveDays: 0,
      unpaidLeaveDays: 0,
      regularHours: 0,
      overtimeMinutes: 0,
      overtimeHours: 0,
      nightHours: 0,
      holidayHours: 0,
      dailyRateRial: 0,
      hourlyRateRial: 0,
      baseSalaryRial: 0,
      seniorityPayRial: 0,
      housingAllowanceRial: 0,
      foodAllowanceRial: 0,
      overtimePayRial: 0,
      nightShiftPayRial: 0,
      holidayPayRial: 0,
      missionPayRial: 0,
      otherEarningsRial: 0,
      grossEarningsRial: 0,
      insuranceEmployeeRial: 0,
      insuranceEmployerRial: 0,
      insuranceBaseRial: 0,
      taxableIncomeRial: 0,
      taxRial: 0,
      unpaidLeaveDeductionRial: 0,
      otherDeductionsRial: 0,
      netPayRial: 0,
    );
    await repository.saveMonthlyCalc(
      MonthlyCalc(
        monthKey: month.key,
        monthStart: month.firstDay,
        lawVersionId: lawVersionId,
        lawVersionLabel: 'locked',
        parameters: LawParameters.initial(),
        result: result,
        computedAt: DateTime(2025, 4, 1),
      ),
    );
  }

  test('deleting an unreferenced version succeeds', () async {
    final int id = await repository.insertLawVersion(version('نسخه آزاد'));

    expect(await service.isReferenced(id), isFalse);
    await service.delete(id);

    expect(await repository.lawVersions(), isEmpty);
  });

  test('deleting a referenced version fails and keeps the row', () async {
    final int id = await repository.insertLawVersion(version('نسخه قفل'));
    await saveSnapshotFor(id);

    expect(await service.isReferenced(id), isTrue);
    await expectLater(
      service.delete(id),
      throwsA(isA<LawVersionInUseException>()),
    );

    final List<LawVersion> rows = await repository.lawVersions();
    expect(rows, hasLength(1));
    expect(rows.single.id, id);
  });

  test('editing an unreferenced version updates the same row', () async {
    final int id = await repository.insertLawVersion(version('نسخه آزاد'));

    final LawVersionEditResult result = await service.save(
      version('نسخه ویرایش‌شده', id: id),
      now: DateTime(2025, 5, 1, 10, 30),
    );

    expect(result.createdNewVersion, isFalse);
    expect(result.version.id, id);
    expect(result.version.updatedAt, DateTime(2025, 5, 1, 10, 30));

    final List<LawVersion> rows = await repository.lawVersions();
    expect(rows, hasLength(1));
    expect(rows.single.label, 'نسخه ویرایش‌شده');
    expect(rows.single.updatedAt, isNotNull);
  });

  test('editing a referenced version inserts a new row and keeps the old one',
      () async {
    final int id = await repository.insertLawVersion(version('نسخه قفل'));
    await saveSnapshotFor(id);
    final LawParameters edited = LawParameters.initial().copyWith(
      baseMonthlySalaryRial: 500000000,
    );

    final LawVersionEditResult result = await service.save(
      LawVersion(
        id: id,
        label: 'نسخه قفل (ویرایش)',
        effectiveFrom: DateTime(2025, 3, 21),
        parameters: edited,
        createdAt: DateTime(2025, 3, 21),
      ),
      now: DateTime(2025, 6, 1),
    );

    expect(result.createdNewVersion, isTrue);
    expect(result.version.id, isNot(id));

    final List<LawVersion> rows = await repository.lawVersions();
    expect(rows, hasLength(2));
    final LawVersion old = rows.firstWhere((LawVersion v) => v.id == id);
    expect(old.label, 'نسخه قفل');
    expect(old.parameters.baseMonthlySalaryRial,
        LawParameters.initial().baseMonthlySalaryRial);

    final LawVersion inserted =
        rows.firstWhere((LawVersion v) => v.id == result.version.id);
    expect(inserted.parameters.baseMonthlySalaryRial, 500000000);
    // The new row keeps the original effective date by default.
    expect(inserted.effectiveFrom, DateTime(2025, 3, 21));
  });
}
