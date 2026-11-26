import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money.dart';
import '../../../../data/transaction_repository.dart';
import '../../../../models/finance_transaction.dart';
import '../../../../models/savings_goal.dart';
import '../../../../state/transaction_notifier.dart';
import '../../../../state/savings_notifier.dart';

// =====================================================
// FINPLAN - SMART BALANCE
// =====================================================

const _darkGreen = Color(0xFF064E3B);
const _lightGreen = Color(0xFFA7F3D0);

// =====================================================
// MONTHLY CASH FLOW MODEL
// =====================================================

class SmartBalanceTransactions {
  const SmartBalanceTransactions({
    required this.salary,
    required this.totalIncome,
    required this.totalExpense,
  });

  final int salary;
  final int totalIncome;
  final int totalExpense;

  int get otherIncome => totalIncome - salary;
}

class SmartBalanceSavings {
  const SmartBalanceSavings({
    required this.deposits,
    required this.withdrawals,
  });

  final int deposits;
  final int withdrawals;

  int get netSavings => deposits - withdrawals;
}

class SmartBalanceSummary {
  const SmartBalanceSummary({
    required this.transactions,
    required this.savings,
  });

  final SmartBalanceTransactions transactions;
  final SmartBalanceSavings savings;

  int get availableBalance =>
      transactions.totalIncome -
      transactions.totalExpense -
      savings.deposits +
      savings.withdrawals;

  double get remainingProgress {
    if (transactions.totalIncome <= 0) {
      return 0;
    }

    return (availableBalance / transactions.totalIncome)
        .clamp(0.0, 1.0)
        .toDouble();
  }
}

// =====================================================
// CALCULATE SAVINGS MOVEMENTS
// =====================================================

SmartBalanceSavings calculateSmartBalanceSavings({
  required List<SavingsGoal> goals,
  required DateTime month,
}) {
  var deposits = 0;
  var withdrawals = 0;

  bool inMonth(DateTime date) {
    final localDate = date.toLocal();

    return localDate.year == month.year && localDate.month == month.month;
  }

  // Termasuk kantong yang sudah diarsipkan.
  // Arsip tidak berarti uang ditarik.

  for (final goal in goals) {
    var movementTotal = 0;

    for (final movement in goal.movements) {
      movementTotal += movement.signedAmount;

      if (!inMonth(movement.date)) {
        continue;
      }

      if (movement.type == SavingsMovementType.deposit) {
        deposits += movement.amount;
      } else {
        withdrawals += movement.amount;
      }
    }

    // Saldo awal saat membuat kantong pada model
    // lama belum dicatat sebagai SavingsMovement.
    //
    // Hitung saldo awal agar tetap masuk
    // perhitungan pada bulan pembuatan kantong.

    final initialAmount = goal.savedAmount - movementTotal;

    if (initialAmount > 0 && inMonth(goal.createdAt)) {
      deposits += initialAmount;
    }
  }

  return SmartBalanceSavings(deposits: deposits, withdrawals: withdrawals);
}

// =====================================================
// TRANSACTION REPOSITORY PROVIDER
// =====================================================

final smartBalanceRepositoryProvider = Provider<TransactionRepository>((ref) {
  return TransactionRepository();
});

// =====================================================
// MONTHLY TRANSACTIONS PROVIDER
// =====================================================

final smartBalanceTransactionsProvider = FutureProvider.autoDispose
    .family<SmartBalanceTransactions, DateTime>((ref, month) async {
      // Perubahan transaksi akan memicu
      // pembacaan ulang ringkasan dari SQLite.

      ref.watch(transactionStateProvider);

      final repository = ref.watch(smartBalanceRepositoryProvider);

      final firstDay = DateTime(month.year, month.month, 1);

      final lastDay = DateTime(month.year, month.month + 1, 0);

      final summary = await repository.getMonthlySummary(
        year: month.year,
        month: month.month,
      );

      // Hitung gaji dari semua transaksi pemasukan
      // dengan deskripsi "Gaji".
      //
      // Dibaca per batch agar tidak bergantung
      // pada pagination halaman Transaksi.

      const pageSize = 500;

      var offset = 0;
      var salary = 0;

      while (true) {
        final transactions = await repository.getTransactions(
          startDate: firstDay,
          endDate: lastDay,
          type: TransactionType.income,
          limit: pageSize,
          offset: offset,
        );

        for (final transaction in transactions) {
          if (transaction.description.trim().toLowerCase() == 'gaji') {
            salary += transaction.amount;
          }
        }

        if (transactions.length < pageSize) {
          break;
        }

        offset += transactions.length;
      }

      return SmartBalanceTransactions(
        salary: salary,
        totalIncome: summary.totalIncome,
        totalExpense: summary.totalExpense,
      );
    });

// =====================================================
// SALARY INPUT RESULT
// =====================================================

class _SalaryInput {
  const _SalaryInput({
    required this.amount,
    required this.accountType,
    required this.accountName,
  });

  final int amount;
  final AccountType accountType;
  final String accountName;
}

// =====================================================
// SMART BALANCE CARD
// =====================================================

class SmartBalanceCard extends ConsumerStatefulWidget {
  const SmartBalanceCard({super.key, this.suggestedSalary = 0});

  final int suggestedSalary;

  @override
  ConsumerState<SmartBalanceCard> createState() {
    return _SmartBalanceCardState();
  }
}

class _SmartBalanceCardState extends ConsumerState<SmartBalanceCard> {
  bool _isAddingSalary = false;

  static const _months = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  DateTime get _currentMonth {
    final now = DateTime.now();

    return DateTime(now.year, now.month, 1);
  }

  // ===================================================
  // ADD ACTUAL SALARY
  // ===================================================

  Future<void> _addSalary() async {
    if (_isAddingSalary) return;

    setState(() {
      _isAddingSalary = true;
    });

    try {
      final result = await showDialog<_SalaryInput>(
        context: context,
        builder: (context) {
          return _SalaryInputDialog(suggestedSalary: widget.suggestedSalary);
        },
      );

      if (!mounted || result == null) {
        return;
      }

      final transaction = FinanceTransaction(
        date: DateTime.now(),
        amount: result.amount,
        type: TransactionType.income,
        accountType: result.accountType,
        accountName: result.accountName,
        description: 'Gaji',
      );

      // Gaji disimpan sebagai transaksi pemasukan.
      // Tidak membuat penyimpanan gaji terpisah.

      await ref
          .read(transactionStateProvider.notifier)
          .addTransaction(transaction);

      if (!mounted) return;

      ref.invalidate(smartBalanceTransactionsProvider(_currentMonth));

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Gaji ${rupiah(result.amount)} '
            'berhasil dicatat.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Gaji belum dapat dipastikan tersimpan. '
            'Periksa halaman Transaksi sebelum '
            'mencoba kembali.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isAddingSalary = false;
        });
      }
    }
  }

  // ===================================================
  // REFRESH BALANCE
  // ===================================================

  Future<void> _refresh() async {
    ref.invalidate(smartBalanceTransactionsProvider(_currentMonth));

    try {
      await ref.read(savingsStateProvider.notifier).loadGoals();
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal memperbarui data tabungan.')),
      );
    }
  }

  // ===================================================
  // SUMMARY ITEM
  // ===================================================

  Widget _metric({
    required String label,
    required int amount,
    required IconData icon,
    Color color = Colors.white,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: _lightGreen),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                style: const TextStyle(fontSize: 11, color: _lightGreen),
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            rupiah(amount),
            style: TextStyle(
              color: color,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }

  // ===================================================
  // BALANCE CONTENT
  // ===================================================

  Widget _buildBalance(SmartBalanceSummary summary) {
    final transactions = summary.transactions;
    final savings = summary.savings;

    final isNegative = summary.availableBalance < 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Saldo tersedia bulan ini',
          style: TextStyle(color: _lightGreen, fontSize: 13),
        ),

        const SizedBox(height: 8),

        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            rupiah(summary.availableBalance),
            style: TextStyle(
              color: isNegative ? const Color(0xFFFCA5A5) : Colors.white,
              fontSize: 34,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.8,
            ),
          ),
        ),

        const SizedBox(height: 14),

        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: LinearProgressIndicator(
            value: summary.remainingProgress,
            minHeight: 8,
            backgroundColor: Colors.white24,
            valueColor: AlwaysStoppedAnimation<Color>(
              isNegative ? const Color(0xFFF87171) : const Color(0xFF6EE7B7),
            ),
          ),
        ),

        const SizedBox(height: 9),

        Text(
          isNegative
              ? 'Saldo tercatat bulan ini minus.'
              : '${(summary.remainingProgress * 100).toStringAsFixed(0)}%'
                    ' pemasukan masih tersedia',
          style: const TextStyle(color: _lightGreen, fontSize: 11),
        ),

        const SizedBox(height: 23),

        const Divider(color: Colors.white24, height: 1),

        const SizedBox(height: 20),

        Row(
          children: [
            Expanded(
              child: _metric(
                label: 'Gaji diterima',
                amount: transactions.salary,
                icon: Icons.payments_outlined,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _metric(
                label: 'Pemasukan lainnya',
                amount: transactions.otherIncome,
                icon: Icons.arrow_downward_rounded,
              ),
            ),
          ],
        ),

        const SizedBox(height: 20),

        Row(
          children: [
            Expanded(
              child: _metric(
                label: 'Pengeluaran',
                amount: transactions.totalExpense,
                icon: Icons.arrow_upward_rounded,
                color: const Color(0xFFFECACA),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _metric(
                label: 'Masuk tabungan',
                amount: savings.deposits,
                icon: Icons.savings_outlined,
              ),
            ),
          ],
        ),

        const SizedBox(height: 20),

        _metric(
          label: 'Penarikan tabungan',
          amount: savings.withdrawals,
          icon: Icons.account_balance_wallet_outlined,
        ),

        const SizedBox(height: 20),

        if (isNegative)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha: 0.20),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Text(
              'Pengeluaran dan setoran tabungan '
              'melebihi pemasukan tercatat '
              'bulan ini.',
              style: TextStyle(color: Color(0xFFFECACA), fontSize: 12),
            ),
          ),

        if (isNegative) const SizedBox(height: 12),
      ],
    );
  }

  Widget _loading() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 28),
      child: Center(
        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
      ),
    );
  }

  Widget _unavailable(String message) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message, style: const TextStyle(color: Colors.white)),
        TextButton.icon(
          onPressed: _refresh,
          icon: const Icon(Icons.refresh_rounded, color: _lightGreen),
          label: const Text('Coba lagi', style: TextStyle(color: _lightGreen)),
        ),
      ],
    );
  }

  // ===================================================
  // BUILD
  // ===================================================

  @override
  Widget build(BuildContext context) {
    final month = _currentMonth;

    final transactionData = ref.watch(smartBalanceTransactionsProvider(month));

    final savingsState = ref.watch(savingsStateProvider);

    final transactionState = ref.watch(transactionStateProvider);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_darkGreen, Color(0xFF047857)],
        ),
        borderRadius: BorderRadius.circular(25),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22064E3B),
            blurRadius: 18,
            offset: Offset(0, 7),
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
                  color: Colors.white12,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.account_balance_wallet_rounded,
                  color: Colors.white,
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Smart Balance',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${_months[month.month - 1]} '
                      '${month.year}',
                      style: const TextStyle(color: _lightGreen, fontSize: 11),
                    ),
                  ],
                ),
              ),

              IconButton(
                tooltip: 'Perbarui saldo',
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded, color: Colors.white),
              ),
            ],
          ),

          const SizedBox(height: 23),

          transactionData.when(
            skipLoadingOnReload: false,
            skipLoadingOnRefresh: false,
            loading: _loading,
            error: (_, _) => _unavailable('Data transaksi belum dapat dimuat.'),
            data: (transactions) {
              if (!savingsState.hasLoaded) {
                if (savingsState.isLoading) {
                  return _loading();
                }

                return _unavailable(
                  'Data kantong tabungan '
                  'belum tersedia.',
                );
              }

              final savings = calculateSmartBalanceSavings(
                goals: savingsState.allGoals,
                month: month,
              );

              return _buildBalance(
                SmartBalanceSummary(
                  transactions: transactions,
                  savings: savings,
                ),
              );
            },
          ),

          const SizedBox(height: 12),

          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _isAddingSalary || transactionState.isSaving
                  ? null
                  : _addSalary,
              icon: _isAddingSalary
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_circle_outline_rounded),
              label: Text(
                _isAddingSalary ? 'Memproses...' : 'Catat Gaji Diterima',
              ),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: _darkGreen,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),

          const SizedBox(height: 12),

          const Text(
            'Berdasarkan transaksi dan aktivitas '
            'kantong tabungan bulan ini, '
            'bukan rencana anggaran.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _lightGreen, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

// =====================================================
// SALARY INPUT DIALOG
// =====================================================

class _SalaryInputDialog extends StatefulWidget {
  const _SalaryInputDialog({required this.suggestedSalary});

  final int suggestedSalary;

  @override
  State<_SalaryInputDialog> createState() {
    return _SalaryInputDialogState();
  }
}

class _SalaryInputDialogState extends State<_SalaryInputDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _amountController;

  final _accountController = TextEditingController();

  AccountType _accountType = AccountType.bank;

  @override
  void initState() {
    super.initState();

    _amountController = TextEditingController(
      text: widget.suggestedSalary > 0 ? '${widget.suggestedSalary}' : '',
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _accountController.dispose();

    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final amount = parseRupiah(_amountController.text);

    final accountName = _accountType == AccountType.cash
        ? 'Tunai'
        : _accountController.text.trim();

    Navigator.of(context).pop(
      _SalaryInput(
        amount: amount,
        accountType: _accountType,
        accountName: accountName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: const Icon(Icons.payments_rounded, size: 35),
      title: const Text('Catat Gaji Diterima'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Masukkan gaji yang benar-benar '
                'sudah kamu terima hari ini.',
              ),

              const SizedBox(height: 20),

              TextFormField(
                controller: _amountController,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(12),
                ],
                decoration: const InputDecoration(
                  labelText: 'Nominal gaji',
                  prefixText: 'Rp ',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (parseRupiah(value ?? '') <= 0) {
                    return 'Nominal harus lebih dari Rp0.';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 15),

              DropdownButtonFormField<AccountType>(
                initialValue: _accountType,
                decoration: const InputDecoration(
                  labelText: 'Jenis akun',
                  border: OutlineInputBorder(),
                ),
                items: AccountType.values.map((type) {
                  return DropdownMenuItem(value: type, child: Text(type.label));
                }).toList(),
                onChanged: (value) {
                  if (value == null) return;

                  setState(() {
                    _accountType = value;
                    _accountController.clear();
                  });
                },
              ),

              if (_accountType != AccountType.cash) ...[
                const SizedBox(height: 15),

                TextFormField(
                  controller: _accountController,
                  decoration: const InputDecoration(
                    labelText: 'Nama akun',
                    hintText: 'Contoh: BCA',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Masukkan nama akun.';
                    }

                    return null;
                  },
                ),
              ],

              const SizedBox(height: 17),

              const Text(
                'Gaji akan dicatat sebagai pemasukan '
                'di halaman Transaksi. Jangan catat '
                'gaji yang sama dua kali.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: const Text('Batal'),
        ),

        FilledButton(onPressed: _submit, child: const Text('Simpan Gaji')),
      ],
    );
  }
}
