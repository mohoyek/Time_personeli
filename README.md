# Time Personeli — کارکرد و حقوق

Single-user, **fully offline** work-hours and payroll app for Windows, Android and iOS.
Flutter + SQLite (one local file). Persian RTL UI, Jalali calendar, Vazirmatn font.
Phase 1 (MVP): work log, missions, monthly payroll, Excel export, PDF print, backup/restore.
Phase 2 will add payslip printing only — the calculation engine and saved results already
contain every payslip field.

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

> SQLite note: `sqflite_common_ffi` 2.4+ (Dart 3.12+) bundles SQLite. If pub
> resolves 2.3.x on an older Flutter, a **release** build needs `sqlite3.dll`
> next to the `.exe`. Debug builds work without it.

### Android

```bash
flutter build apk --release
flutter build appbundle --release
# output: build/app/outputs/flutter-apk/app-release.apk
```

> **Android release build in CI is debug-signed.** No keystore is in the repository and
> CI must not hold signing secrets, so the generated Gradle project signs the release
> build with the debug key. CI release APK is debug-signed. For distribution, sign with
> your own keystore: add `android/key.properties` and the signing config on your machine
> (never commit them). The appbundle for the store must be signed the same way.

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
  models/                   JalaliMonth, LawParameters, LawVersion, WorkDay, Mission,
                            PayrollResult, MonthlyCalc, AppSettings (+ AppThemeMode)
  data/                     AppDatabase (schema/migrations), Repository (all SQL)
  services/
    payroll_service.dart        pure calculation engine (no DB, no Flutter)
    month_payroll_service.dart  loads rules + days + missions, saves snapshots
    backup_service.dart         zip backup, restore, safety backup, prune, undo
    excel_export_service.dart   two RTL sheets with real numbers
    pdf_templates.dart          swappable PDF template interface + monthly summary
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
tool/
  apply_display_name.py    sets the Persian label/title after `flutter create`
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
| `law_versions` | one row per rule version: `label`, `effective_from`, full `parameters` JSON, `note`, `created_at` |
| `work_days` | one row per day: `regular_hours`, `overtime_minutes`, `night_hours`, `clock_in_minutes`, `clock_out_minutes`, `break_minutes`, `is_holiday`, `leave_type`, `mission_id`, `note` |
| `missions` | `start_date`, `end_date`, `days`, `destination`, `allowance_per_day_rial`, `note` |
| `monthly_calcs` | one row per Jalali month: rule version id + label, **full parameter snapshot**, computed result JSON, `computed_at` |
| `settings` | key/value: name, job title, workplace, personnel code, insurance number, backup folder, auto-backup flag, last auto-backup date, safety/undo paths, print note, copies, **theme mode**, **work entry mode, daily/monthly required minutes, default break, overtime basis** |

See sections 16–20 for work entry modes, units, the overtime basis, rule versions and
migration notes.

### Schema migrations

`AppInfo.schemaVersion` is now **2**. Version 1 is the MVP baseline.

* **Version 2** adds the appearance setting. `settings` is a key/value table, so no column
  is added: `AppDatabase._migrate` inserts `theme_mode = system` once
  (`ConflictAlgorithm.ignore`). Existing users therefore start on «سیستم» (follow the
  device) and keep their data; a user who already picked a theme keeps that value.
  `AppSettings` also falls back to `system` when the key is missing, so an old backup
  restores without an error.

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

overtimePay       = overtimeHours * hourlyRate * overtimeMultiplier        (default 1.4)
nightShiftPay     = nightHours    * hourlyRate * nightShiftExtraRate      (default 35%)
holidayPay        = holidayRegularHours * hourlyRate * holidayExtraRate   (default 40%)
seniorityPay      = baseMonthlySalary * seniorityAnnualRate * seniorityYears
missionPay        = missionDays * (mission.allowancePerDay ?? missionAllowancePerDayRial)

gross             = base + seniority + housing + food + overtime
                    + night + holiday + mission
insuranceBase     = (gross - missionPay), capped by insuranceCeilingRial (0 = no cap)
insuranceEmployee = insuranceBase * employeeInsuranceRate    (default 7%)
insuranceEmployer = insuranceBase * employerInsuranceRate    (default 23%)
taxableIncome     = max(0, gross - insuranceEmployee - taxExemptionMonthlyRial)
tax               = progressive brackets on taxableIncome
netPay            = gross - (insuranceEmployee + tax + unpaidLeaveDeduction)
```

**Mission days** come from the `missions` table, clipped to the selected month. A day also
counts as a mission day when its `work_day.mission_id` is set but the mission record is gone.
Mission allowance is **not** insurance-bearing by default.

**Leave + mission on the same day**: mission wins. The day is paid as a mission day and the
leave does not add a paid-leave day or a deduction. The UI shows a hint for this case.

**Unpaid leave** deducts one `dailyRate` per day when `deductUnpaidLeave` is true.
Paid leave and sick leave do not change the monthly base salary.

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

* Sheet 1 «کارکرد روزانه»: Jalali date, weekday, regular/overtime/night hours, holiday,
  leave, mission, note, plus a totals row.
* Sheet 2 «خلاصه ماه»: settings header, all earnings and deductions, net pay.
* Both sheets are RTL (`sheet.isRTL = true`).
* Hours and amounts are written as `DoubleCellValue` / `IntCellValue`, so Excel treats them
  as numbers and `SUM` works. Jalali dates are text on purpose.

### PDF (`pdf` + `printing`)

* A4, RTL, embedded **Vazirmatn** (Regular + Bold from `assets/fonts/`).
* Header: name, job title, workplace, Jalali month and creation date.
* Summary strip, daily table, earnings/deductions tables, net-pay box, signature lines.
* The page is always white with black text, in light and dark mode alike.
* `PdfReportTemplate` is an interface with an id and a title. `MonthlySummaryTemplate` is
  registered in `PdfReportService.templates`. Phase 2 only adds a `PayslipTemplate` and one
  registry line; the engine, the snapshot and the saved `PayrollResult` stay unchanged.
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
   `flutter build apk --debug` → **`android-apk-debug`**, then
   `flutter build apk --release` → **`android-apk-release`** (debug-signed, see section 6).

Download the files from the run page under **Artifacts**.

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
| Kill app mid-entry | Save a day, force-close the app, reopen: the day must still be there |
| Thousands separators | Type 1200000 in a rule or allowance field: it must show ۱٬۲۰۰٬۰۰۰ and save the same number |
| Rule edit in place | Edit a rule version that no saved month uses: the table must keep one row with a new `updated_at` |
| Rule edit of a used version | Edit a version that a saved month uses: a new row must appear and the saved month's payroll must not change |
| Rule delete | Delete an unused version (works) and a used version (blocked with the Persian message) |
| Attendance day | Switch to «شناور», enter 08:00–17:00 with a 60 minute break: worked time must show ۸ ساعت |
| Overnight shift | Enter 22:00–06:00: it must count 8 hours and show «شیفت شب» |
| Overtime basis | Set the basis to ماهانه and check that the monthly summary and payroll use the monthly minutes |
| Old backup | Restore a backup made before this version: the data must open and overtime must show in minutes |

---

## 14. Verification status

This repository was written **without a local Flutter/Dart SDK**, as required.
What was checked and what was not:

**Checked on GitHub Actions (Flutter 3.50.3, Dart 3.14.3):**

* `flutter pub get` succeeds with the new dev dependencies.
* `flutter analyze` reports no errors and no warnings.
* `flutter test` passes the payroll, Jalali-month, tax, snapshot, rules edit/delete,
  number formatter/parser, attendance and database migration tests.
* The icon and splash generators run and their files exist before the build.
* `flutter build windows --release` produces `windows-release`.
* `flutter build apk --debug` produces `android-apk-debug`.
* `flutter build apk --release` produces `android-apk-release`.
* Runs: <https://github.com/mohoyek/Time_personeli/actions>

**Not checked (needs a running app, a phone or a macOS machine):**

* How dark mode looks on a real screen; only the build is proven.
* The icon on a real launcher and the title bar on a real Windows desktop.
* Startup timing on a real device (no measurement was possible here).
* PDF font shaping, print dialogs and Excel opening in Microsoft Excel.
* Backup, restore and undo on real folders.
* The iOS build.
* A store-signed Android release (CI is debug-signed).
* The attendance UI on a real screen (time pickers, warnings, overnight indicator).
* Overnight shifts and hybrid months with real data.
* The PDF layout with the extra overtime-basis line.
* Excel columns summing in Microsoft Excel.
* Restoring a backup made before this version.
* Dark mode with the new attendance fields.

Please run `flutter pub get`, `flutter analyze` and `flutter test` locally, then the app,
and go through the acceptance checklist in section 13.

---

## 16. Work entry modes

The app has two ways to fill a day; the mode is a setting, the stored rows are not
converted by it.

* **دستی (manual)** — the default. You type regular hours, overtime minutes and night
  hours. Nothing else changes.
* **شناور (attendance)** — the label is «شناور»; the internal id stays `attendance`. You pick clock-in and clock-out with a 24-hour time
  picker (or press «اکنون» for the current time) and enter the day's break in minutes.
  The break field starts from the default break setting. The sheet shows the worked time
  live («۲ ساعت و ۲۰ دقیقه») and warns when both times are equal or when the day is over
  16 hours; it still lets you save.

Switch in «تنظیمات ← تنظیمات حضور و اضافه‌کاری». Switching modes never rewrites a row:

* A row **with** clock-in and clock-out is an attendance row, even if the app is now in
  manual mode.
* A row **without** clock times is a manual row, even if the app is now in attendance
  mode. In attendance mode such a row still shows its hour fields, so its data stays
  editable.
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

## 18. Overtime basis

Set in «تنظیمات ← مبنای اضافه‌کاری»:

* **روزانه (daily)**: each day, `max(0, worked − daily required minutes)`.
* **ماهانه (monthly)**: `max(0, sum of worked minutes − monthly required minutes)`.

Both values are computed and shown in the monthly summary and the PDF; payroll uses the
selected one. Payroll pricing itself is unchanged: the chosen minutes are converted to
hours and multiplied by the hourly rate and the rule multiplier.

Hybrid months: manual rows bring their own overtime, and monthly-basis overtime is
computed from the attendance days against the monthly requirement. A manual day counts
as `regular hours × 60 + overtime minutes` when the worked total is summed. This follows
the literal definition above; it is not a labour-law ruling.

Changing the settings never changes a saved month. Recalculate and save to write a new
snapshot.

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

Schema history (`AppInfo.schemaVersion` = **5**):

| Version | Change |
| --- | --- |
| 1 | MVP baseline |
| 2 | `theme_mode` setting (default `system`) |
| 3 | `law_versions.updated_at` for in-place edits |
| 4 | `work_days.overtime_hours` → `overtime_minutes` (integer minutes) |
| 5 | `work_days.clock_in_minutes`, `clock_out_minutes`, `break_minutes` and the attendance settings |

The hours column is **dropped**: the table is rebuilt (rows copied with
`round(hours × 60)`), because older Android SQLite builds do not support
`ALTER TABLE ... DROP COLUMN`. Every migration checks first, so it is safe to run twice.

**Restore of an old backup**: restore is allowed. The zip's `database.db` is written over
the current file and reopened, which runs the same migrations as a normal app start. A
backup from a newer app version is refused unless you confirm the warning; if you do, the
newer file is opened and its extra tables stay untouched. Safety backup, undo and the
manifest version check are unchanged.

---

## 21. Phase 2 (payslip) — already prepared

* `PayrollService` is pure and takes a `LawParameters` snapshot.
* `PayrollResult` already has base salary, allowances, overtime, night, holiday, mission,
  insurance (employee/employer/base), taxable income, tax, deductions and net pay.
* `monthly_calcs` stores the exact result, so a reprint is stable.
* `AppSettings` already has personnel code, insurance number and print note.
* Add `PayslipTemplate implements PdfReportTemplate`, register it, and add a button in
  «گزارش‌ها». No change to the calculation engine is needed.
