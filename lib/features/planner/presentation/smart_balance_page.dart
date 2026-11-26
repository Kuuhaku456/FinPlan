
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../state/finance_plan_notifier.dart';
import '../../dashboard/presentation/widgets/smart_balance_card.dart';

class SmartBalancePage extends ConsumerWidget {
  const SmartBalancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final plan = ref.watch(financePlanProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Smart Balance',
          style: TextStyle(
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: 700,
            ),
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                Text(
                  'Kelola saldo aktualmu',
                  style: theme.textTheme.headlineSmall
                      ?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  'Pantau sisa uang berdasarkan '
                  'gaji, transaksi, dan aktivitas '
                  'kantong tabungan.',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),

                const SizedBox(height: 22),

                SmartBalanceCard(
                  suggestedSalary:
                      plan?.actualIncome ?? 0,
                ),

                const SizedBox(height: 24),

                Text(
                  'Cara Kerja Smart Balance',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),

                const SizedBox(height: 12),

                const _BalanceGuide(
                  icon: Icons.payments_outlined,
                  title: 'Catat gaji diterima',
                  description:
                      'Gaji akan disimpan sebagai '
                      'transaksi pemasukan.',
                  positive: true,
                ),

                const _BalanceGuide(
                  icon: Icons.shopping_bag_outlined,
                  title: 'Catat pengeluaran',
                  description:
                      'Setiap pengeluaran mengurangi '
                      'saldo tersedia.',
                ),

                const _BalanceGuide(
                  icon: Icons.savings_outlined,
                  title: 'Setor kantong tabungan',
                  description:
                      'Uang yang ditabung otomatis '
                      'mengurangi saldo tersedia.',
                ),

                const _BalanceGuide(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Tarik tabungan',
                  description:
                      'Penarikan tabungan menambah '
                      'saldo tersedia kembali.',
                  positive: true,
                ),

                const SizedBox(height: 18),

                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius:
                        BorderRadius.circular(18),
                  ),
                  child: Row(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        color: scheme.onPrimaryContainer,
                      ),

                      const SizedBox(width: 12),

                      Expanded(
                        child: Text(
                          'Smart Balance menghitung '
                          'aktivitas bulan berjalan. '
                          'Jangan mencatat setoran tabungan '
                          'sebagai pengeluaran lagi agar '
                          'saldo tidak berkurang dua kali.',
                          style: TextStyle(
                            color:
                                scheme.onPrimaryContainer,
                            height: 1.5,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BalanceGuide extends StatelessWidget {
  const _BalanceGuide({
    required this.icon,
    required this.title,
    required this.description,
    this.positive = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool positive;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius:
                    BorderRadius.circular(14),
              ),
              child: Icon(
                icon,
                color: scheme.onPrimaryContainer,
              ),
            ),

            const SizedBox(width: 13),

            Expanded(
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                    ),
                  ),

                  const SizedBox(height: 5),

                  Text(
                    description,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),

            Icon(
              positive
                  ? Icons.add_circle_outline
                  : Icons.remove_circle_outline,
              color: positive
                  ? scheme.primary
                  : scheme.error,
            ),
          ],
        ),
      ),
    );
  }
}