# Time Personeli — کارکرد و حقوق

Single-user, **fully offline** work-hours and payroll app for Windows, Android and iOS.
Flutter + SQLite (one local file). Persian RTL UI, Jalali calendar, Vazirmatn font.
Phase 1 (MVP): work log, missions, monthly payroll, Excel export, PDF print, backup/restore.
PDF output has two reports: گزارش کارکرد (attendance, no money) and فیش حقوقی (payslip).
Both use the calculation engine and saved results.

---

## Releases

| Tag | Date | Scope |
| --- | --- | --- |
| `v1.0.0` | 2026-12-15 | Phase 1 (MVP): work log, missions, monthly payroll with rule versions and snapshots, monthly benefits/deductions, Excel export, two PDF reports (گزارش کارکرد and فیش حقوقی), backup/restore, light/dark themes, Windows and Android builds, and opt-in Android release signing in CI. |

Release tags are annotated and sit on the merge commit of the release in `main`.
See section 28 for the release checklist.

---

## 1. Requirements

| Tool | Version |
| --- | --- |
| Flutter | **3.35 or newer** (stable). CI uses 3.50.3 / Dart 3.14.3 |
| Dart | 3.9 or newer (comes with Flutter) |
| Windows build | Visual Studio 2022 with "Desktop development with C++" |
| Android build | Android SDK + JDK 17 |
| iOS build | macOS with Xcode 15 or newer |

No backend, account, API key or network permission is needed at runtime.
The icon and splash generators (`flutter_launcher_icons`, `flutter_native_splash`) are
dev dependencies and need the Flutter SDK.

---

## 2. Naming

| Item | Value |
| --- | --- |
| Display name (Android label, Windows window title) | **حقوق چی** |
| Dart package / Flutter project name | `time_personeli` (unchanged) |
| Android application id | `com.example.time_personeli` (unchanged) |
| Windows binary | `time_personeli.exe` (unchanged) |

Only the user-visible label changed. The package name, the project name and the
application id stay the same, so the database file, the backup folder and existing
installs keep working.

The `android/` and `windows/` runner folders are generated, not committed. Since the label
lives inside those generated files, `tool/apply_display_name.py` sets it after
generation:

```bash
python tool/apply_display_name.py android   # AndroidManifest.xml android:label
python tool/apply_display_name.py windows   # windows/runner/main.cpp window title
```

The Windows title is written as a `\u` escaped wide string literal, so the compiler gets
the Persian text whatever the source encoding is. Run the script again after every fresh
`flutter create`. `flutter run` then shows «حقوق چی» in the title bar / home screen.

---

## 3. Icon and splash

* Source image: **`assets/icon/app_icon.png`** (square PNG). It is the only icon source.
* Background colour: `#1F5F5B`, the app brand colour (`AppColors.seed`).
* Android: launcher icon for all mipmap densities, adaptive icon (foreground = the source
  image, background = the brand colour), plus a native splash with the icon centred on the
  brand colour (Android 12+ splash included).
* Windows: `windows/runner/resources/app_icon.ico` (256 px). The Flutter default icon is
  replaced in both platforms.

Configuration lives at the bottom of `pubspec.yaml` (`flutter_launcher_icons:` and
`flutter_native_splash:`). The generated files sit inside the runner folders, so they are
generated again after `flutter create`:

```bash
flutter create --platforms=windows,android --project-name time_personeli .
dart run flutter_launcher_icons          # Android + Windows icon
dart run flutter_native_splash:create    # Android splash
```

CI runs exactly these commands after generating the runners (see section 12), so every
APK and Windows build carries the new icon. Nothing generated is committed.

> Note on the splash package: `flutter_native_splash` 2.4.4 pins its own Android module to
> `compileSdkVersion 31`, while the app compiles against 36, so Gradle's AAR metadata check
> fails. CI runs `python3 tool/patch_plugin_compile_sdk.py 36` on the pub-cache copy before
> the build. The repository is not changed. Locally, run the same command after
> `flutter pub get` if the Android build reports `:flutter_native_splash is currently
> compiled against android-31`.

---

## 4. Theming (light and dark)

* Every colour lives in **`lib/ui/theme.dart`**, in the `AppPalette` theme extension. It has
  one constant set for light and one for dark. Widgets read a role through
  `context.palette` — for example `context.palette.surface`, `context.palette.textMuted`,
  `context.palette.holidayBg` — and never a raw `Color(0x...)` or `Colors.grey`.
* `buildAppTheme(Brightness)` builds both themes from `ColorScheme.fromSeed` with Material 3
  on, so shapes, radius and typography match in both modes.
* Setting: **system / light / dark**, stored in the `settings` table under the key
  `theme_mode`. The choice is applied at once, without pressing save, from
  «تنظیمات → ظاهر برنامه».
* `settingsProvider` (Riverpod) holds the value; `TimePersoneliApp` maps it to
  `MaterialApp.themeMode`. `ThemeMode.system` follows the device.
* Dark values are checked for contrast on the work-log calendar (worked and holiday cells
  have their own background and border colours), the day entry sheet, tables, the payroll
  cards, the banners and the «قوانین» warning banner (`noticeBg` / `noticeText`).
* **PDF output stays light**: the templates use fixed black text on white paper. The app
  theme never changes a PDF.

---

## 5. First setup (platform folders)

The repository contains the Dart code, assets and configuration. The platform runner
folders (`windows/`, `android/`, `ios/`) are generated by Flutter, so they are created
once on your machine:

```bash
git clone https://github.com/mohoyek/Time_personeli.git
cd Time_personeli
git checkout feat/mvp-phase1

# 1) generate the platform runners next to the existing lib/ folder
flutter create --platforms=windows,android,ios --project-name time_personeli .

# 2) review what the generator touched (it must not change lib/ or pubspec.yaml)
git status
git diff

# 3) dependencies
flutter pub get

# 4) display name, icon and splash inside the generated folders
python tool/apply_display_name.py android
python tool/apply_display_name.py windows
dart run flutter_launcher_icons
dart run flutter_native_splash:create
```

> `flutter create` only fills in missing platform files. If it rewrites anything under
> `lib/`, discard that change (`git checkout -- lib/`).

Optional checks on your machine:

```bash
flutter analyze
flutter test
```

---

## 6. Build and run

### Windows

```bash
flutter run -d windows
flutter build windows --release
# output: build/windows/x64/runner/Release/
```

Printing uses the Windows print dialog (`printing` plugin). PDF and Excel are also
written to the temp folder so you can attach them manually.

> The CI artifact **`windows-release`** is this `Release/` folder. Run
> `time_personeli.exe` from the root of the extracted `windows-release` folder;
> keep the other files and folders next to it.

> SQLite note: `sqflite_common_ffi` 2.4+ (Dart 3.12+) bundles SQLite. If pub
> resolves 2.3.x on an older Flutter, a **release** build needs `sqlite3.dll`
> next to the `.exe`. Debug builds work without it.

### Android

```bash
flutter build apk --release
flutter build appbundle --release
# output: build/app/outputs/flutter-apk/app-release.apk
```

> **Android release signing in CI is opt-in via repository secrets.** Without the
> secrets, CI builds a debug-signed release APK as before. With all four secrets set,
> CI signs the release APK with your upload keystore. See section 15 for the local
> keystore guide and section 12 for the CI steps. Never commit a keystore or
> `android/key.properties`.

### iOS (macOS only)

```bash
flutter build ios --release --no-codesign
# for a device build, open ios/Runner.xcworkspace and set your signing team
```

The app needs no extra permissions. It does not use the internet, camera or location.

---

## 7. Project layout

```
lib/
  main.dart                 app start: first frame + async splash, then DB open/seed/backup
  app.dart                  MaterialApp: fa_IR locale, RTL, Vazirmatn, light + dark theme
  core/                     format helpers (Persian digits, rial, Jalali dates), labels
  models/                   JalaliMonth, LawParameters, LawVersion, WorkDay, WorkInterval,
                            Mission, PayrollResult, MonthlyCalc, AppSettings (+ AppThemeMode)
  data/                     AppDatabase (schema/migrations), Repository (all SQL)
  services/
    payroll_service.dart        pure calculation engine (no DB, no Flutter)
    month_payroll_service.dart  loads rules + days + missions, saves snapshots
    backup_service.dart         zip backup, restore, safety backup, prune, undo
    excel_export_service.dart   two RTL sheets with real numbers
    pdf_templates.dart          swappable PDF template interface + attendance report + payslip
    pdf_text_shaper.dart        Persian shaping with ZWNJ handling for PDF text
    pdf_report_service.dart     embedded Vazirmatn, template registry
    printing_service.dart       print / share
    file_share_service.dart     temp file + system share sheet
  providers/                Riverpod providers (DB, month, settings, month data)
  ui/
    home_shell.dart         NavigationBar (phone) / NavigationRail (desktop)
    theme.dart              AppPalette (light + dark), AppColors.seed, buildAppTheme
    widgets/                month selector, stat card, fast day entry sheet, page body
    screens/                dashboard, work log, missions, rules, payroll, reports,
                            backup, settings, PDF preview, "more"
test/
  payroll_service_test.dart formulas, mission/leave rules, snapshot immutability
  month_payroll_service_test.dart month snapshot and adjustments flow
  annual_leave_setting_test.dart annual leave setting, validation and settings screen
  leave_balance_test.dart   entitled/sick/unpaid balance mapping
  monthly_required_test.dart per-month required hours, working days, overtime bases
  work_intervals_test.dart  floating intervals, validation and totals
  unpaid_leave_test.dart    unpaid leave deduction and base reduction
  leave_report_test.dart    yearly leave report filtering and balance
  migration_v7_test.dart    schema 7 interval migration, old snapshots, idempotency
  migration_v8_test.dart    schema 8 shift_type migration, old snapshots, idempotency
  backup_location_test.dart Android backup folder selection, probe and fallback
  day_entry_sheet_test.dart floating/manual row visibility and shift selector
  shift_work_test.dart      shift work parameters, payroll, snapshot, PDF/Excel
  export_adjustments_test.dart PDF/Excel intervals and unpaid leave line
  pdf_report_test.dart      PDF report content and generation tests
  pdf_text_shaper_test.dart ZWNJ and Persian shaping tests
  jalali_date_test.dart     Jalali date boundary formatting tests
tool/
  apply_display_name.py    sets the Persian label/title after `flutter create`
  configure_android_signing.py  enables opt-in release signing in generated Gradle
  patch_plugin_compile_sdk.py  raises a plugin's Android compileSdk in CI
assets/fonts/               Vazirmatn Regular + Bold (OFL licence included)
assets/icon/app_icon.png    single launcher icon / splash source
.github/workflows/flutter.yml  CI: pub get, analyze, test
.github/workflows/build.yml    CI: Windows + Android builds
```

Only **Vazirmatn Regular and Bold** are embedded; no other weight is listed in
`pubspec.yaml`.

---

## 8. Data model (single SQLite file)

`time_personeli.db` lives in the platform database folder
(`getDatabasesPath()`; on Windows under `%APPDATA%`).

| Table | Purpose |
| --- | --- |
| `law_versions` | one row per rule version: `label`, `effective_from`, full `parameters` JSON (including marriage allowance and fixed benefits), `note`, `created_at` |
| `work_days` | one row per day: `regular_hours`, `overtime_minutes`, `night_hours`, `clock_in_minutes`, `clock_out_minutes`, `break_minutes`, `shift_type` (`null`/`none`, `morning`, `evening`, `night`), `is_holiday`, `leave_type`, `mission_id`, `note` (the old clock columns stay in the table for old data; new floating rows use `work_intervals`) |
| `work_intervals` | floating-mode intervals per day: `work_date` (same date key as `work_days`), `start_minutes`, `end_minutes`, `break` is still the day-level `work_days.break_minutes`, `created_at`; index `idx_work_intervals_date` |
| `missions` | `start_date`, `end_date`, `days`, `destination`, `allowance_per_day_rial`, `note` |
| `monthly_calcs` | one row per Jalali month: rule version id + label, **full parameter snapshot**, computed result JSON (including benefit and adjustment snapshot), `computed_at` |
| `monthly_adjustments` | per-month custom benefits/deductions: `year_month`, `kind` (`benefit` / `deduction`), `name`, `amount`, `is_insurable`, `is_taxable`, `note`, `created_at` |
| `settings` | key/value: name, job title, workplace, personnel code, insurance number, backup folder, auto-backup flag, last auto-backup date, safety/undo paths, print note, copies, **theme mode**, **work entry mode, annual leave days, per-month required minutes (`monthly_required_minutes_<YYYY-MM>`), default break, overtime basis, overtime mode, fixed overtime hourly rate, married flag**. Old `daily_required_minutes` / `monthly_required_minutes` keys stay in existing databases unused and are not deleted |

See sections 16–26 for work entry modes, units, the overtime basis and modes, rule versions,
marriage allowance, fixed benefits, monthly adjustments, labels and migration notes.

### Schema migrations

`AppInfo.schemaVersion` is now **8**. Version 1 is the MVP baseline; the full history is in
section 20.

* **Version 2** adds the appearance setting. `settings` is a key/value table, so no column
  is added: `AppDatabase._migrate` inserts `theme_mode = system` once
  (`ConflictAlgorithm.ignore`). Existing users therefore start on «سیستم» (follow the
  device) and keep their data; a user who already picked a theme keeps that value.
  `AppSettings` also falls back to `system` when the key is missing, so an old backup
  restores without an error.
* **Version 7** adds the `work_intervals` table and index, copies every old `work_days`
  row that has both `clock_in_minutes` and `clock_out_minutes` into one interval when no
  interval exists yet (`NOT EXISTS` guard), and inserts `annual_leave_days = 26` once with
  `ConflictAlgorithm.ignore`. Running the migration again creates no duplicates and never
  touches `monthly_calcs`. Old snapshots keep their original numbers.
* **Version 8** adds the nullable `work_days.shift_type` column. The step checks the
  column first (`_columnExists`), so it is safe to run twice. Old rows keep `NULL` (no
  shift work), and `monthly_calcs` is never touched.

**Rule immutability.** Editing rules always inserts a new `law_versions` row. A saved
`monthly_calcs` row keeps its own copy of the parameters and result. Therefore reprinting
an old month returns exactly the original numbers, even after the rules change.

Which rule version is used? The newest version whose `effective_from` is on or before the
**last day of the month**. A rule added on the 15th therefore applies to that month; a month
that was already saved keeps its snapshot.

---

## 9. Calculation rules (all values come from the rule snapshot)

Money is stored in **rial** (`int`), hours are `double`.

```
dailyRate  = baseMonthlySalary / dailyDivisor              (default 30)
hourlyRate = dailyRate / standardDailyHours                (default 7.33)

overtimePay       = overtimeHours * hourlyRate * overtimeMultiplier        (mode law, default 1.4)
                    overtimeHours * fixed_overtime_hourly_rate              (mode fixed_hourly)
nightShiftPay     = nightHours    * hourlyRate * nightShiftExtraRate      (legacy, default 35%)
shiftWorkPay      = workedHours   * hourlyRate * shiftWork*Rate          (fraction; 0.20 = 20%)
holidayPay        = holidayRegularHours * hourlyRate * holidayExtraRate   (default 40%)
seniorityPay      = baseMonthlySalary * seniorityAnnualRate * seniorityYears
missionPay        = missionDays * (mission.allowancePerDay ?? missionAllowancePerDayRial)
marriagePay       = marriageAllowance if is_married and amount > 0 else 0

monthBenefits     = marriagePay + applied fixed benefits + custom benefits
gross             = base + seniority + housing + food + overtime
                    + night + shiftWork + holiday + mission + monthBenefits
grossAfterUnpaid  = gross - unpaidLeaveDeduction
insuranceBase     = max(0, sum of insurable parts of grossAfterUnpaid
                    (mission is never insurable; each benefit follows its own
                    insurable flag)), capped by insuranceCeilingRial (0 = no cap)
insuranceEmployee = insuranceBase * employeeInsuranceRate    (default 7%)
insuranceEmployer = insuranceBase * employerInsuranceRate    (default 23%)
taxableParts      = grossAfterUnpaid - non-taxable benefits
                    (each benefit follows its own taxable flag)
taxableIncome     = max(0, taxableParts - insuranceEmployee - taxExemptionMonthlyRial)
tax               = progressive brackets on taxableIncome
netPay            = gross - (insuranceEmployee + tax + unpaidLeaveDeduction + custom deductions)
```

Custom deductions are taken from net pay only: they are not in the insurance or tax base.
All existing rule parameter values are unchanged.

**Shift work (نوبت‌کاری)** is enabled per rule version with `shift_work_enabled` and three
rates (`shift_work_morning_rate`, `shift_work_evening_rate`, `shift_work_night_rate`),
stored as fractions like the legacy night-shift rate. For a day with a shift type, base
hours are the manual regular hours, or the interval sum minus break for a floating day.
Shift work pay enters gross and the insurance/tax base the same way as the legacy night
shift allowance. The legacy `night_hours` / `nightShiftExtraRate` formula stays readable
and unchanged for old data and old snapshots.

**Mission days** come from the `missions` table, clipped to the selected month. A day also
counts as a mission day when its `work_day.mission_id` is set but the mission record is gone.
Mission allowance is **not** insurance-bearing by default.

**Leave + mission on the same day**: mission wins. The day is paid as a mission day and the
leave does not add a paid-leave day or a deduction. The UI shows a hint for this case.

**Unpaid leave** deducts one daily wage per unpaid day when `deductUnpaidLeave` is true:
`unpaidLeaveDeduction = dailyRate × unpaidDays`, where **daily wage source = the rule's
monthly base salary divided by its daily divisor** (`baseMonthlySalaryRial / dailyDivisor`,
default 30; there is no separate daily base parameter in `LawParameters`). The unpaid amount
is not earned: the same amount is removed from the gross used for the insurance and tax
bases before insurance/tax are computed, with both bases clamped at >= 0. The payslip shows
one deduction line «کسور مرخصی بدون حقوق (X روز)»; displayed earning rows sum to gross,
displayed deduction rows sum to total deductions and `net = gross − deductions`. Paid leave
and sick leave do not change the monthly base salary. Old snapshots keep their stored
numbers; this applies only when a month is calculated or recalculated.

**Holiday work** pays the extra percentage only (`holidayExtraRate`), because the monthly
base salary already covers the day.

### Default parameter values

The first run creates one rule version (`قانون کار 1404`) with placeholder values:
base salary 120,000,000 rial, housing 9,000,000 rial, food 22,000,000 rial,
mission 3,000,000 rial/day, insurance 7%/23%, tax exemption 240,000,000 rial/month,
overtime ×1.4, night +35%, holiday +40%, tax brackets 10/15/20/30%.
**Review every number in «قوانین» and save a new version for your real law year.**
The app never hardcodes a formula constant outside these parameters.

---

## 10. Backup and restore

* **Manual backup**: one zip file with `database.db` + `manifest.json`
  (creation time, app version, schema version, record counts).
* **Automatic daily backup**: once per day on start, to the chosen folder
  (default: `Documents/TimePersoneliBackups`). The newest **10** auto backups are kept.
* **Restore**: pick a zip, read its manifest, and confirm. A **safety backup** is written
  first; the database is closed, replaced and reopened.
* **Version check**: a backup with a newer schema version shows a warning and needs an
  explicit confirmation.
* **Undo last restore**: restores the safety backup taken right before the last restore.

The backup contains no credentials or secrets. The SQLite file itself is never committed
(see `.gitignore`).

---

## 11. Excel and PDF output

### Excel (`excel` package)

* Sheet 1 «کارکرد روزانه»: Jalali date, weekday, entry/exit, regular/overtime/night hours,
  holiday, leave, mission, note, compact intervals `بازه‌ها` (for example «۰۸:۰۰-۱۲:۰۰، ۱۳:۰۰-۱۷:۰۰»)
  and numeric `جمع کارکرد (دقیقه)` (interval sum minus the day-level break for floating rows), plus a totals row.
* Sheet 2 «خلاصه ماه»: settings header, all earnings and deductions (including marriage, fixed benefits and custom entries when present), overtime mode label, net pay. When there is unpaid leave, the unpaid deduction row is shown with its days count («کسور مرخصی بدون حقوق (X روز)»). Numeric value cells are right-aligned.
* Sheet 3 `Adjustments`: only when the month has custom adjustments. Columns: kind, name, amount (numeric), insurable, taxable, note.
* Both sheets are RTL (`sheet.isRTL = true`).
* Hours and amounts are written as `DoubleCellValue` / `IntCellValue`, so Excel treats them
  as numbers and `SUM` works. Jalali dates are text on purpose.

### PDF (`pdf` + `printing`)

Two separate PDF report types are selectable in «گزارش‌ها». Both use A4, RTL and the
embedded **Vazirmatn** font (Regular + Bold from `assets/fonts/`); no fallback font is used.
The page is always white with black text, in light and dark mode alike.

* **گزارش کارکرد (attendance report)** — header with person name, job title, company,
  month and Jalali generation date; summary strip (work days, regular hours, overtime,
  night shift, mission days); daily table (date, weekday, regular hours, overtime,   night shift, holiday flag, leave type, mission destination/note, compact intervals
  `بازه‌ها` and `جمع کارکرد`); hour/day totals line with `جمع کارکرد` from interval sum minus
  break (manual rows use regular hours + overtime minutes).
  It contains **no monetary amounts anywhere** (no salary, benefits, deductions or net pay).
* **فیش حقوقی (payslip)** — same header with the title «فیش حقوقی»; the same work
  summary strip plus the overtime mode label; the «حقوق و مزایا» table lists all earning
  lines (base salary, seniority, housing, food, overtime, night, holiday, mission,
  marriage allowance, fixed benefits and each custom monthly benefit) and its total
  includes them all; the «کسورات» table lists all deduction lines (employee insurance,
  tax, unpaid leave as «کسور مرخصی بدون حقوق (X روز)» when above 0, other deductions and each custom monthly deduction) and its total
  includes them all; then the net-pay banner, signature lines and a footer with
  personnel/insurance identity and page number. The old standalone «مزایای ماه» and
  «کسورات ماه» boxes are removed. Displayed rows sum exactly to the displayed totals and
  **net = جمع حقوق و مزایا − جمع کسورات** to the rial (covered by tests).
* **Persian shaping / ZWNJ:** `lib/services/pdf_text_shaper.dart` converts Arabic/Persian
  letters to their presentation forms (isolated/final/initial/medial). ZWNJ (U+200C) breaks
  joining and is removed from the drawn text, so words such as اضافه‌کاری، شب‌کاری and
  کمک‌هزینه render joined correctly. Every PDF text run and every table cell is shaped and
  drawn with RTL bidi. Vazirmatn contains all needed presentation forms, so glyph subsetting
  includes them.
* `PdfReportTemplate` stays the swappable interface (id, title, build). The registry
  `PdfReportService.templates` holds `attendance_report` (`AttendanceReportTemplate`) and
  `payslip` (`PayslipTemplate`); `renderAttendanceReport` and `renderPayslip` render them.
  The engine, the snapshot and the saved `PayrollResult` stay unchanged.
* **Excel export is unchanged** and stays one workbook: «کارکرد روزانه» + «خلاصه ماه»
  (which includes monetary summary rows) + the optional `Adjustments` sheet. It is not
  split into a money-free attendance file.
* Print on Windows opens the system dialog; on mobile the platform print sheet appears.
  Share/save uses the platform sheet.

---

## 12. CI

`.github/workflows/flutter.yml` runs on every push and pull request:

```
flutter pub get
flutter analyze --no-fatal-infos
flutter test
```

Open the **Actions** tab on GitHub to see the result. A green run means the code resolves,
analyzes and the payroll tests pass.

`.github/workflows/build.yml` also runs on pushes to `feat/mvp-phase1` and `main`,
and by hand:

1. `windows` job on `windows-latest`: generates the runners (they are not in the
   repository), sets the Persian window title, generates the icon, runs
   `flutter build windows --release`, uploads **`windows-release`**.
2. `android` job on `ubuntu-latest`: starts only when `windows` is green (`needs:`), sets the
   Persian app label, generates the icon and splash, builds
   `flutter build apk --debug` → **`android-apk-debug`**, then configures release
   signing and builds `flutter build apk --release`.
   * **All four signing secrets set** (`ANDROID_KEYSTORE_BASE64`,
     `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`): the job
     decodes the keystore to `$RUNNER_TEMP/keystore.jks`, writes `android/key.properties`,
     patches the generated Gradle file with `tool/configure_android_signing.py`, builds
     the signed release APK, and uploads **`android-apk-release-signed`**.
   * **Secrets not set**: the job prints
     `Signing secrets not configured; producing debug-signed release APK.` and uploads
     **`android-apk-release`** (debug-signed, same as before).
   * The temporary keystore and `android/key.properties` are deleted in an `always()` step.
     They are never committed (`.gitignore` covers `*.jks`, `*.keystore` and
     `android/key.properties`).

Download the files from the run page under **Artifacts**.

> The Windows artifact `windows-release` contains the runnable `Release/` folder. Extract
> it and run `time_personeli.exe` from the folder root, with the other files kept next to it.

### Startup work

`main()` calls `runApp` immediately; opening the database, running migrations, seeding the
first rule version and the daily auto backup all happen after the first frame while a small
brand-coloured splash is shown. The native splash therefore covers only the framework
start, not database work. Section 14 says what could not be measured.

---

## 13. Acceptance checklist

| Test | How to check |
| --- | --- |
| Real month matches to the rial | Enter a real month, compare «حقوق ماه» with your own calculation |
| Overtime change does not touch an old month | Save month A, add a new rule version with a different multiplier, reopen month A |
| Leave + mission on one day | Set both on a day; the mission day must win and show the hint |
| Dark mode | «تنظیمات → ظاهر برنامه»: switch تیره / روشن / سیستم and read every screen and the day sheet |
| Theme survives a restart | Pick تیره, close the app, reopen: it must still be dark |
| App icon | Install the APK: the home screen shows the receipt/magnifier icon, not the Flutter logo |
| Window title | Run the Windows build: the title bar shows «حقوق چی» |
| Splash on cold start | Open the app from a stopped state: brand-coloured splash, then the dashboard |
| Backup → delete DB → restore | Backup, remove the DB file with the app closed, reopen, restore the zip |
| Excel sums | Open the `.xlsx`, select the hours columns, check the status-bar sum |
| PDF font and print | Print on Windows and on a phone; Persian glyphs must be joined correctly |
| Attendance PDF has no money | Open «گزارش‌ها» → «چاپ گزارش کارکرد»: no ریال/تومان, no salary, benefits, deductions or net pay |
| Payslip totals | Open «چاپ فیش حقوقی»: every benefit/deduction row is inside its main table and net = جمع حقوق و مزایا − جمع کسورات |
| ZWNJ words in PDF | Check اضافه‌کاری، شب‌کاری and کمک‌هزینه in the preview: letters must be joined correctly |
| Day sheet without chips | Open a day: the preset chip row is gone; hours, overtime, night, holiday, leave, mission, note and Save are present |
| Day sheet date | The two header lines show the same Jalali date and weekday; the day number is never 0 |
| Kill app mid-entry | Save a day, force-close the app, reopen: the day must still be there |
| Thousands separators | Type 1200000 in a rule or allowance field: it must show ۱٬۲۰۰٬۰۰۰ and save the same number |
| Rule edit in place | Edit a rule version that no saved month uses: the table must keep one row with a new `updated_at` |
| Rule edit of a used version | Edit a version that a saved month uses: a new row must appear and the saved month's payroll must not change |
| Rule delete | Delete an unused version (works) and a used version (blocked with the Persian message) |
| Attendance day | Switch to «شناور», enter 08:00–17:00 with a 60 minute break: worked time must show ۸ ساعت |
| Overnight shift | Enter 22:00–06:00: it must count 8 hours and show «شیفت شب» |
| Overtime basis | Set the basis to ماهانه and check that the monthly summary and payroll use the monthly minutes |
| Overtime mode — law | Save a month with «قانون کار». Payroll, PDF and Excel must show «قانون کار» and the rule-based overtime pay |
| Overtime mode — fixed hourly | Switch to «ثابت ساعتی», enter a rate per hour, press «محاسبه دوباره» and save: overtime pay = minutes / 60 × rate; the saved law-mode month must keep its old numbers |
| Marriage toggle | Set «حق تاهل» in «قوانین», turn «متأهل» on in Settings: gross, insurance and tax must follow the flags; turn it off and recalculate: the allowance must be gone |
| Fixed benefits | Set name + amount for each benefit in «قوانین»: applied in gross per flags; set amount back to 0: hidden |
| Custom benefit | In «حقوق» press «افزودن مزایا», add a benefit with both checkboxes: it must appear in gross/insurance/tax and in PDF/Excel after recalculation |
| Custom deduction | Press «افزودن کسورات», add a deduction: only net pay must drop; delete it and recalculate: it must disappear |
| Old backup | Restore a backup made before this version: the data must open and overtime must show in minutes |
| Annual leave setting | «تنظیمات» shows «سهمیه مرخصی سالانه (روز)» with default 26; the old «موظفی روزانه»/«موظفی ماهانه» fields are gone; 0 or above 60 shows a Persian error |
| Per-month required hours | In «حقوق» enter «موظفی این ماه (ساعت)» (for example 177.5); reopen the month: it shows the saved value; a new month prefills from the previous month or 176 |
| Calculated working days | «حقوق» shows «روزهای کاری محاسبه‌شده» and derived «موظفی روزانه»; mark a non-Friday day as تعطیل and check it is subtracted once; a Friday marked تعطیل is not subtracted twice |
| Multiple intervals | Switch to «شناور», add two intervals (08:00–12:00 and 13:00–17:00) with break 30: preview shows 7:30 and the day saves both intervals |
| Interval validation | Try an empty interval, equal start/end, or overlapping intervals: each shows a Persian error; an overnight interval shows «شیفت شب» and can be saved; a day over 16 hours still saves with a warning |
| Unpaid leave deduction | Mark one day «بدون حقوق» and recalculate: payslip shows «کسور مرخصی بدون حقوق (۱ روز)» equal to base monthly salary / daily divisor, insurance and tax are lower, and net = جمع حقوق و مزایا − جمع کسورات |
| Leave report | Open «گزارش‌ها» → «گزارش مرخصی»: choose a year, check سهمیه سالانه, entitled used days, remaining (negative highlighted) and monthly breakdown; sick and unpaid days are not counted as used |
| Leave balance types | Mark entitled, sick and unpaid days in one year: only entitled days reduce the remaining balance |

---

## 14. Verification status

This repository was written **without a local Flutter/Dart SDK**, as required.
What was checked and what was not:

**Checked on GitHub Actions (Flutter 3.50.3, Dart 3.14.3):**

* `flutter pub get` succeeds with the new dev dependencies.
* `flutter analyze` reports no errors and no warnings.
* `flutter test` passes the payroll, Jalali-month, tax, snapshot, rules edit/delete,
  number formatter/parser, attendance, required-hours, overtime mode, marriage allowance,
  fixed benefits, monthly adjustments, month snapshot flow, database migration, Jalali
  date boundary, PDF report content/generation and ZWNJ shaping tests.
* The icon and splash generators run and their files exist before the build.
* `flutter build windows --release` produces `windows-release`.
* `flutter build apk --debug` produces `android-apk-debug`.
* `flutter build apk --release` produces `android-apk-release` when signing secrets are
  absent (debug-signed fallback; CI log shows `Signing secrets not configured; producing
  debug-signed release APK.`).
* Runs: <https://github.com/mohoyek/Time_personeli/actions>

**Not checked (needs a running app, a phone or a macOS machine):**

* How dark mode looks on a real screen; only the build is proven.
* The icon on a real launcher and the title bar on a real Windows desktop.
* Startup timing on a real device (no measurement was possible here).
* Actual visual rendering of ZWNJ words (اضافه‌کاری، شب‌کاری، کمک‌هزینه) in generated PDFs,
  print dialogs and Excel opening in Microsoft Excel.
* Backup, restore and undo on real folders.
* The iOS build.
* A release APK signed with the real upload keystore; the owner must add the four secrets
  and re-run CI to check the signed path.
* A Windows smoke test on the downloaded `windows-release` artifact.
* The attendance UI on a real screen with the new «شناور» label and the hours-based required fields.
* The overtime mode radio group in dark mode.
* The custom adjustment sheet (add, validate, delete) on a real screen.
* Overnight shifts and hybrid months with real data.
* The layout of the merged payslip tables when there are many benefit/deduction rows.
* Dark mode readability of the new Reports screen buttons and report cards.
* Excel columns summing and the `Adjustments` sheet opening in Microsoft Excel.
* Restoring a backup made before this version (and after the schema 6 migration).
* Dark mode with the new attendance, overtime-mode and marriage fields.

Please run `flutter pub get`, `flutter analyze` and `flutter test` locally, then the app,
and go through the acceptance checklist in section 13.

---

## 15. Android release signing

CI signs the release APK only when all four repository secrets are set. Without them it
still builds the debug-signed release APK (see section 12).

Run these commands on your machine, in the repository root:

1. Create the upload keystore:

```bash
keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

`keytool` asks for a keystore password, a key password and your name and details.
Remember both passwords and the alias (`upload`).

2. Encode the keystore for the GitHub secret:

```bash
# Linux
base64 -w 0 upload-keystore.jks

# macOS
base64 -i upload-keystore.jks -o -
```

Copy the whole output (one line) as the secret value.

3. Add the secrets in GitHub: **Settings → Secrets and variables → Actions → New repository secret**:

| Secret | Value |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | the base64 output from step 2 |
| `ANDROID_KEYSTORE_PASSWORD` | the keystore password |
| `ANDROID_KEY_ALIAS` | `upload` (or your chosen alias) |
| `ANDROID_KEY_PASSWORD` | the key password |

4. Run the **Build** workflow (push to `main` or `feat/mvp-phase1`, or **Run workflow**).
With all four secrets the APK artifact is named `android-apk-release-signed`; without
them it is `android-apk-release` (debug-signed).

> **Back up the keystore file and both passwords somewhere safe** (for example an
> encrypted backup and a password manager). You need the same keystore to sign every
> future update of the app. If you lose it, you can not sign an update for the installed
> app with the same signature.

**Never commit `upload-keystore.jks`, any `*.jks` / `*.keystore` file or
`android/key.properties`.** They are listed in `.gitignore`. The CI runner creates
`android/key.properties` only for the job and deletes the temporary keystore and the
properties file at the end of the job.

---

## 16. Work entry modes

The app has two ways to fill a day; the mode is a setting, the stored rows are not
converted by it.

* **دستی (manual)** — the default. You type regular hours and overtime minutes, plus a
  shift-work selector when shift work is enabled in the rules. The old night-shift
  numeric input is removed. The day sheet has the input fields only (regular hours,
  overtime minutes, shift selector, holiday toggle, leave, mission, note) and the Save
  button; the old shortcut preset chips were removed.
* **شناور (attendance)** — the label is «شناور»; the internal id stays `attendance`.
  A day holds a list of intervals in the new `work_intervals` table
  (`work_date`, `start_minutes`, `end_minutes`, `created_at`; index on `work_date`).
  The day sheet lists the intervals of that day; each row has start and end 24-hour
  pickers (Persian digits), «اکنون شروع» / «اکنون پایان» buttons and a delete icon.
  «افزودن بازه» adds another interval. The break is still a separate per-day input
  (`work_days.break_minutes`, starting from the default break); gaps between intervals are
  never auto-computed into the break.
  Worked minutes = sum of raw interval durations (an overnight interval with end < start
  adds 1440) minus the day-level break, clamped at >= 0. The live preview uses
  `formatMinutes` («۲ ساعت و ۲۰ دقیقه»). In floating mode the day sheet hides the manual
  numeric row: «ساعت عادی», «اضافه‌کاری (دقیقه)» and the old «شب‌کاری» input are not
  rendered. The shift-work selector is shown in both modes when `shift_work_enabled` is
  true and hidden when it is false.
  Validation shows Persian errors for an empty/incomplete interval, start == end, times
  outside 00:00–23:59 and overlapping intervals in the same day (including overlaps across
  midnight). An overnight interval is allowed and shows «شیفت شب». A day over 16 hours still
  saves with a warning. See section 29 for balance rules.

The mode label is **«شناور»**. The internal identifier stays `attendance` (enum value, DB values
and the `work_entry_mode` setting are unchanged), so existing data keeps working.

Switch in «تنظیمات ← تنظیمات حضور و اضافه‌کاری». Switching modes never rewrites a row:

* A row **with intervals** (or legacy clock-in/clock-out columns) is a floating row, even
  if the app is now in manual mode. Legacy clock rows are migrated into one interval by
  schema 7; the old clock columns stay in the table but new logic/UI ignores them when
  intervals exist. The migration is idempotent (a `NOT EXISTS` guard prevents duplicates).
* A row **without** intervals or legacy clock times is a manual row, even if the app is
  now in floating mode. A loaded manual row with hours keeps its manual fields editable,
  so a mixed month still works; brand-new days in floating mode show only the interval
  editor. Manual overtime is still entered directly in minutes and is never altered by
  required hours.
* A month can therefore mix both kinds of rows. Payroll handles each row by its own type.

## 17. Units

* Overtime is stored as **integer minutes** (`work_days.overtime_minutes`). Old data was
  converted once: `round(hours × 60)`.
* Full text: «۲ ساعت و ۲۰ دقیقه» — dashboard, monthly summary, PDF summary, day sheet.
* Compact text: «۲:۲۰» — calendar cells and dense tables.
* Excel has a numeric minutes column (integer, so `SUM` works) **and** a `H:MM` text
  column next to it.
* Hours fields (regular and night hours) keep decimals, displayed with the Persian decimal
  separator.
* Every numeric input shows thousand separators while you type and is read back with
  `parseNumber`, which accepts Persian and Arabic digits. No separator reaches the
  database.
* Dates, times, IDs and phone-like numbers are never formatted with thousand separators.

## 18. Overtime basis and per-month required hours

Set the basis in «تنظیمات ← مبنای اضافه‌کاری». Required hours are **no longer in
Settings**: «موظفی روزانه» and «موظفی ماهانه» were removed from the Settings screen. The old
`daily_required_minutes` / `monthly_required_minutes` keys may remain in existing databases
unused and are not deleted.

The monthly required hours are entered per Jalali month in the Monthly Payroll screen under
«موظفی این ماه (ساعت)»:

* Decimal hours are allowed (for example 176 or 177.5); the value is stored as minutes
  `round(hours × 60)` in the existing key/value `settings` table under the key
  `monthly_required_minutes_<YYYY-MM>` (for example `monthly_required_minutes_1404-01`).
  No new table is used.
* **Prefill:** show the month's own saved value if present; otherwise the previous month's
  saved value if present; otherwise 176 hours (10560 minutes). The user can edit it.
* **Working days of the Jalali month:** all days of the month, minus Fridays
  (`persianWeekdayIndex(date) == 6`), minus days in `work_days` for that month marked as
  holiday (the existing تعطیل toggle). A Friday that is also marked holiday is subtracted
  only once.
* **Derived daily required:** `round(monthly_required_minutes / working_days)`. The screen
  shows «روزهای کاری محاسبه‌شده: X روز» and «موظفی روزانه: Y» (compact H:MM). If
  working days is 0, the calculation falls back to 30 days and shows a Persian warning.
* **Overtime basis:** `monthly`: `max(0, sum worked minutes of month − monthly required
  minutes)`. `daily`: `sum over working days of max(0, worked day − daily required
  minutes)`. Both values are shown in the monthly summary as before; payroll uses the
  selected basis. Overtime pricing itself is unchanged.
* **Manual rows:** in manual mode overtime is entered directly by the user; the monthly
  required field may be shown for reference but never alters manual overtime and does not
  block saving manual days. `monthly` overtime = attendance worked sum above monthly
  required + manual overtime; `daily` overtime = attendance daily excess over derived daily
  required + manual overtime.
* **Snapshot:** `monthly_calcs.result` stores `monthly_required_minutes`,
  `working_days_count` and `daily_required_minutes`. Old snapshots without these fields
  decode as 0 and keep their original numbers; they are never recomputed.

Changing the required value or settings never changes a saved month. Recalculate and save
to write a new snapshot.

## 19. Rule versions

* Each row in «قوانین» has **ویرایش** and **حذف**.
* Delete: a version used by any saved month is blocked with «این نسخه در محاسبات
  ذخیره‌شده استفاده شده و قابل حذف نیست.» Otherwise you confirm and the row is removed.
* Edit: a version that no saved month uses is updated in place (same id, fresh
  `updated_at`). A version that a saved month uses is **copied into a new row** with the
  edited values and the same `effective_from` by default (you can pick another date). The
  old row is never touched, and the app says so: «این نسخه در محاسبات قبلی استفاده شده؛
  تغییرات به‌صورت نسخه جدید ذخیره می‌شود.»

## 20. Migration notes

Schema history (`AppInfo.schemaVersion` = **8**):

| Version | Change |
| --- | --- |
| 1 | MVP baseline |
| 2 | `theme_mode` setting (default `system`) |
| 3 | `law_versions.updated_at` for in-place edits |
| 4 | `work_days.overtime_hours` → `overtime_minutes` (integer minutes) |
| 5 | `work_days.clock_in_minutes`, `clock_out_minutes`, `break_minutes` and the attendance settings |
| 6 | `monthly_adjustments` table; settings keys `overtime_mode`, `fixed_overtime_hourly_rate`, `is_married` |
| 7 | `work_intervals` table + `idx_work_intervals_date` index; legacy clock-in/out rows copied into one interval; `annual_leave_days = 26` setting inserted when missing |
| 8 | `work_days.shift_type` nullable column for shift work |

The hours column is **dropped**: the table is rebuilt (rows copied with
`round(hours × 60)`), because older Android SQLite builds do not support
`ALTER TABLE ... DROP COLUMN`. Every migration checks first, so it is safe to run twice.

**Rule fields stay in JSON.** The marriage allowance and fixed-benefit fields (and the
overtime-mode / married settings) are stored in the existing `law_versions.parameters` and
`monthly_calcs` JSON, not in new SQL columns; the `settings` table is key/value, so the new
settings are rows. Schema 6 only creates `monthly_adjustments` and inserts the missing
settings keys with `ConflictAlgorithm.ignore`. Old parameter and snapshot JSON decodes the
new fields as 0 / the documented flag defaults, so old saved months render exactly their
original numbers and no `monthly_calcs` row is migrated.

**Schema 7 (floating intervals).** `work_intervals` is created with `IF NOT EXISTS`, and
the migration copies each `work_days` row that has both clock values and no existing
interval using an `INSERT ... SELECT ... WHERE NOT EXISTS` guard. Running it twice creates
no duplicate and changes no old `work_days` clock columns. Per-month required hours use the
key/value `settings` table (`monthly_required_minutes_<YYYY-MM>`), so no column or table is
added for them. Old snapshots without the new required fields keep their stored numbers and
decode the missing fields as 0. `annual_leave_days` defaults to 26 and existing values are
preserved (`ConflictAlgorithm.ignore`).

**Schema 8 (shift work).** `work_days.shift_type` is added with a column-exists guard;
old rows default to `NULL`/no shift. Shift-work parameters live in `law_versions.parameters`
and `monthly_calcs.parameters` JSON (`shift_work_enabled` and the three rates), while the
result snapshot stores the enabled flag, rates, totals and per-day `shift_type`. Old
snapshots without these fields decode as disabled/0/empty and keep their original legacy
`nightShiftPayRial` numbers. This step never rewrites old `monthly_calcs` rows and is
safe to run twice.

**Restore of an old backup**: restore is allowed. The zip's `database.db` is written over
the current file and reopened, which runs the same migrations as a normal app start. A
backup from a newer app version is refused unless you confirm the warning; if you do, the
newer file is opened and its extra tables stay untouched. Safety backup, undo and the
manifest version check are unchanged.

---

## 22. Overtime modes

Set in «تنظیمات ← نحوه محاسبه اضافه‌کاری». The choice is stored under `overtime_mode`.

* **قانون کار (`law`)** — the default. Overtime pay = `(overtime_minutes / 60) × hourly rate × overtime multiplier`.
  The hourly rate and the multiplier come from the rule version. Existing users see no change.
* **ثابت ساعتی (`fixed_hourly`)** — a fixed rial rate per overtime hour, independent of the
  base salary: `overtime_pay = (overtime_minutes / 60) × fixed_overtime_hourly_rate`
  (rounded to rial). The rate field appears under this mode only.

Only one mode is active. Example: 140 minutes at 100,000 rial per hour = 233,333.33 → 233,333 rial.

**Snapshot:** the mode and the fixed rate used are stored in the month snapshot
(`monthly_calcs.result` keys `overtime_mode` and `fixed_overtime_hourly_rate`), and the mode
label («قانون کار» / «ثابت ساعتی») is shown in the Payroll screen, PDF and Excel. Switching
the mode later never changes a saved month; press «محاسبه دوباره» and save to write a new
snapshot. Old snapshots without these fields read as `law` with rate 0 and keep their numbers.

## 23. Marriage allowance

* In «قوانین ← حق تاهل»: amount in rial (default **0**) and two checkboxes:
  «مشمول بیمه» and «مشمول مالیات» (both **true** by default).
* In «تنظیمات ← اطلاعات شخصی»: the «متأهل» switch (`is_married`, default **false**).
* Payroll adds the allowance to gross only when «متأهل» is on **and** the amount is above 0.
  Insurance and tax follow the two rule flags.
* The snapshot stores the allowance amount and flags in the rule parameters JSON and
  `is_married` with the applied amount in the result JSON. Old snapshots default to
  0 / false and add nothing.
* PDF and Excel show «حق تاهل» only when it was applied and is above 0.

## 24. Fixed benefits

Two rule fields with editable names:

| Field | Default name | Default amount | Default insurable | Default taxable |
| --- | --- | --- | --- | --- |
| `fixed_benefit_1_*` | حق مسکن | 0 | true | true |
| `fixed_benefit_2_*` | بن کارگری | 0 | false | true |

* Edit both in «قوانین ← مزایای ثابت»: name, amount (rial), «مشمول بیمه», «مشمول مالیات».
* A benefit is added to gross only when the name is not empty **and** the amount is above 0.
  Insurance and tax follow its own flags.
* **To hide a benefit**, leave its amount at 0 (or clear the name). It is then not applied
  and does not appear in the Payroll screen, PDF or Excel.
* All eight fields are stored in the rule version and in the month snapshot JSON. Old
  snapshots have amount 0, so nothing is added to past months.

## 25. Monthly adjustments

The «حقوق» screen has two buttons: «افزودن مزایا» and «افزودن کسورات».

* Each entry belongs to one Jalali month (`year_month`, for example `1404-01`) and is stored
  in `monthly_adjustments`: `kind` (`benefit` / `deduction`), `name`, `amount` (rial),
  `is_insurable`, `is_taxable`, `note`, `created_at`.
* **Benefit:** added to gross; insurance and tax follow its checkboxes (both true by default).
* **Deduction:** subtracted from net pay after tax. It is never in the insurance or tax base
  (the stored flags are 0).
* The list is grouped by kind under the buttons. Each row shows the name, the formatted
  amount and a delete icon with confirmation.
* **Snapshot:** the month's entries are copied into the snapshot JSON array
  (`monthly_calcs.result.adjustments`). Editing or deleting entries does not change a saved
  month; press «محاسبه دوباره» and save to apply the change. Old snapshots have no array and
  are treated as empty.
* In the payslip, custom benefits are merged into «حقوق و مزایا» and custom deductions
  into «کسورات»; both totals include them (no separate month boxes). Excel adds matching
  summary rows and an `Adjustments` sheet (kind, name, amount, insurable, taxable, note)
  only when the month has adjustments.

## 26. Labels: شناور and leave settings

* **Attendance mode is labeled شناور.** The internal identifier is still `attendance`
  (enum value, DB values and the `work_entry_mode` key unchanged), so migrations and
  snapshots are not affected. Floating days now use multiple intervals (section 16).
* **Settings changes:** «موظفی روزانه» and «موظفی ماهانه» were removed from the Settings
  screen; required hours are now entered per month in the Payroll screen (section 18).
  The old database keys stay unused and are not deleted.
* **Annual leave entitlement:** «تنظیمات» has «سهمیه مرخصی سالانه (روز)» — integer days,
  default **26**, stored in the existing `settings` key/value table under `annual_leave_days`.
  Values must be greater than 0 and at most 60; invalid input shows a Persian error.
  Entitlement is used by the leave balance and the yearly leave report (sections 29 and 30).

## 27. Phase 2 (payslip) — done

* `PayrollService` is pure and takes a `LawParameters` snapshot.
* `PayrollResult` has base salary, allowances, overtime, night, holiday, mission,
  insurance (employee/employer/base), taxable income, tax, deductions and net pay.
* `monthly_calcs` stores the exact result, so a reprint is stable.
* `AppSettings` has personnel code, insurance number and print note.
* `PayslipTemplate implements PdfReportTemplate` is registered as `payslip`, and
  «گزارش‌ها» has «چاپ فیش حقوقی» and «چاپ گزارش کارکرد». The calculation engine and saved
  snapshots are unchanged.

## 28. Release checklist

Run before sharing a release:

- [ ] CI is green on `main` (Flutter CI and Build).
- [ ] The annotated tag is pushed (`v1.0.0` on the release merge commit).
- [ ] Download the `windows-release` artifact, run `time_personeli.exe` from its folder
      root, and smoke-test the app.
- [ ] Install the Android APK and smoke-test the app.
- [ ] Make a backup, delete the database with the app closed, restore the backup, and
      check the data.
- [ ] On Android 11+: open «پشتیبان‌گیری و بازیابی», check that the default path is the
      app-specific `Android/data/<package>/files/backups` folder, create a manual backup,
      use «اشتراک‌گذاری آخرین بکاپ», then restore from a `.zip` file with the document
      picker. Check that no storage root/protected folder is offered as a writable path.
      On Windows: change the backup folder, confirm a bad path is rejected by the write
      probe, and confirm the fallback warning appears.
- [ ] Day sheet in floating mode: confirm «ساعت عادی», «اضافه‌کاری (دقیقه)» and the old
      «شب‌کاری» input are hidden; interval list, break, holiday, leave, mission, note and
      save remain.
- [ ] Day sheet in manual mode: confirm regular hours, overtime and the «نوبت‌کاری»
      selector appear; confirm the selector is hidden when shift work is disabled in the
      rules.
- [ ] With shift work enabled in «قوانین», save morning/evening/night days and check the
      shift-work line in the payroll screen, payslip PDF and Excel, and the shift-type
      column/row in the attendance PDF and Excel. Reopen an old saved month and confirm its
      numbers, including legacy night shift, did not change.
- [ ] Verify the real 1404 rule values in «قوانین» against the official circulars.

## 29. Leave balance and unpaid deduction

Leave types come from the existing `LeaveType` enum / leave dropdown; no labels or field
names are hardcoded:

* **استحقاقی (`paid`)** — counts toward annual leave used.
* **استعلاجی (`sick`)** — does **not** count toward the annual balance and causes no pay
deduction from this rule.
* **بدون حقوق (`unpaid`)** — does **not** count toward the annual balance and **does**
  reduce pay.
* Any other leave type has no balance effect and no deduction unless already handled
  elsewhere. There is no hourly leave and no carry-over from the previous year.
* Entitlement comes from `annual_leave_days` (default 26). Remaining = entitlement − used
  entitled days; it can be negative.
* **Unpaid deduction:** one daily wage per unpaid day in the month. Daily wage source is
  the rule's `baseMonthlySalaryRial / dailyDivisor` (default 30). The deduction is applied
  before insurance and tax base computation: gross used for the bases is reduced by the
  same amount, both bases are clamped at >= 0, then insurance and tax are computed.
  The payslip shows «کسور مرخصی بدون حقوق (X روز)» in the deductions table and
  `net = gross − deductions`. Old snapshots are not changed; recalculation writes a new
  snapshot.

## 30. Yearly leave report

In «گزارش‌ها» → «گزارش مرخصی» (no PDF/Excel export for this report):

* **Year selector:** Jalali year, default current year; the list contains all years with
  any leave data plus the current year.
* **For the selected year:** «سهمیه سالانه» (from the setting), «مرخصی استحقاقی
  استفاده‌شده» (count of entitled days only), «مانده» = entitlement − used (negative shows a
  warning), and a compact monthly breakdown (month name and entitled days used, only months
  with more than zero).
* Sick and unpaid days are not included in «استفاده‌شده» or the remaining balance. No hourly
  leave and no carry-over are added.

## 31. Android backup (Scoped Storage)

Android 11+ blocks raw file access to the storage root and protected top-level folders such
as the download root or some `Android/data` parents. The system folder picker shows
«نمی‌توانید از این پوشه استفاده کنید» for these folders.

* **Default destination:** the app-specific external directory
  `getExternalStorageDirectory()/backups`, i.e.
  `Android/data/<package>/files/backups`. It needs no storage permission, survives app
  restarts and is visible through a file manager or USB. It is created on demand.
* **Windows:** keeps the existing user-selected folder behaviour; an empty setting uses
  `Documents/TimePersoneliBackups`. The picker validates the chosen folder with a
  `.write_test` write/delete probe before saving. If the folder is not writable, the app
  keeps the old setting and shows a Persian error.
* **Android picker guidance:** the «تغییر مسیر» folder button is hidden on Android; the
  Settings and Backup screens show the resolved app-specific path instead, with
  «کپی مسیر», «اشتراک‌گذاری آخرین بکاپ» and «بازگرداندن به مسیر پیش‌فرض». This avoids
  pretending that arbitrary SAF/raw paths will keep working after a restart. If an old
  version saved a raw custom folder, the app detects it, falls back to the app-specific
  folder and shows a Persian warning; the warning is also stored under the `backup_warning`
  setting so the daily auto backup can report it.
* **Restore:** «بازیابی از فایل» uses `file_picker.pickFiles` (the document picker), which
  works without folder restrictions. It still creates a safety backup first.
* **Auto backup:** uses the same resolved folder every day, prunes to the newest 10 zips,
  and works after restart. If a previously saved folder becomes unwritable, it falls back
  to the default folder and records the warning instead of crashing.
* **Export/share:** manual backups show a snackbar with the written path and a
  «اشتراک‌گذاری» action; Android Settings also has «اشتراک‌گذاری آخرین بکاپ» through
  `share_plus`, so the zip can be sent to Files, Drive or another app.

## 32. Shift work (نوبت‌کاری)

Shift work replaces the old per-day night-shift input without deleting legacy data.

* **Rules screen:** «قوانین» has a «نوبت‌کاری» section with the checkbox
  «فعال بودن نوبت‌کاری». When it is checked, three percentage fields appear:
  «فوق‌العاده نوبت‌کاری صبح‌کاری», «فوق‌العاده نوبت‌کاری عصرکاری» and
  «فوق‌العاده نوبت‌کاری شب‌کاری». Values are fractions of the hourly base wage, the same
  convention as the legacy night-shift rate (for example 20% is stored as `0.20`).
  Negative values are rejected. The old `nightShiftExtraRate`, `nightShiftStartHour` and
  `nightShiftEndHour` fields stay in the JSON model and old snapshots but are hidden from
  the new editor and marked «قدیمی» in the version details.
* **Day sheet:** when shift work is enabled, a «نوبت‌کاری» dropdown offers «بدون نوبت»,
  «صبح‌کاری», «عصرکاری» and «شب‌کاری». It appears in manual and floating modes; when
  disabled it is hidden and no shift pay is calculated. The value is stored in
  `work_days.shift_type` (`morning`, `evening`, `night`; `NULL` means none).
* **Calculation:** shift pay = `workedHours × hourlyRate × rate`. Worked hours are the
  manual regular hours, or the sum of floating intervals minus break. Overtime is not
  included in the shift base. Shift pay is added to gross and enters the insurance and
  tax bases exactly like the legacy night shift allowance. Legacy `night_hours` entries
  keep their old formula and rate.
* **Payslip/PDF/Excel:** when shift pay is above 0, the payslip and payroll screen show a
  «فوق‌العاده نوبت‌کاری» earning line. The attendance PDF adds a «نوبت‌کاری» column only
  when shift work is enabled; Excel adds the shift-type column and the shift-work summary
  row with numeric cells. Displayed rows still sum to gross/total deductions and
  `net = gross − deductions`.
* **Snapshot:** `monthly_calcs.parameters` stores `shift_work_enabled` and the three rates;
  `monthly_calcs.result` stores `shift_work_enabled`, the rates, totals and per-day
  `shift_work_days` (`date`, `shift_type`). Old snapshots without these fields decode as
  disabled with 0 rates and empty days, and keep their original `nightShiftPayRial` and
  totals.
