import 'dart:convert';

/// A progressive tax bracket. All money values are in rial.
///
/// [upToRial] is the upper bound of the bracket (inclusive). `null` means
/// "no limit" and must be the last bracket.
class TaxBracket {
  const TaxBracket({required this.upToRial, required this.rate});

  final int? upToRial;
  final double rate;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'upToRial': upToRial,
        'rate': rate,
      };

  factory TaxBracket.fromJson(Map<String, dynamic> json) => TaxBracket(
        upToRial: (json['upToRial'] as num?)?.round(),
        rate: (json['rate'] as num?)?.toDouble() ?? 0,
      );

  TaxBracket copyWith({int? upToRial, double? rate, bool clearUpTo = false}) =>
      TaxBracket(
        upToRial: clearUpTo ? null : (upToRial ?? this.upToRial),
        rate: rate ?? this.rate,
      );

  @override
  bool operator ==(Object other) =>
      other is TaxBracket && other.upToRial == upToRial && other.rate == rate;

  @override
  int get hashCode => Object.hash(upToRial, rate);
}

/// Kind of a scalar rule parameter, used to build the rules editor.
enum ParamKind { money, percent, factor, hours, integer }

/// Describes one editable scalar parameter.
class ParamField {
  const ParamField(this.key, this.label, this.kind, {this.hint});

  final String key;
  final String label;
  final ParamKind kind;
  final String? hint;
}

/// The full set of rule parameters for one law version.
///
/// Nothing in the app calculates money from hardcoded constants. Each value
/// below is stored inside [LawVersion.parameters] and snapshotted into
/// `monthly_calcs` when a month is saved.
class LawParameters {
  const LawParameters({
    required this.baseMonthlySalaryRial,
    required this.dailyDivisor,
    required this.standardDailyHours,
    required this.overtimeMultiplier,
    required this.nightShiftExtraRate,
    required this.holidayExtraRate,
    required this.employeeInsuranceRate,
    required this.employerInsuranceRate,
    required this.insuranceCeilingRial,
    required this.taxExemptionMonthlyRial,
    required this.taxBrackets,
    required this.missionAllowancePerDayRial,
    required this.housingAllowanceRial,
    required this.foodAllowanceRial,
    required this.seniorityAnnualRate,
    required this.seniorityYears,
    required this.maxOvertimeHoursPerDay,
    required this.nightShiftStartHour,
    required this.nightShiftEndHour,
    required this.paidLeaveDaysPerYear,
    required this.deductUnpaidLeave,
    this.marriageAllowanceRial = 0,
    this.marriageAllowanceInsurable = true,
    this.marriageAllowanceTaxable = true,
    this.fixedBenefit1Name = 'حق مسکن',
    this.fixedBenefit1AmountRial = 0,
    this.fixedBenefit1Insurable = true,
    this.fixedBenefit1Taxable = true,
    this.fixedBenefit2Name = 'بن کارگری',
    this.fixedBenefit2AmountRial = 0,
    this.fixedBenefit2Insurable = false,
    this.fixedBenefit2Taxable = true,
    this.shiftWorkEnabled = false,
    this.shiftWorkMorningRate = 0,
    this.shiftWorkEveningRate = 0,
    this.shiftWorkNightRate = 0,
  });

  // --- Earnings ---
  final int baseMonthlySalaryRial;
  final int housingAllowanceRial;
  final int foodAllowanceRial;
  final double seniorityAnnualRate;
  final int seniorityYears;

  // --- Hour and overtime rules ---
  final int dailyDivisor;
  final double standardDailyHours;
  final double overtimeMultiplier;
  final double nightShiftExtraRate;
  final double holidayExtraRate;
  final double maxOvertimeHoursPerDay;
  final int nightShiftStartHour;
  final int nightShiftEndHour;

  // --- Insurance and tax ---
  final double employeeInsuranceRate;
  final double employerInsuranceRate;

  /// `0` means "no ceiling".
  final int insuranceCeilingRial;
  final int taxExemptionMonthlyRial;
  final List<TaxBracket> taxBrackets;

  // --- Mission and leave ---
  final int missionAllowancePerDayRial;
  final double paidLeaveDaysPerYear;
  final bool deductUnpaidLeave;

  // --- Marriage allowance ---

  /// Paid only when the «متأهل» setting is on. Default 0.
  final int marriageAllowanceRial;
  final bool marriageAllowanceInsurable;
  final bool marriageAllowanceTaxable;

  // --- Two fixed benefits with editable names ---

  /// Applied only when the amount is above 0 and the name is not empty.
  final String fixedBenefit1Name;
  final int fixedBenefit1AmountRial;
  final bool fixedBenefit1Insurable;
  final bool fixedBenefit1Taxable;
  final String fixedBenefit2Name;
  final int fixedBenefit2AmountRial;
  final bool fixedBenefit2Insurable;
  final bool fixedBenefit2Taxable;

  // --- Shift work (نوبتکاری) ---

  /// When false, no shift work allowance is paid and the day-sheet selector
  /// is hidden. Old snapshots default to false.
  final bool shiftWorkEnabled;

  /// Extra rate as a fraction of the hourly base wage (0.20 = 20%), the same
  /// convention as [nightShiftExtraRate]. Applied to the day's worked hours.
  final double shiftWorkMorningRate;
  final double shiftWorkEveningRate;
  final double shiftWorkNightRate;

  /// Default starting values. These are placeholders based on the Iranian
  /// labour law structure; the owner must review them in the Rules screen.
  factory LawParameters.initial() => const LawParameters(
        baseMonthlySalaryRial: 120000000, // 12,000,000 toman
        housingAllowanceRial: 9000000,
        foodAllowanceRial: 22000000,
        seniorityAnnualRate: 0,
        seniorityYears: 0,
        dailyDivisor: 30,
        standardDailyHours: 7.33,
        overtimeMultiplier: 1.4,
        nightShiftExtraRate: 0.35,
        holidayExtraRate: 0.4,
        maxOvertimeHoursPerDay: 4,
        nightShiftStartHour: 22,
        nightShiftEndHour: 6,
        employeeInsuranceRate: 0.07,
        employerInsuranceRate: 0.23,
        insuranceCeilingRial: 0,
        taxExemptionMonthlyRial: 240000000,
        taxBrackets: <TaxBracket>[
          TaxBracket(upToRial: 400000000, rate: 0.10),
          TaxBracket(upToRial: 600000000, rate: 0.15),
          TaxBracket(upToRial: 800000000, rate: 0.20),
          TaxBracket(upToRial: null, rate: 0.30),
        ],
        missionAllowancePerDayRial: 3000000,
        paidLeaveDaysPerYear: 26,
        deductUnpaidLeave: true,
      );

  static const List<ParamField> editableFields = <ParamField>[
    ParamField('baseMonthlySalaryRial', 'حقوق پایه ماهانه', ParamKind.money),
    ParamField('housingAllowanceRial', 'حق مسکن', ParamKind.money),
    ParamField('foodAllowanceRial', 'بن خواربار', ParamKind.money),
    ParamField('missionAllowancePerDayRial', 'کمک‌هزینه ماموریت (روزانه)',
        ParamKind.money),
    ParamField('dailyDivisor', 'مقسوم علیه روزانه (روز)', ParamKind.integer,
        hint: 'معمولاً ۳۰ روز'),
    ParamField('standardDailyHours', 'ساعت کاری استاندارد روزانه',
        ParamKind.hours,
        hint: 'معمولاً ۷.۳۳ ساعت'),
    ParamField('overtimeMultiplier', 'ضریب اضافه‌کاری', ParamKind.factor,
        hint: 'مثلاً ۱.۴'),
    // Legacy night shift parameters stay in the model and JSON for old
    // snapshots, but are hidden from the new rules editor.
    ParamField('holidayExtraRate', 'فوق‌العاده کار در تعطیل',
        ParamKind.percent),
    ParamField('maxOvertimeHoursPerDay', 'سقف اضافه‌کاری روزانه',
        ParamKind.hours),
    ParamField('employeeInsuranceRate', 'بیمه سهم کارگر', ParamKind.percent),
    ParamField('employerInsuranceRate', 'بیمه سهم کارفرما', ParamKind.percent),
    ParamField('insuranceCeilingRial', 'سقف حق بیمه (۰ = بدون سقف)',
        ParamKind.money),
    ParamField('taxExemptionMonthlyRial', 'معافیت مالیاتی ماهانه',
        ParamKind.money),
    ParamField('seniorityAnnualRate', 'نرخ سنوات سالانه', ParamKind.percent),
    ParamField('seniorityYears', 'سابقه (سال)', ParamKind.integer),
    ParamField('paidLeaveDaysPerYear', 'مرخصی با حقوق سالانه (روز)',
        ParamKind.integer),
  ];

  /// Reads a scalar parameter by its [ParamField.key].
  num readScalar(String key) {
    switch (key) {
      case 'baseMonthlySalaryRial':
        return baseMonthlySalaryRial;
      case 'housingAllowanceRial':
        return housingAllowanceRial;
      case 'foodAllowanceRial':
        return foodAllowanceRial;
      case 'missionAllowancePerDayRial':
        return missionAllowancePerDayRial;
      case 'dailyDivisor':
        return dailyDivisor;
      case 'standardDailyHours':
        return standardDailyHours;
      case 'overtimeMultiplier':
        return overtimeMultiplier;
      case 'nightShiftExtraRate':
        return nightShiftExtraRate;
      case 'holidayExtraRate':
        return holidayExtraRate;
      case 'maxOvertimeHoursPerDay':
        return maxOvertimeHoursPerDay;
      case 'nightShiftStartHour':
        return nightShiftStartHour;
      case 'nightShiftEndHour':
        return nightShiftEndHour;
      case 'employeeInsuranceRate':
        return employeeInsuranceRate;
      case 'employerInsuranceRate':
        return employerInsuranceRate;
      case 'insuranceCeilingRial':
        return insuranceCeilingRial;
      case 'taxExemptionMonthlyRial':
        return taxExemptionMonthlyRial;
      case 'seniorityAnnualRate':
        return seniorityAnnualRate;
      case 'seniorityYears':
        return seniorityYears;
      case 'paidLeaveDaysPerYear':
        return paidLeaveDaysPerYear;
      case 'shiftWorkMorningRate':
        return shiftWorkMorningRate;
      case 'shiftWorkEveningRate':
        return shiftWorkEveningRate;
      case 'shiftWorkNightRate':
        return shiftWorkNightRate;
      default:
        return 0;
    }
  }

  /// Returns a copy with the scalar [key] replaced.
  LawParameters withScalar(String key, num value) {
    switch (key) {
      case 'baseMonthlySalaryRial':
        return copyWith(baseMonthlySalaryRial: value.round());
      case 'housingAllowanceRial':
        return copyWith(housingAllowanceRial: value.round());
      case 'foodAllowanceRial':
        return copyWith(foodAllowanceRial: value.round());
      case 'missionAllowancePerDayRial':
        return copyWith(missionAllowancePerDayRial: value.round());
      case 'dailyDivisor':
        return copyWith(dailyDivisor: value.round());
      case 'standardDailyHours':
        return copyWith(standardDailyHours: value.toDouble());
      case 'overtimeMultiplier':
        return copyWith(overtimeMultiplier: value.toDouble());
      case 'nightShiftExtraRate':
        return copyWith(nightShiftExtraRate: value.toDouble());
      case 'holidayExtraRate':
        return copyWith(holidayExtraRate: value.toDouble());
      case 'maxOvertimeHoursPerDay':
        return copyWith(maxOvertimeHoursPerDay: value.toDouble());
      case 'nightShiftStartHour':
        return copyWith(nightShiftStartHour: value.round());
      case 'nightShiftEndHour':
        return copyWith(nightShiftEndHour: value.round());
      case 'employeeInsuranceRate':
        return copyWith(employeeInsuranceRate: value.toDouble());
      case 'employerInsuranceRate':
        return copyWith(employerInsuranceRate: value.toDouble());
      case 'insuranceCeilingRial':
        return copyWith(insuranceCeilingRial: value.round());
      case 'taxExemptionMonthlyRial':
        return copyWith(taxExemptionMonthlyRial: value.round());
      case 'seniorityAnnualRate':
        return copyWith(seniorityAnnualRate: value.toDouble());
      case 'seniorityYears':
        return copyWith(seniorityYears: value.round());
      case 'paidLeaveDaysPerYear':
        return copyWith(paidLeaveDaysPerYear: value.toDouble());
      case 'shiftWorkMorningRate':
        return copyWith(shiftWorkMorningRate: value.toDouble());
      case 'shiftWorkEveningRate':
        return copyWith(shiftWorkEveningRate: value.toDouble());
      case 'shiftWorkNightRate':
        return copyWith(shiftWorkNightRate: value.toDouble());
      default:
        return this;
    }
  }

  LawParameters copyWith({
    int? baseMonthlySalaryRial,
    int? housingAllowanceRial,
    int? foodAllowanceRial,
    double? seniorityAnnualRate,
    int? seniorityYears,
    int? dailyDivisor,
    double? standardDailyHours,
    double? overtimeMultiplier,
    double? nightShiftExtraRate,
    double? holidayExtraRate,
    double? maxOvertimeHoursPerDay,
    int? nightShiftStartHour,
    int? nightShiftEndHour,
    double? employeeInsuranceRate,
    double? employerInsuranceRate,
    int? insuranceCeilingRial,
    int? taxExemptionMonthlyRial,
    List<TaxBracket>? taxBrackets,
    int? missionAllowancePerDayRial,
    double? paidLeaveDaysPerYear,
    bool? deductUnpaidLeave,
    int? marriageAllowanceRial,
    bool? marriageAllowanceInsurable,
    bool? marriageAllowanceTaxable,
    String? fixedBenefit1Name,
    int? fixedBenefit1AmountRial,
    bool? fixedBenefit1Insurable,
    bool? fixedBenefit1Taxable,
    String? fixedBenefit2Name,
    int? fixedBenefit2AmountRial,
    bool? fixedBenefit2Insurable,
    bool? fixedBenefit2Taxable,
    bool? shiftWorkEnabled,
    double? shiftWorkMorningRate,
    double? shiftWorkEveningRate,
    double? shiftWorkNightRate,
  }) =>
      LawParameters(
        baseMonthlySalaryRial:
            baseMonthlySalaryRial ?? this.baseMonthlySalaryRial,
        housingAllowanceRial: housingAllowanceRial ?? this.housingAllowanceRial,
        foodAllowanceRial: foodAllowanceRial ?? this.foodAllowanceRial,
        seniorityAnnualRate: seniorityAnnualRate ?? this.seniorityAnnualRate,
        seniorityYears: seniorityYears ?? this.seniorityYears,
        dailyDivisor: dailyDivisor ?? this.dailyDivisor,
        standardDailyHours: standardDailyHours ?? this.standardDailyHours,
        overtimeMultiplier: overtimeMultiplier ?? this.overtimeMultiplier,
        nightShiftExtraRate: nightShiftExtraRate ?? this.nightShiftExtraRate,
        holidayExtraRate: holidayExtraRate ?? this.holidayExtraRate,
        maxOvertimeHoursPerDay:
            maxOvertimeHoursPerDay ?? this.maxOvertimeHoursPerDay,
        nightShiftStartHour: nightShiftStartHour ?? this.nightShiftStartHour,
        nightShiftEndHour: nightShiftEndHour ?? this.nightShiftEndHour,
        employeeInsuranceRate:
            employeeInsuranceRate ?? this.employeeInsuranceRate,
        employerInsuranceRate:
            employerInsuranceRate ?? this.employerInsuranceRate,
        insuranceCeilingRial: insuranceCeilingRial ?? this.insuranceCeilingRial,
        taxExemptionMonthlyRial:
            taxExemptionMonthlyRial ?? this.taxExemptionMonthlyRial,
        taxBrackets: taxBrackets ?? this.taxBrackets,
        missionAllowancePerDayRial:
            missionAllowancePerDayRial ?? this.missionAllowancePerDayRial,
        paidLeaveDaysPerYear:
            paidLeaveDaysPerYear ?? this.paidLeaveDaysPerYear,
        deductUnpaidLeave: deductUnpaidLeave ?? this.deductUnpaidLeave,
        marriageAllowanceRial:
            marriageAllowanceRial ?? this.marriageAllowanceRial,
        marriageAllowanceInsurable:
            marriageAllowanceInsurable ?? this.marriageAllowanceInsurable,
        marriageAllowanceTaxable:
            marriageAllowanceTaxable ?? this.marriageAllowanceTaxable,
        fixedBenefit1Name: fixedBenefit1Name ?? this.fixedBenefit1Name,
        fixedBenefit1AmountRial:
            fixedBenefit1AmountRial ?? this.fixedBenefit1AmountRial,
        fixedBenefit1Insurable:
            fixedBenefit1Insurable ?? this.fixedBenefit1Insurable,
        fixedBenefit1Taxable:
            fixedBenefit1Taxable ?? this.fixedBenefit1Taxable,
        fixedBenefit2Name: fixedBenefit2Name ?? this.fixedBenefit2Name,
        fixedBenefit2AmountRial:
            fixedBenefit2AmountRial ?? this.fixedBenefit2AmountRial,
        fixedBenefit2Insurable:
            fixedBenefit2Insurable ?? this.fixedBenefit2Insurable,
        fixedBenefit2Taxable:
            fixedBenefit2Taxable ?? this.fixedBenefit2Taxable,
        shiftWorkEnabled: shiftWorkEnabled ?? this.shiftWorkEnabled,
        shiftWorkMorningRate:
            shiftWorkMorningRate ?? this.shiftWorkMorningRate,
        shiftWorkEveningRate:
            shiftWorkEveningRate ?? this.shiftWorkEveningRate,
        shiftWorkNightRate: shiftWorkNightRate ?? this.shiftWorkNightRate,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'baseMonthlySalaryRial': baseMonthlySalaryRial,
        'housingAllowanceRial': housingAllowanceRial,
        'foodAllowanceRial': foodAllowanceRial,
        'seniorityAnnualRate': seniorityAnnualRate,
        'seniorityYears': seniorityYears,
        'dailyDivisor': dailyDivisor,
        'standardDailyHours': standardDailyHours,
        'overtimeMultiplier': overtimeMultiplier,
        'nightShiftExtraRate': nightShiftExtraRate,
        'holidayExtraRate': holidayExtraRate,
        'maxOvertimeHoursPerDay': maxOvertimeHoursPerDay,
        'nightShiftStartHour': nightShiftStartHour,
        'nightShiftEndHour': nightShiftEndHour,
        'employeeInsuranceRate': employeeInsuranceRate,
        'employerInsuranceRate': employerInsuranceRate,
        'insuranceCeilingRial': insuranceCeilingRial,
        'taxExemptionMonthlyRial': taxExemptionMonthlyRial,
        'taxBrackets':
            taxBrackets.map((TaxBracket b) => b.toJson()).toList(),
        'missionAllowancePerDayRial': missionAllowancePerDayRial,
        'paidLeaveDaysPerYear': paidLeaveDaysPerYear,
        'deductUnpaidLeave': deductUnpaidLeave,
        'marriage_allowance': marriageAllowanceRial,
        'marriage_allowance_insurable': marriageAllowanceInsurable,
        'marriage_allowance_taxable': marriageAllowanceTaxable,
        'fixed_benefit_1_name': fixedBenefit1Name,
        'fixed_benefit_1_amount': fixedBenefit1AmountRial,
        'fixed_benefit_1_insurable': fixedBenefit1Insurable,
        'fixed_benefit_1_taxable': fixedBenefit1Taxable,
        'fixed_benefit_2_name': fixedBenefit2Name,
        'fixed_benefit_2_amount': fixedBenefit2AmountRial,
        'fixed_benefit_2_insurable': fixedBenefit2Insurable,
        'fixed_benefit_2_taxable': fixedBenefit2Taxable,
        'shift_work_enabled': shiftWorkEnabled,
        'shift_work_morning_rate': shiftWorkMorningRate,
        'shift_work_evening_rate': shiftWorkEveningRate,
        'shift_work_night_rate': shiftWorkNightRate,
      };

  factory LawParameters.fromJson(Map<String, dynamic> json) {
    final LawParameters fallback = LawParameters.initial();
    final List<dynamic> rawBrackets =
        (json['taxBrackets'] as List<dynamic>?) ?? const <dynamic>[];
    final List<TaxBracket> brackets = rawBrackets
        .whereType<Map<dynamic, dynamic>>()
        .map((Map<dynamic, dynamic> e) =>
            TaxBracket.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return LawParameters(
      baseMonthlySalaryRial: (json['baseMonthlySalaryRial'] as num?)?.round() ??
          fallback.baseMonthlySalaryRial,
      housingAllowanceRial: (json['housingAllowanceRial'] as num?)?.round() ??
          fallback.housingAllowanceRial,
      foodAllowanceRial: (json['foodAllowanceRial'] as num?)?.round() ??
          fallback.foodAllowanceRial,
      seniorityAnnualRate: (json['seniorityAnnualRate'] as num?)?.toDouble() ??
          fallback.seniorityAnnualRate,
      seniorityYears:
          (json['seniorityYears'] as num?)?.round() ?? fallback.seniorityYears,
      dailyDivisor:
          (json['dailyDivisor'] as num?)?.round() ?? fallback.dailyDivisor,
      standardDailyHours: (json['standardDailyHours'] as num?)?.toDouble() ??
          fallback.standardDailyHours,
      overtimeMultiplier: (json['overtimeMultiplier'] as num?)?.toDouble() ??
          fallback.overtimeMultiplier,
      nightShiftExtraRate: (json['nightShiftExtraRate'] as num?)?.toDouble() ??
          fallback.nightShiftExtraRate,
      holidayExtraRate: (json['holidayExtraRate'] as num?)?.toDouble() ??
          fallback.holidayExtraRate,
      maxOvertimeHoursPerDay:
          (json['maxOvertimeHoursPerDay'] as num?)?.toDouble() ??
              fallback.maxOvertimeHoursPerDay,
      nightShiftStartHour: (json['nightShiftStartHour'] as num?)?.round() ??
          fallback.nightShiftStartHour,
      nightShiftEndHour: (json['nightShiftEndHour'] as num?)?.round() ??
          fallback.nightShiftEndHour,
      employeeInsuranceRate:
          (json['employeeInsuranceRate'] as num?)?.toDouble() ??
              fallback.employeeInsuranceRate,
      employerInsuranceRate:
          (json['employerInsuranceRate'] as num?)?.toDouble() ??
              fallback.employerInsuranceRate,
      insuranceCeilingRial: (json['insuranceCeilingRial'] as num?)?.round() ??
          fallback.insuranceCeilingRial,
      taxExemptionMonthlyRial:
          (json['taxExemptionMonthlyRial'] as num?)?.round() ??
              fallback.taxExemptionMonthlyRial,
      taxBrackets: brackets.isEmpty ? fallback.taxBrackets : brackets,
      missionAllowancePerDayRial:
          (json['missionAllowancePerDayRial'] as num?)?.round() ??
              fallback.missionAllowancePerDayRial,
      paidLeaveDaysPerYear: (json['paidLeaveDaysPerYear'] as num?)?.toDouble() ??
          fallback.paidLeaveDaysPerYear,
      deductUnpaidLeave:
          json['deductUnpaidLeave'] as bool? ?? fallback.deductUnpaidLeave,
      // New fields default to 0 / true, so an old snapshot adds no allowance.
      marriageAllowanceRial:
          (json['marriage_allowance'] as num?)?.round() ?? 0,
      marriageAllowanceInsurable:
          json['marriage_allowance_insurable'] as bool? ?? true,
      marriageAllowanceTaxable:
          json['marriage_allowance_taxable'] as bool? ?? true,
      // Old snapshots have no fixed benefits: names keep their defaults and
      // the amounts are 0, so nothing is added.
      fixedBenefit1Name:
          json['fixed_benefit_1_name'] as String? ?? 'حق مسکن',
      fixedBenefit1AmountRial:
          (json['fixed_benefit_1_amount'] as num?)?.round() ?? 0,
      fixedBenefit1Insurable:
          json['fixed_benefit_1_insurable'] as bool? ?? true,
      fixedBenefit1Taxable:
          json['fixed_benefit_1_taxable'] as bool? ?? true,
      fixedBenefit2Name:
          json['fixed_benefit_2_name'] as String? ?? 'بن کارگری',
      fixedBenefit2AmountRial:
          (json['fixed_benefit_2_amount'] as num?)?.round() ?? 0,
      fixedBenefit2Insurable:
          json['fixed_benefit_2_insurable'] as bool? ?? false,
      fixedBenefit2Taxable:
          json['fixed_benefit_2_taxable'] as bool? ?? true,
      // Old snapshots have no shift work: disabled and zero rates.
      shiftWorkEnabled: json['shift_work_enabled'] as bool? ?? false,
      shiftWorkMorningRate:
          (json['shift_work_morning_rate'] as num?)?.toDouble() ?? 0,
      shiftWorkEveningRate:
          (json['shift_work_evening_rate'] as num?)?.toDouble() ?? 0,
      shiftWorkNightRate:
          (json['shift_work_night_rate'] as num?)?.toDouble() ?? 0,
    );
  }

  String encode() => jsonEncode(toJson());

  factory LawParameters.decode(String source) =>
      LawParameters.fromJson(jsonDecode(source) as Map<String, dynamic>);

  /// Sanity check used by the rules screen.
  List<String> validate() {
    final List<String> errors = <String>[];
    if (baseMonthlySalaryRial <= 0) errors.add('حقوق پایه باید بزرگ‌تر از صفر باشد.');
    if (dailyDivisor <= 0) errors.add('مقسوم علیه روزانه باید بزرگ‌تر از صفر باشد.');
    if (standardDailyHours <= 0) {
      errors.add('ساعت کاری استاندارد باید بزرگ‌تر از صفر باشد.');
    }
    if (overtimeMultiplier < 0) errors.add('ضریب اضافه‌کاری منفی است.');
    if (shiftWorkMorningRate < 0 ||
        shiftWorkEveningRate < 0 ||
        shiftWorkNightRate < 0) {
      errors.add('نرخ نوبت‌کاری نباید منفی باشد.');
    }
    if (employeeInsuranceRate < 0 || employeeInsuranceRate > 1) {
      errors.add('نرخ بیمه کارگر باید بین ۰ و ۱۰۰ درصد باشد.');
    }
    if (taxBrackets.isEmpty) errors.add('حداقل یک پله مالیاتی لازم است.');
    return errors;
  }
}
