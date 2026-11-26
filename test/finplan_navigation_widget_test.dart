import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:celeng_id/data/savings_repository.dart';
import 'package:celeng_id/features/dashboard/providers/finance_shell_provider.dart';
import 'package:celeng_id/features/planner/presentation/planner_hub_page.dart';
import 'package:celeng_id/models/finance_plan.dart';
import 'package:celeng_id/models/savings_goal.dart';
import 'package:celeng_id/screens/profile_page.dart';
import 'package:celeng_id/state/savings_controller.dart';
import 'package:celeng_id/state/savings_notifier.dart';

// ======================================================
// FINPLAN NAVIGATION WIDGET TEST V3
// Compatible with Smart Balance
// ======================================================

class _EmptySavingsRepository extends SavingsRepository {
  @override
  Future<List<SavingsGoal>> getAllGoals({bool includeArchived = true}) async {
    return <SavingsGoal>[];
  }
}

// ======================================================
// HELPER: PLANNER
// ======================================================

Future<void> _pumpPlanner(
  WidgetTester tester, {
  required VoidCallback onOpenBudget,
  required VoidCallback onOpenSavings,
  required VoidCallback onOpenSisaUang,
}) async {
  final savingsController = SavingsController(_EmptySavingsRepository());

  addTearDown(savingsController.dispose);

  await savingsController.loadGoals();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        legacySavingsControllerProvider.overrideWithValue(savingsController),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: const Color(0xFF064E3B),
        ),
        home: Scaffold(
          body: SafeArea(
            child: PlannerHubPage(
              plan: FinancePlan.defaults(),
              onOpenBudget: onOpenBudget,
              onOpenSalary: () {},
              onOpenJobs: () {},
              onOpenSavings: onOpenSavings,
              onOpenSisaUang: onOpenSisaUang,
            ),
          ),
        ),
      ),
    ),
  );

  await tester.pumpAndSettle();
}

// ======================================================
// HELPER: TAP VISIBLE WIDGET
// ======================================================

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  expect(finder, findsOneWidget);

  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();

  await tester.tap(finder);
  await tester.pumpAndSettle();
}

// ======================================================
// MAIN TEST
// ======================================================

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ====================================================
  // TEST 1: ANGGARAN
  // ====================================================

  testWidgets('Menu Anggaran Planner membuka fitur Anggaran', (tester) async {
    var opened = 0;

    await _pumpPlanner(
      tester,
      onOpenBudget: () {
        opened++;
      },
      onOpenSavings: () {},
      onOpenSisaUang: () {},
    );

    expect(find.text('Atur Keuanganmu'), findsOneWidget);

    // Cari menu berdasarkan judul,
    // bukan urutan pertama GridView.

    final budgetMenu = find.descendant(
      of: find.byType(GridView),
      matching: find.text('Anggaran'),
    );

    await tester.scrollUntilVisible(
      budgetMenu,
      200,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 30,
    );

    await tester.pumpAndSettle();

    expect(budgetMenu, findsOneWidget);
    expect(opened, 0);

    await _tapVisible(tester, budgetMenu);

    expect(opened, 1);
  });

  // ====================================================
  // TEST 2: KANTONG TABUNGAN
  // ====================================================

  testWidgets('Tombol Kantong Tabungan memanggil halaman tabungan', (
    tester,
  ) async {
    var opened = 0;

    await _pumpPlanner(
      tester,
      onOpenBudget: () {},
      onOpenSavings: () {
        opened++;
      },
      onOpenSisaUang: () {},
    );

    final savingsButton = find.text('Buka Kantong Tabungan');

    expect(opened, 0);

    await _tapVisible(tester, savingsButton);

    expect(opened, 1);
  });

  // ====================================================
  // TEST 3: SIMULASI SISA UANG
  // ====================================================

  testWidgets('Tombol Uang Sampai Gajian membuka simulator', (tester) async {
    var opened = 0;

    await _pumpPlanner(
      tester,
      onOpenBudget: () {},
      onOpenSavings: () {},
      onOpenSisaUang: () {
        opened++;
      },
    );

    final simulatorButton = find.text('Uang Sampai Gajian');

    expect(opened, 0);

    await _tapVisible(tester, simulatorButton);

    expect(opened, 1);
  });

  // ====================================================
  // TEST 4: PROFIL DAN SETTINGS
  // ====================================================

  testWidgets('Halaman Profil dapat membuka edit profil dan pengaturan', (
    tester,
  ) async {
    var editOpened = 0;
    var settingsOpened = 0;

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: const Color(0xFF064E3B),
        ),
        home: Scaffold(
          body: SafeArea(
            child: FinPlanProfileTab(
              profile: const FinPlanProfile(
                name: 'Filipus',
                occupation: 'IT Coach',
              ),
              onEditProfile: () {
                editOpened++;
              },
              onOpenSettings: () {
                settingsOpened++;
              },
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Profil'), findsOneWidget);

    expect(find.text('Filipus'), findsOneWidget);

    // Buka Settings.

    final settingsButton = find.text('Pengaturan');

    await _tapVisible(tester, settingsButton);

    expect(settingsOpened, 1);

    // Buka Edit Profil.

    final editButton = find.byTooltip('Edit profil');

    await _tapVisible(tester, editButton);

    expect(editOpened, 1);
  });

  // ====================================================
  // TEST 5: NAVIGASI EMPAT TAB
  // ====================================================

  test('Navigasi mendukung empat tab utama FinPlan', () {
    final container = ProviderContainer();

    addTearDown(container.dispose);

    final notifier = container.read(financeShellUiProvider.notifier);

    // Home.

    expect(container.read(financeShellUiProvider).selectedIndex, 0);

    // Planner.

    notifier.selectTab(1);

    expect(container.read(financeShellUiProvider).selectedIndex, 1);

    // Transaksi.

    notifier.selectTab(2);

    expect(container.read(financeShellUiProvider).selectedIndex, 2);

    // Profil.

    notifier.selectTab(3);

    expect(container.read(financeShellUiProvider).selectedIndex, 3);

    // Kembali ke Home.

    notifier.selectTab(0);

    expect(container.read(financeShellUiProvider).selectedIndex, 0);
  });

  // ====================================================
  // TEST 6: VALIDASI INDEX
  // ====================================================

  test('Index navigasi tidak valid tidak mengubah tab', () {
    final container = ProviderContainer();

    addTearDown(container.dispose);

    final notifier = container.read(financeShellUiProvider.notifier);

    notifier.selectTab(2);

    expect(container.read(financeShellUiProvider).selectedIndex, 2);

    // Index negatif.

    notifier.selectTab(-1);

    expect(container.read(financeShellUiProvider).selectedIndex, 2);

    // Index melebihi jumlah tab.

    notifier.selectTab(4);

    expect(container.read(financeShellUiProvider).selectedIndex, 2);

    // Index yang sama.

    notifier.selectTab(2);

    expect(container.read(financeShellUiProvider).selectedIndex, 2);
  });
}
