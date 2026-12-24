
# AGENTS.md

FinFamily is a single Flutter app (Material 3) for Indonesian family budgeting. User-facing copy and test descriptions are Indonesian. `README.md` is Flutter boilerplate, not setup documentation.

## Commands

```bash
flutter pub get
flutter analyze
flutter test
flutter test test/family_test.dart
flutter test test/recommendation_test.dart --plain-name "porsi Sekunder mengikuti kondisi keuangan"
```

No CI, Makefile, or task runner. Avoid repo-wide `dart format`: it would rewrite ~39 files. Format only files you touch.

## Current baseline (verify before blaming your change)

- At the time of writing, `flutter analyze` fails on stale `Plan(...)` fixtures in `test/notification_test.dart` and `test/plan_test.dart` (missing required `startDate`).
- `flutter test` is red: 61 pass / 26 fail; only `test/recommendation_test.dart` is fully green.
- Many failures are stale expectations: many tests still log in as `ilyas@example.com` while seed auth uses `ilyas@gmail.com`, and old plan names/fields are gone. There is also a `CategorySelector` horizontal overflow at 360 px. Run the focused file and compare before chasing failures.

## Architecture

- Entry: `lib/main.dart` -> `LoginScreen`. Existing users go to `MainShell`; new users go to `SetupScreen`. Navigation is imperative; no router or state-management package.
- State: singleton repositories in `lib/data` extend `ChangeNotifier`; screens subscribe with `ListenableBuilder`. All data is in-memory dummy data; restart or `reset()` reseeds it. No persistence, network, camera/OCR, or ML integrations yet. Comments mark repositories as the future NestJS API boundary.
- `Session` (`lib/data/session.dart`): `Session.email` is the logged-in user; `Session.spaceId` is the owner (head-of-family) email whose shared data is being read; `Session.role` is the user's role. Always key finance/transaction/plan/income data by `Session.spaceId`, not `Session.email`, or family data splits.
- Roles are `FamilyRole.kepala`, `pasangan`, `anak`; unknown emails default to `kepala`. `MainShell` gives kepala/pasangan 5 tabs and anak 4. Tab indices are hard-coded: 0 Beranda, 1 Transaksi/Catat, 2 Analisis, 3 Plan (adult) / Umpan Balik (child), 4 Keluarga (adult). Update `MainShell`, `HomeScreen`, `ChildHomeScreen`, `AnalysisScreen`, `NotificationService.actionTab`, and tests together when changing tabs.
- `Transaction.isPersonal` marks a child's personal spending: it is stored in the family space, excluded from family totals, and counted against `FamilyRepository.jatahOf(child)`. `TransactionRepository.all(space)` hides personal rows; pass `memberEmail:` for a child's rows.
- Budget math: `FinanceSetup.sisa = gaji - (kebutuhan + cicilan + tabungan + tagihanLain)`; `BudgetService.of(space).limit = sisa + extra income allocation - sum(plan.monthlyNeed(now))`, floored at 0. The limit covers Sekunder + Tersier only; Primer is separate. `UsageSummary` thresholds are 70/90/100%.
- `FinanceSetup.tabungan` is legacy/model-only: the Setup UI no longer asks for it; savings are modeled with Plans. Keep it in `toModelInput` and the formula for compatibility.

## Seeded data

- Accounts (password `Keluarga123`): `ilyas@gmail.com` (Kepala, has finance/transactions/plans), `siti.santoso@example.com` (Pasangan), `gusti@gmail.com` (Anak, jatah Rp1.000.000).
- `FamilyRepository` seeds Siti and Andi into Ilyas's space. Invite codes are `SMART-xxxxx`, valid 7 days, one-time; `codeGenerator` is overridable for deterministic tests.

## Service seams (future API/ML)

- `CategoryService`, `ReceiptService`, `RecommendationService`, `FinancialClassifier`, and `SentimentService` each expose a mutable static `instance` with a rule-based default. Integrate by assigning a new implementation, not by editing screens.
- Use `classifySafely`, `recommendSafely`, and `analyzeSafely` where failure should degrade gracefully. `ReceiptService` is a dummy 800 ms future; feedback sentiment labels are intentionally not shown to users.

## Conventions and gotchas

- User-facing strings and error messages are Indonesian; tests assert exact text. Update tests when changing copy.
- Money: use `formatRupiah`, `formatNumber`, `parseRupiah`, and `RupiahInputFormatter` from `lib/utils/rupiah.dart` (`Rp 1.500.000`, dot thousands, `-Rp` for negatives) instead of adding `intl`. Use `sharesInTenths`/`formatTenths` so category shares total exactly 100.0%.
- Most content screens use `AppBackground` and `ConstrainedBox(maxWidth: 430)`; the palette is `lib/theme/app_colors.dart`.
- Widget tests set a tall phone viewport (`1080x3000` or `1080x3600` at DPR 3) and call `tester.view.reset` in tearDown; reuse this pattern for screens with long content. `setUp` resets repositories; reset static service `instance` overrides too, since they leak across tests.
- Test descriptions cite spec IDs (e.g., `TRX_005`, `ROL_010`); keep them when editing.
