import 'dart:io';

// =====================================================
// FINPLAN INTEGRITY AUDIT V4
// =====================================================
//
// Pemeriksaan:
// 1. Struktur project
// 2. Constructor dan pemanggilan halaman
// 3. ProviderScope
// 4. Legacy controller providers
// 5. Riverpod providers dan bridge
// 6. Kompatibilitas FilePicker
// 7. Integrasi Dashboard
//
// READ ONLY:
// Tidak mengubah source code, SQLite, atau signing.
//
// Jalankan dari folder utama FinPlan:
// dart lib/tool/finplan_integrity_audit.dart
//
// =====================================================

class AuditFinding {
  const AuditFinding(this.level, this.message);

  final String level;
  final String message;

  @override
  String toString() {
    return '[$level] $message';
  }
}

class FinPlanAuditor {
  final List<AuditFinding> _findings = [];

  final Map<String, String?> _cache = {};

  // ===================================================
  // REPORT HELPERS
  // ===================================================

  void _report(String level, String message) {
    _findings.add(AuditFinding(level, message));
  }

  void _pass(String message) {
    _report('PASS', message);
  }

  void _warn(String message) {
    _report('WARN', message);
  }

  void _error(String message) {
    _report('ERROR', message);
  }

  void _info(String message) {
    _report('INFO', message);
  }

  // ===================================================
  // READ SOURCE
  // ===================================================

  String? _read(String path) {
    if (_cache.containsKey(path)) {
      return _cache[path];
    }

    final file = File(path);

    if (!file.existsSync()) {
      _error('File tidak ditemukan: $path');
      _cache[path] = null;
      return null;
    }

    try {
      final content = file.readAsStringSync();

      if (content.trim().isEmpty) {
        _error('File kosong: $path');
        _cache[path] = null;
        return null;
      }

      _cache[path] = content;
      return content;
    } catch (error) {
      _error('Gagal membaca $path: $error');
      _cache[path] = null;
      return null;
    }
  }

  // ===================================================
  // MASK COMMENTS AND STRING LITERALS
  // ===================================================

  // Perbaikan penting V4.
  //
  // Komentar:
  //   // Jangan gunakan FilePicker.platform
  //
  // dan string:
  //   'FilePicker.platform.pickFiles()'
  //
  // tidak boleh dianggap sebagai pemanggilan API.
  //
  // Fungsi ini mengganti karakter di dalam komentar
  // dan literal string dengan spasi.
  //
  // Karakter newline tetap dipertahankan.

  String _codeOnly(String source) {
    final output = StringBuffer();

    var index = 0;

    void mask(String value) {
      for (var j = 0; j < value.length; j++) {
        output.write(value[j] == '\n' ? '\n' : ' ');
      }
    }

    while (index < source.length) {
      final char = source[index];

      final next = index + 1 < source.length ? source[index + 1] : '';

      // -----------------------------------------------
      // SINGLE LINE COMMENTS
      // -----------------------------------------------

      if (char == '/' && next == '/') {
        final start = index;

        index += 2;

        while (index < source.length && source[index] != '\n') {
          index++;
        }

        mask(source.substring(start, index));

        continue;
      }

      // -----------------------------------------------
      // BLOCK COMMENTS
      // -----------------------------------------------

      if (char == '/' && next == '*') {
        final start = index;

        index += 2;

        while (index < source.length &&
            !(source[index] == '*' &&
                index + 1 < source.length &&
                source[index + 1] == '/')) {
          index++;
        }

        if (index < source.length) {
          index += 2;
        }

        mask(source.substring(start, index));

        continue;
      }

      // -----------------------------------------------
      // STRING LITERALS
      // -----------------------------------------------

      if (char == "'" || char == '"') {
        final quote = char;

        final tripleQuote = '$quote$quote$quote';

        final delimiter = source.startsWith(tripleQuote, index)
            ? tripleQuote
            : quote;

        final start = index;

        index += delimiter.length;

        while (index < source.length) {
          if (source[index] == '\\' && index + 1 < source.length) {
            index += 2;
            continue;
          }

          if (source.startsWith(delimiter, index)) {
            index += delimiter.length;
            break;
          }

          index++;
        }

        mask(source.substring(start, index));

        continue;
      }

      // -----------------------------------------------
      // NORMAL SOURCE CODE
      // -----------------------------------------------

      output.write(char);

      index++;
    }

    return output.toString();
  }

  // ===================================================
  // READ CONSTRUCTOR / WIDGET CALL
  // ===================================================

  String? _arguments(String source, String widgetName) {
    final code = _codeOnly(source);

    final pattern = RegExp('\\b${RegExp.escape(widgetName)}\\s*\\(');

    final match = pattern.firstMatch(code);

    if (match == null) {
      return null;
    }

    final start = match.end;

    var depth = 1;

    for (var index = start; index < code.length; index++) {
      if (code[index] == '(') {
        depth++;
      }

      if (code[index] == ')') {
        depth--;
      }

      if (depth == 0) {
        return code.substring(start, index);
      }
    }

    return null;
  }

  // ===================================================
  // READ TOP LEVEL NAMED ARGUMENTS
  // ===================================================

  // Contoh:
  //
  // TransactionsPage(
  //   controller: controller,
  // )
  //
  // Menghasilkan:
  // {controller}
  //
  // Argumen di dalam callback tidak ikut dihitung.

  Set<String> _namedArguments(String arguments) {
    final result = <String>{};

    var parentheses = 0;
    var braces = 0;
    var brackets = 0;

    var segmentStart = 0;

    void processSegment(int end) {
      final segment = arguments.substring(segmentStart, end).trim();

      final match = RegExp(r'^([A-Za-z_]\w*)\s*:').firstMatch(segment);

      if (match != null) {
        result.add(match.group(1)!);
      }
    }

    for (var index = 0; index <= arguments.length; index++) {
      if (index == arguments.length) {
        processSegment(index);
        break;
      }

      final char = arguments[index];

      if (char == ',' && parentheses == 0 && braces == 0 && brackets == 0) {
        processSegment(index);

        segmentStart = index + 1;

        continue;
      }

      if (char == '(') {
        parentheses++;
      }

      if (char == ')') {
        parentheses--;
      }

      if (char == '{') {
        braces++;
      }

      if (char == '}') {
        braces--;
      }

      if (char == '[') {
        brackets++;
      }

      if (char == ']') {
        brackets--;
      }
    }

    return result;
  }

  // ===================================================
  // CHECK WIDGET PARAMETERS
  // ===================================================

  void _checkWidget({
    required String widgetName,
    required String callerPath,
    required String targetPath,
  }) {
    final caller = _read(callerPath);
    final target = _read(targetPath);

    if (caller == null || target == null) {
      return;
    }

    final constructor = _arguments(target, widgetName);

    if (constructor == null) {
      _warn(
        '$widgetName: constructor tidak ditemukan '
        'di $targetPath.',
      );

      return;
    }

    final call = _arguments(caller, widgetName);

    if (call == null) {
      _info(
        '$widgetName tidak dipanggil langsung '
        'dari $callerPath.',
      );

      return;
    }

    // -----------------------------------------------
    // REQUIRED PARAMETERS
    // -----------------------------------------------

    final requiredNames = RegExp(r'\brequired\s+(?:this|super)\.(\w+)')
        .allMatches(constructor)
        .map((match) => match.group(1)!)
        .toSet();

    // -----------------------------------------------
    // DECLARED PARAMETERS
    // -----------------------------------------------

    final declaredNames = RegExp(r'\b(?:this|super)\.(\w+)')
        .allMatches(constructor)
        .map((match) => match.group(1)!)
        .toSet();

    // -----------------------------------------------
    // PASSED PARAMETERS
    // -----------------------------------------------

    final passedNames = _namedArguments(call);

    var valid = true;

    for (final parameter in requiredNames) {
      if (!passedNames.contains(parameter)) {
        _error(
          '$callerPath: $widgetName membutuhkan '
          'parameter "$parameter".',
        );

        valid = false;
      }
    }

    // -----------------------------------------------
    // LEGACY PARAMETER COMPATIBILITY
    // -----------------------------------------------

    const legacyParameters = {
      'controller',
      'planController',
      'transactionController',
      'savingsController',
      'textScale',
      'onTextScaleChanged',
    };

    for (final parameter in legacyParameters.intersection(passedNames)) {
      if (!declaredNames.contains(parameter)) {
        _error(
          '$callerPath: parameter "$parameter" '
          'tidak tersedia di constructor $widgetName.',
        );

        valid = false;
      }
    }

    if (valid) {
      _pass(
        '$widgetName: pemeriksaan parameter '
        'constructor dasar lolos.',
      );
    }
  }

  // ===================================================
  // CHECK PROJECT STRUCTURE
  // ===================================================

  void _checkStructure() {
    const paths = [
      'lib/main.dart',
      'lib/screens/transactions_page.dart',
      'lib/screens/savings_page.dart',
      'lib/screens/savings_detail_page.dart',
      'lib/screens/add_savings_goal_page.dart',
      'lib/features/dashboard/presentation/finance_shell.dart',
      'lib/features/dashboard/presentation/dashboard_page.dart',
      'lib/features/settings/presentation/settings_page.dart',
      'lib/state/transaction_notifier.dart',
      'lib/state/savings_notifier.dart',
      'lib/state/finance_plan_notifier.dart',
    ];

    var found = 0;

    for (final path in paths) {
      if (_read(path) != null) {
        found++;
      }
    }

    if (found == paths.length) {
      _pass(
        'Struktur project lengkap: '
        '$found/${paths.length} file.',
      );
    } else {
      _warn(
        'Struktur project: '
        '$found/${paths.length} file ditemukan.',
      );
    }
  }

  // ===================================================
  // CHECK PAGE CONSTRUCTORS
  // ===================================================

  void _checkConstructors() {
    const shellPath =
        'lib/features/dashboard/presentation/'
        'finance_shell.dart';

    const pages = <String, String>{
      'TransactionsPage': 'lib/screens/transactions_page.dart',

      'SavingsPage': 'lib/screens/savings_page.dart',

      'SavingsDetailPage': 'lib/screens/savings_detail_page.dart',

      'AddSavingsGoalPage': 'lib/screens/add_savings_goal_page.dart',

      'SettingsPage':
          'lib/features/settings/presentation/'
          'settings_page.dart',
    };

    for (final entry in pages.entries) {
      _checkWidget(
        widgetName: entry.key,
        callerPath: shellPath,
        targetPath: entry.value,
      );
    }

    _checkWidget(
      widgetName: 'FinanceShell',
      callerPath: 'lib/main.dart',
      targetPath: shellPath,
    );
  }

  // ===================================================
  // CHECK PROVIDERSCOPE AND RIVERPOD
  // ===================================================

  void _checkProviders() {
    final main = _read('lib/main.dart');

    if (main == null) {
      return;
    }

    final mainCode = _codeOnly(main);

    // -----------------------------------------------
    // PROVIDERSCOPE
    // -----------------------------------------------

    if (mainCode.contains('ProviderScope(')) {
      _pass('ProviderScope ditemukan di main.dart.');
    } else {
      _error('ProviderScope tidak ditemukan di main.dart.');
    }

    // -----------------------------------------------
    // LEGACY PROVIDERS
    // -----------------------------------------------

    const bridges = <String, String>{
      'legacyTransactionControllerProvider':
          'lib/state/transaction_notifier.dart',

      'legacySavingsControllerProvider': 'lib/state/savings_notifier.dart',

      'legacyPlanControllerProvider': 'lib/state/finance_plan_notifier.dart',
    };

    for (final entry in bridges.entries) {
      final source = _read(entry.value);

      if (source == null) {
        continue;
      }

      final code = _codeOnly(source);

      if (code.contains(entry.key)) {
        _pass('${entry.key} ditemukan.');
      } else {
        _error(
          '${entry.key} tidak ditemukan '
          'di ${entry.value}.',
        );
      }

      final overridePattern = RegExp(
        '${RegExp.escape(entry.key)}'
        '\\s*\\.\\s*'
        'overrideWith(?:Value)?\\s*\\(',
      );

      if (overridePattern.hasMatch(mainCode)) {
        _pass('main.dart: override ${entry.key} tersedia.');
      } else {
        _warn(
          'main.dart: override ${entry.key} '
          'belum terdeteksi.',
        );
      }
    }

    // -----------------------------------------------
    // RIVERPOD STATE PROVIDERS
    // -----------------------------------------------

    const riverpodProviders = <String, String>{
      'transactionStateProvider': 'lib/state/transaction_notifier.dart',

      'savingsStateProvider': 'lib/state/savings_notifier.dart',

      'financePlanProvider': 'lib/state/finance_plan_notifier.dart',
    };

    for (final entry in riverpodProviders.entries) {
      final source = _read(entry.value);

      if (source == null) {
        continue;
      }

      final code = _codeOnly(source);

      if (code.contains(entry.key)) {
        _pass('Riverpod: ${entry.key} tersedia.');
      } else {
        _error('Riverpod: ${entry.key} tidak ditemukan.');
      }

      final hasListeners =
          code.contains('addListener(') && code.contains('removeListener(');

      if (hasListeners) {
        _pass('${entry.value}: listener bridge terdeteksi.');
      } else {
        _info(
          '${entry.value}: listener bridge '
          'perlu pemeriksaan manual.',
        );
      }
    }
  }

  // ===================================================
  // CHECK FILE PICKER - FIXED V4
  // ===================================================

  void _checkFilePicker() {
    const importPath =
        'lib/features/settings/presentation/'
        'widgets/transaction_import_card.dart';

    final source = _read(importPath);
    final pubspec = _read('pubspec.yaml');

    if (source == null || pubspec == null) {
      return;
    }

    // -----------------------------------------------
    // GET FILE_PICKER VERSION
    // -----------------------------------------------

    // Tidak memakai (?m).
    // Dart menggunakan multiLine: true.

    final versionMatch = RegExp(
      r'^[ \t]*file_picker[ \t]*:[ \t]*[\^~]?[ \t]*(\d+)',
      multiLine: true,
    ).firstMatch(pubspec);

    final major = int.tryParse(versionMatch?.group(1) ?? '');

    if (major == null) {
      _warn(
        'Versi file_picker tidak dapat dibaca '
        'dari pubspec.yaml.',
      );

      return;
    }

    // -----------------------------------------------
    // IGNORE COMMENTS AND STRING LITERALS
    // -----------------------------------------------

    final code = _codeOnly(source);

    // -----------------------------------------------
    // DETECT OLD API
    // -----------------------------------------------

    final usesOldApi = RegExp(
      r'\bFilePicker\s*\.\s*platform'
      r'\s*\.\s*pickFiles\s*\(',
    ).hasMatch(code);

    // -----------------------------------------------
    // DETECT NEW API
    // -----------------------------------------------

    final usesNewApi = RegExp(r'\bFilePicker\s*\.\s*pickFiles\s*\(')
        .hasMatch(code);

    final usesSingleFileApi = RegExp(r'\bFilePicker\s*\.\s*pickFile\s*\(')
        .hasMatch(code);

    // -----------------------------------------------
    // COMPATIBILITY CHECK
    // -----------------------------------------------

    if (major >= 11 && usesOldApi) {
      _error(
        'file_picker versi $major masih memakai '
        'FilePicker.platform.pickFiles().',
      );
    } else if (major < 11 && (usesNewApi || usesSingleFileApi)) {
      _warn(
        'file_picker versi $major memakai '
        'API baru. Periksa kompatibilitas.',
      );
    } else if (major >= 11 && (usesNewApi || usesSingleFileApi)) {
      _pass(
        'FilePicker versi $major menggunakan '
        'API pemilihan file yang sesuai.',
      );
    } else if (major < 11 && usesOldApi) {
      _pass(
        'FilePicker versi $major menggunakan '
        'API lama yang sesuai.',
      );
    } else {
      _info(
        'Pemanggilan FilePicker tidak ditemukan '
        'pada kode yang diperiksa.',
      );
    }
  }

  // ===================================================
  // CHECK DASHBOARD INTEGRATION
  // ===================================================

  void _checkDashboard() {
    final shell = _read(
      'lib/features/dashboard/presentation/'
      'finance_shell.dart',
    );

    final dashboard = _read(
      'lib/features/dashboard/presentation/'
      'dashboard_page.dart',
    );

    if (shell == null || dashboard == null) {
      return;
    }

    final shellCode = _codeOnly(shell);
    final dashboardCode = _codeOnly(dashboard);

    // -----------------------------------------------
    // FINANCE PLAN
    // -----------------------------------------------

    final watchesPlan = RegExp(
      r'\bref\s*\.\s*watch\s*\('
      r'\s*financePlanProvider\b',
    ).hasMatch(shellCode);

    if (watchesPlan) {
      _pass(
        'FinanceShell menggunakan '
        'ref.watch(financePlanProvider).',
      );
    } else {
      _warn(
        'FinanceShell belum terdeteksi '
        'memantau financePlanProvider.',
      );
    }

    // -----------------------------------------------
    // TRANSACTIONS
    // -----------------------------------------------

    if (dashboardCode.contains('transactionStateProvider')) {
      _info(
        'Dashboard memiliki referensi '
        'transactionStateProvider. '
        'Perlu pengujian refresh saat runtime.',
      );
    } else {
      _info(
        'Dashboard tidak membaca '
        'transactionStateProvider secara langsung. '
        'Periksa sumber data dari parent '
        'atau provider lainnya.',
      );
    }

    // -----------------------------------------------
    // SAVINGS
    // -----------------------------------------------

    if (dashboardCode.contains('savingsStateProvider')) {
      _info(
        'Dashboard memiliki referensi '
        'savingsStateProvider. '
        'Perlu pengujian refresh saat runtime.',
      );
    } else {
      _info(
        'Dashboard tidak membaca '
        'savingsStateProvider secara langsung. '
        'Periksa sumber data dari parent '
        'atau provider lainnya.',
      );
    }
  }

  // ===================================================
  // PRINT AUDIT REPORT
  // ===================================================

  void _printReport() {
    stdout.writeln('');
    stdout.writeln('========================================');
    stdout.writeln(' FINPLAN - AUDIT RESULTS');
    stdout.writeln('========================================');

    for (final finding in _findings) {
      stdout.writeln(finding);
    }

    int count(String level) {
      return _findings.where((finding) => finding.level == level).length;
    }

    final passes = count('PASS');
    final warnings = count('WARN');
    final errors = count('ERROR');
    final infos = count('INFO');

    stdout.writeln('');
    stdout.writeln('========================================');
    stdout.writeln(' FINPLAN - AUDIT SUMMARY');
    stdout.writeln('========================================');

    stdout.writeln('PASS  : $passes');
    stdout.writeln('WARN  : $warnings');
    stdout.writeln('ERROR : $errors');
    stdout.writeln('INFO  : $infos');

    stdout.writeln('');

    if (errors == 0) {
      stdout.writeln(
        'AUDIT SELESAI: Tidak ditemukan error '
        'dalam pemeriksaan statis dasar.',
      );
    } else {
      stdout.writeln(
        'AUDIT SELESAI: Ditemukan $errors '
        'masalah yang perlu diperiksa.',
      );

      exitCode = 1;
    }

    stdout.writeln('');
    stdout.writeln(
      'CATATAN: Audit ini tidak menggantikan '
      'flutter analyze dan flutter test.',
    );
    stdout.writeln('');
  }

  // ===================================================
  // RUN AUDIT
  // ===================================================

  void run() {
    stdout.writeln('');
    stdout.writeln('========================================');
    stdout.writeln(' FINPLAN - INTEGRITY AUDIT V4');
    stdout.writeln('========================================');

    _checkStructure();
    _checkConstructors();
    _checkProviders();
    _checkFilePicker();
    _checkDashboard();

    _printReport();
  }
}

// =====================================================
// MAIN ENTRY POINT
// =====================================================

void main() {
  stdout.writeln('Memulai audit integrasi FinPlan...');

  // ===================================================
  // CHECK PROJECT ROOT
  // ===================================================

  if (!File('pubspec.yaml').existsSync()) {
    stderr.writeln('ERROR: Jalankan dari folder utama FinPlan.');

    stderr.writeln('Folder aktif: ${Directory.current.path}');

    exitCode = 2;
    return;
  }

  // ===================================================
  // RUN AUDITOR
  // ===================================================

  try {
    final auditor = FinPlanAuditor();

    auditor.run();
  } catch (error, stackTrace) {
    stderr.writeln('Terjadi error saat audit: $error');

    stderr.writeln(stackTrace);

    exitCode = 3;
  }
}
