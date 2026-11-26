import 'dart:io';

// =====================================================
// FINPLAN - FLUTTER ANALYZE FIX V1
// =====================================================
//
// Memperbaiki temuan:
//
// 1. FinanceShell:
//    - Hapus argumen controller dari TransactionsPage.
//    - Hapus variabel legacy lokal jika tidak dipakai.
//    - Perbaiki unnecessary_underscores.
//
// 2. Transaction Import:
//    - Hapus import dart:typed_data yang tidak dipakai.
//
// 3. Transactions Page:
//    - Hapus _darkGreen jika benar-benar tidak dipakai.
//
// 4. Integrity Audit:
//    - Ganti print() dengan stdout.writeln().
//
// 5. Transaction Bridge Test:
//    - Hapus import FinanceTransaction yang tidak dipakai.
//
// KEAMANAN:
// - Tidak mengubah database.
// - Tidak mengubah repository.
// - Tidak menghapus provider legacy.
// - Tidak mengubah applicationId.
// - Membuat backup sebelum menyimpan.
//
// =====================================================

class SourceChange {
  const SourceChange({
    required this.path,
    required this.original,
    required this.updated,
  });

  final String path;
  final String original;
  final String updated;
}

// =====================================================
// READ SOURCE
// =====================================================

String _read(String path) {
  final file = File(path);

  if (!file.existsSync()) {
    throw StateError('File tidak ditemukan: $path');
  }

  return file.readAsStringSync().replaceAll('\r\n', '\n');
}

// =====================================================
// FIND MATCHING PARENTHESIS
// =====================================================

int _findClosingParenthesis(String source, int openIndex) {
  var depth = 0;
  String? quote;
  var escaped = false;

  for (var i = openIndex; i < source.length; i++) {
    final char = source[i];

    if (quote != null) {
      if (escaped) {
        escaped = false;
      } else if (char == '\\') {
        escaped = true;
      } else if (char == quote) {
        quote = null;
      }

      continue;
    }

    if (char == "'" || char == '"') {
      quote = char;
      continue;
    }

    if (char == '(') {
      depth++;
    } else if (char == ')') {
      depth--;

      if (depth == 0) {
        return i;
      }
    }
  }

  throw StateError('Tanda kurung pemanggilan widget tidak lengkap.');
}

// =====================================================
// SPLIT TOP LEVEL ARGUMENTS
// =====================================================

List<String> _splitArguments(String source) {
  final arguments = <String>[];

  var parentheses = 0;
  var braces = 0;
  var brackets = 0;

  var start = 0;

  String? quote;
  var escaped = false;

  for (var i = 0; i < source.length; i++) {
    final char = source[i];

    if (quote != null) {
      if (escaped) {
        escaped = false;
      } else if (char == '\\') {
        escaped = true;
      } else if (char == quote) {
        quote = null;
      }

      continue;
    }

    if (char == "'" || char == '"') {
      quote = char;
      continue;
    }

    if (char == '(') parentheses++;
    if (char == ')') parentheses--;

    if (char == '{') braces++;
    if (char == '}') braces--;

    if (char == '[') brackets++;
    if (char == ']') brackets--;

    if (char == ',' && parentheses == 0 && braces == 0 && brackets == 0) {
      arguments.add(source.substring(start, i).trim());

      start = i + 1;
    }
  }

  arguments.add(source.substring(start).trim());

  return arguments.where((item) => item.isNotEmpty).toList();
}

// =====================================================
// FIX FINANCE SHELL
// =====================================================

String _fixFinanceShell(String source) {
  var result = source;

  // ===================================================
  // REMOVE CONTROLLER PARAMETER
  // ===================================================

  final callPattern = RegExp(r'\bTransactionsPage\s*\(');

  final matches = callPattern.allMatches(result).toList().reversed;

  var fixedCalls = 0;

  for (final match in matches) {
    final openIndex = match.end - 1;

    final closeIndex = _findClosingParenthesis(result, openIndex);

    final argumentText = result.substring(openIndex + 1, closeIndex);

    final arguments = _splitArguments(argumentText);

    final remaining = <String>[];
    var foundController = false;

    for (final argument in arguments) {
      if (RegExp(r'^controller\s*:').hasMatch(argument)) {
        foundController = true;
      } else {
        remaining.add(argument);
      }
    }

    if (!foundController) {
      continue;
    }

    final prefix = result.substring(0, match.start);

    final suffix = result.substring(closeIndex + 1);

    final alreadyConst = RegExp(r'\bconst\s+$').hasMatch(prefix);

    String replacement;

    if (remaining.isEmpty) {
      replacement = alreadyConst
          ? 'TransactionsPage()'
          : 'const TransactionsPage()';
    } else {
      replacement =
          'TransactionsPage('
          '${remaining.join(', ')}'
          ')';
    }

    result = prefix + replacement + suffix;

    fixedCalls++;
  }

  // ===================================================
  // REMOVE UNUSED LEGACY LOCAL VARIABLE
  // ===================================================

  final legacyVariablePattern = RegExp(
    r'\bfinal\s+legacyTransactionController\s*'
    r'=\s*ref\s*\.\s*read\s*\(\s*'
    r'legacyTransactionControllerProvider\s*,?'
    r'\s*\)\s*;',
  );

  final references = RegExp(r'\blegacyTransactionController\b')
      .allMatches(result)
      .length;

  if (references == 1 && legacyVariablePattern.hasMatch(result)) {
    result = result.replaceFirst(legacyVariablePattern, '');
  }

  // ===================================================
  // FIX UNNECESSARY UNDERSCORES
  // ===================================================

  result = result.replaceAll(
    RegExp(r'error\s*:\s*\(\s*_\s*,\s*__\s*\)'),
    'error: (_, _)',
  );

  stdout.writeln(
    'FinanceShell: $fixedCalls pemanggilan '
    'TransactionsPage diperbaiki.',
  );

  return result;
}

// =====================================================
// FIX TRANSACTION IMPORT
// =====================================================

String _fixTransactionImport(String source) {
  return source.replaceAll(
    RegExp(r"^import 'dart:typed_data';[ \t]*\n", multiLine: true),
    '',
  );
}

// =====================================================
// FIX UNUSED COLOR
// =====================================================

String _fixTransactionsPage(String source) {
  final references = RegExp(r'\b_darkGreen\b').allMatches(source).length;

  // Hapus hanya jika satu-satunya referensi
  // merupakan deklarasi field itu sendiri.

  if (references != 1) {
    return source;
  }

  final fieldPattern = RegExp(
    r'^[ \t]*static[ \t]+const[ \t]+Color'
    r'[ \t]+_darkGreen[ \t]*='
    r'[^;\n]+;[ \t]*\n',
    multiLine: true,
  );

  return source.replaceFirst(fieldPattern, '');
}

// =====================================================
// FIX INTEGRITY AUDIT PRINT WARNINGS
// =====================================================

String _fixIntegrityAudit(String source) {
  // Audit CLI memang menulis hasil ke terminal.
  // stdout.writeln digunakan agar tidak
  // memunculkan lint avoid_print.

  return source.replaceAllMapped(
    RegExp(r'^([ \t]*)print[ \t]*\(', multiLine: true),
    (match) {
      final indentation = match.group(1) ?? '';

      return '${indentation}stdout.writeln(';
    },
  );
}

// =====================================================
// FIX UNUSED TEST IMPORT
// =====================================================

String _fixTransactionTest(String source) {
  const importLine =
      "import 'package:celeng_id/models/"
      "finance_transaction.dart';\n";

  final withoutImport = source.replaceFirst(importLine, '');

  // Jika FinanceTransaction masih digunakan
  // oleh test, jangan hapus import.

  if (RegExp(r'\bFinanceTransaction\b').hasMatch(withoutImport)) {
    return source;
  }

  return withoutImport;
}

// =====================================================
// STAGE FILE CHANGE
// =====================================================

void _stageChange({
  required String path,
  required String Function(String) transform,
  required List<SourceChange> changes,
}) {
  final file = File(path);

  if (!file.existsSync()) {
    stdout.writeln('[SKIP] File tidak ditemukan: $path');

    return;
  }

  final original = _read(path);

  final updated = transform(original);

  if (original == updated) {
    stdout.writeln('[SKIP] Tidak ada perubahan: $path');

    return;
  }

  changes.add(SourceChange(path: path, original: original, updated: updated));

  stdout.writeln('[READY] $path');
}

// =====================================================
// MAIN
// =====================================================

void main() {
  stdout.writeln('');
  stdout.writeln('========================================');
  stdout.writeln(' FINPLAN - FLUTTER ANALYZE FIX V1');
  stdout.writeln('========================================');

  if (!File('pubspec.yaml').existsSync()) {
    stderr.writeln('ERROR: Jalankan dari folder utama FinPlan.');

    exitCode = 1;
    return;
  }

  final changes = <SourceChange>[];

  try {
    // =================================================
    // STAGE 1: FINANCE SHELL
    // =================================================

    _stageChange(
      path:
          'lib/features/dashboard/presentation/'
          'finance_shell.dart',
      transform: _fixFinanceShell,
      changes: changes,
    );

    // =================================================
    // STAGE 2: TRANSACTION IMPORT
    // =================================================

    _stageChange(
      path:
          'lib/features/settings/presentation/'
          'widgets/transaction_import_card.dart',
      transform: _fixTransactionImport,
      changes: changes,
    );

    // =================================================
    // STAGE 3: TRANSACTIONS PAGE
    // =================================================

    _stageChange(
      path: 'lib/screens/transactions_page.dart',
      transform: _fixTransactionsPage,
      changes: changes,
    );

    // =================================================
    // STAGE 4: INTEGRITY AUDIT
    // =================================================

    _stageChange(
      path: 'lib/tool/finplan_integrity_audit.dart',
      transform: _fixIntegrityAudit,
      changes: changes,
    );

    // =================================================
    // STAGE 5: TEST IMPORT
    // =================================================

    _stageChange(
      path: 'test/transaction_v2_bridge_test.dart',
      transform: _fixTransactionTest,
      changes: changes,
    );

    if (changes.isEmpty) {
      stdout.writeln('');
      stdout.writeln('Tidak ada perubahan yang diperlukan.');
      return;
    }

    // =================================================
    // CREATE BACKUP
    // =================================================

    final backupDirectory = Directory('.git').existsSync()
        ? Directory(
            '.git/finplan_backups/'
            'flutter_analyze_fix_v1',
          )
        : Directory.systemTemp.createTempSync('finplan_analyze_fix_');

    backupDirectory.createSync(recursive: true);

    for (final change in changes) {
      final backupName = change.path.replaceAll('/', '__');

      final backupPath =
          '${backupDirectory.path}'
          '${Platform.pathSeparator}'
          '$backupName';

      File(backupPath).writeAsStringSync(change.original);
    }

    // =================================================
    // WRITE MODIFIED FILES
    // =================================================

    final written = <SourceChange>[];

    try {
      for (final change in changes) {
        final originalOnDisk = File(change.path).readAsStringSync();

        final output = originalOnDisk.contains('\r\n')
            ? change.updated.replaceAll('\n', '\r\n')
            : change.updated;

        File(change.path).writeAsStringSync(output);

        written.add(change);

        stdout.writeln('[UPDATED] ${change.path}');
      }
    } catch (error) {
      // Jika penulisan gagal, pulihkan file
      // yang sebelumnya sudah ditulis.

      for (final change in written) {
        File(change.path).writeAsStringSync(change.original);
      }

      rethrow;
    }

    // =================================================
    // RESULT
    // =================================================

    stdout.writeln('');
    stdout.writeln('========================================');
    stdout.writeln(' FINPLAN FIX COMPLETED');
    stdout.writeln('========================================');

    stdout.writeln('File diperbarui: ${changes.length}');

    stdout.writeln('Backup: ${backupDirectory.path}');

    stdout.writeln('');
    stdout.writeln('Selanjutnya jalankan:');
    stdout.writeln(
      'dart format lib/features lib/screens '
      'lib/tool/finplan_integrity_audit.dart',
    );
    stdout.writeln('flutter analyze');
    stdout.writeln('flutter test');
  } catch (error, stackTrace) {
    stderr.writeln('');
    stderr.writeln('PERBAIKAN GAGAL: $error');
    stderr.writeln(stackTrace);

    exitCode = 1;
  }
}
