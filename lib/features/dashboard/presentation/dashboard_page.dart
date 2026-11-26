
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money.dart';
import '../../../models/finance_plan.dart';
import '../../../state/finance_plan_notifier.dart';

import '../../../widgets/transactions_overview_card.dart';
import '../../../widgets/expense_budget_card.dart';
import '../../../widgets/expanse_category_card.dart';
import '../../../widgets/monthly_expense_trend_card.dart';
import '../../../widgets/savings_overview_card.dart';

import 'widgets/allocation_card.dart';

// =====================================================
// FINPLAN - DASHBOARD
// =====================================================
// Home hanya digunakan untuk monitoring keuangan.
// Smart Balance tersedia melalui menu Planner.
// =====================================================

const _darkGreen = Color(0xFF064E3B);
const _green = Color(0xFF059669);
const _muted = Color(0xFF84958C);
const _softGreen = Color(0xFFE9F8F0);

class DashboardPage extends ConsumerWidget {
  const DashboardPage({
    super.key,
    required this.plan,
    required this.onOpenPlanner,
    this.onOpenTransactions,
  });

  final FinancePlan plan;
  final VoidCallback onOpenPlanner;
  final VoidCallback? onOpenTransactions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(financePlanProvider) ?? plan;
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final positive = current.plannedDifference >= 0;
    final openTransactions = onOpenTransactions ?? onOpenPlanner;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
      children: [

        // =============================================
        // 1. WELCOME HEADER
        // =============================================

        Row(
          children: [
            Container(
              width: 47,
              height: 47,
              decoration: BoxDecoration(
                color: isDark ? _darkGreen : _softGreen,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                Icons.waving_hand_rounded,
                color: isDark
                    ? const Color(0xFF6EE7B7)
                    : _darkGreen,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Selamat datang 👋',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    current.name.trim().isEmpty
                        ? 'Keuanganmu'
                        : current.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
            IconButton.filledTonal(
              tooltip: 'Buka Planner',
              onPressed: onOpenPlanner,
              icon: const Icon(Icons.tune_rounded),
            ),
          ],
        ),

        const SizedBox(height: 23),

        // =============================================
        // 2. RENCANA KEUANGAN
        // =============================================

        const _SectionHeader(
          title: 'Rencana Keuangan',
          subtitle: 'Atur pembagian gaji dan kebutuhan bulanan.',
          icon: Icons.calendar_month_outlined,
        ),

        const SizedBox(height: 13),

        // =============================================
        // 3. RENCANA PEMASUKAN BULANAN
        // =============================================

        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isDark
                  ? Colors.white12
                  : const Color(0xFFDCEBE3),
            ),
            boxShadow: [
              if (!isDark)
                const BoxShadow(
                  color: Color(0x08064E3B),
                  blurRadius: 15,
                  offset: Offset(0, 5),
                ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: isDark ? _darkGreen : _softGreen,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      Icons.account_balance_wallet_outlined,
                      color: isDark
                          ? const Color(0xFF6EE7B7)
                          : _darkGreen,
                      size: 23,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Rencana Pemasukan Bulanan',
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Berdasarkan data Planner',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Edit rencana pemasukan',
                    onPressed: onOpenPlanner,
                    icon: Icon(
                      Icons.edit_outlined,
                      color: scheme.primary,
                      size: 21,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  current.totalMonthlyIncome > 0
                      ? rupiah(current.totalMonthlyIncome)
                      : 'Belum ada pemasukan',
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 29,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.7,
                  ),
                ),
              ),

              const SizedBox(height: 18),

              Row(
                children: [
                  Expanded(
                    child: _IncomeDetail(
                      label: 'Gaji utama',
                      amount: current.actualIncome,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _IncomeDetail(
                      label: 'Pemasukan tambahan',
                      amount: current.totalMonthlyIncome -
                          current.actualIncome,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 19),

              Divider(
                color: scheme.outlineVariant,
                height: 1,
              ),

              const SizedBox(height: 16),

              // STATUS RENCANA KEUANGAN

              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: positive
                      ? (isDark
                          ? _darkGreen.withValues(alpha: 0.55)
                          : _softGreen)
                      : scheme.errorContainer,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Row(
                  children: [
                    Icon(
                      positive
                          ? Icons.check_circle_rounded
                          : Icons.info_outline_rounded,
                      color: positive
                          ? (isDark
                              ? const Color(0xFF6EE7B7)
                              : _green)
                          : scheme.onErrorContainer,
                      size: 23,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            positive
                                ? 'Anggaran aman'
                                : 'Perlu penyesuaian',
                            style: TextStyle(
                              color: positive
                                  ? scheme.onSurfaceVariant
                                  : scheme.onErrorContainer,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${positive ? 'Sisa anggaran' : 'Kekurangan'} '
                            '${rupiah(current.plannedDifference.abs())}',
                            style: TextStyle(
                              color: positive
                                  ? scheme.onSurface
                                  : scheme.onErrorContainer,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // =============================================
        // 4. RINGKASAN ANGGARAN
        // =============================================

        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _MetricCard(
                icon: Icons.shopping_bag_outlined,
                label: 'Rencana Kebutuhan',
                amount: current.expenses,
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: _MetricCard(
                icon: Icons.savings_outlined,
                label: 'Rencana Tabungan',
                amount: current.savings,
              ),
            ),
          ],
        ),

        const SizedBox(height: 11),

        // =============================================
        // 5. DANA CADANGAN
        // =============================================

        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 15,
            vertical: 14,
          ),
          decoration: BoxDecoration(
            color: isDark ? scheme.surface : _softGreen,
            borderRadius: BorderRadius.circular(16),
            border: isDark
                ? Border.all(color: Colors.white12)
                : null,
          ),
          child: Row(
            children: [
              const Icon(
                Icons.shield_outlined,
                color: _green,
                size: 21,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Rencana Dana Cadangan',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    rupiah(current.buffer),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 27),

        // =============================================
        // 6. AKTIVITAS KEUANGAN
        // =============================================

        const _SectionHeader(
          title: 'Aktivitas Keuangan',
          subtitle: 'Pantau pemasukan dan pengeluaran aktual.',
          icon: Icons.receipt_long_outlined,
        ),

        const SizedBox(height: 13),

        TransactionsOverviewCard(
          onOpenTransactions: openTransactions,
        ),

        const SizedBox(height: 18),

        // =============================================
        // 7. ANGGARAN VS PENGELUARAN
        // =============================================

        ExpenseBudgetCard(
          plan: current,
          onOpenTransactions: openTransactions,
          onOpenPlanner: onOpenPlanner,
        ),

        const SizedBox(height: 18),

        // =============================================
        // 8. KATEGORI PENGELUARAN
        // =============================================

        ExpenseCategoryCard(
          onOpenTransactions: openTransactions,
        ),

        const SizedBox(height: 18),

        // =============================================
        // 9. TREN PENGELUARAN BULANAN
        // =============================================

        MonthlyExpenseTrendCard(
          onOpenTransactions: openTransactions,
        ),

        const SizedBox(height: 27),

        // =============================================
        // 10. TABUNGAN DAN TUJUAN
        // =============================================

        const _SectionHeader(
          title: 'Tabungan & Tujuan',
          subtitle: 'Pantau perkembangan target keuanganmu.',
          icon: Icons.savings_outlined,
        ),

        const SizedBox(height: 13),

        SavingsOverviewCard(
          onOpenSavings: onOpenPlanner,
          buttonLabel: 'Buka Planner',
        ),

        const SizedBox(height: 12),

        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.swap_horiz_rounded,
                color: scheme.primary,
                size: 21,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Setoran tabungan otomatis mengurangi '
                  'saldo tersedia. Jangan mencatat setoran '
                  'yang sama sebagai transaksi pengeluaran '
                  'agar saldo tidak berkurang dua kali.',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 27),

        // =============================================
        // 11. GRAFIK ALOKASI GAJI
        // =============================================

        const _SectionHeader(
          title: 'Alokasi Gaji',
          subtitle: 'Lihat pembagian rencana keuanganmu.',
          icon: Icons.pie_chart_outline_rounded,
        ),

        const SizedBox(height: 13),

        AllocationCard(plan: current),

        const SizedBox(height: 20),

        // =============================================
        // 12. TOMBOL ATUR ANGGARAN
        // =============================================

        FilledButton.icon(
          onPressed: onOpenPlanner,
          style: FilledButton.styleFrom(
            backgroundColor: _darkGreen,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(54),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
            ),
          ),
          icon: const Icon(Icons.edit_calendar_outlined),
          label: const Text(
            'Atur Anggaran',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),

        const SizedBox(height: 16),

        // =============================================
        // 13. INFORMASI DASHBOARD
        // =============================================

        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.info_outline_rounded,
              color: scheme.onSurfaceVariant,
              size: 15,
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                'Dashboard menampilkan ringkasan keuanganmu. '
                'Buka Planner untuk mengatur anggaran '
                'dan tujuan keuangan.',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 10,
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// =====================================================
// SECTION HEADER COMPONENT
// =====================================================

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 41,
          height: 41,
          decoration: BoxDecoration(
            color: isDark ? _darkGreen : _softGreen,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(
            icon,
            size: 22,
            color: isDark
                ? const Color(0xFF6EE7B7)
                : _darkGreen,
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 11,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// =====================================================
// INCOME DETAIL COMPONENT
// =====================================================

class _IncomeDetail extends StatelessWidget {
  const _IncomeDetail({
    required this.label,
    required this.amount,
  });

  final String label;
  final int amount;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 7),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            rupiah(amount),
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

// =====================================================
// METRIC CARD COMPONENT
// =====================================================

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.label,
    required this.amount,
  });

  final IconData icon;
  final String label;
  final int amount;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: isDark
              ? Colors.white12
              : const Color(0xFFE5EFE8),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: isDark ? _darkGreen : _softGreen,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: isDark
                  ? const Color(0xFF6EE7B7)
                  : _darkGreen,
              size: 21,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            label,
            style: TextStyle(
              color: isDark
                  ? scheme.onSurfaceVariant
                  : _muted,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              rupiah(amount),
              style: TextStyle(
                color: scheme.onSurface,
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
