import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/transaction_repository.dart';
import '../../../../services/transaction_csv_import_service.dart';
import '../../../../state/transaction_notifier.dart';

import 'settings_components.dart';

// =====================================================
// FINPLAN - TRANSACTION IMPORT CARD
// =====================================================
//
// Mendukung file_picker versi 11, 12, dan 13.
//
// Fitur:
// - Memilih file CSV
// - Validasi ekstensi .csv
// - Batas ukuran 15 MB
// - Preview sebelum import
// - Deteksi transaksi duplikat
// - Konfirmasi sebelum menyimpan
// - Refresh transaksi menggunakan Riverpod
// - Menampilkan hasil import
//
// =====================================================

const Color _finPlanGreen = Color(0xFF064E3B);

const int _maxCsvBytes = 15 * 1024 * 1024;

// =====================================================
// IMPORT UI STATE
// =====================================================

@immutable
class _ImportUiState {
  const _ImportUiState({
    this.fileName,
    this.csvText,
    this.preview,
    this.result,
    this.isSelecting = false,
    this.isImporting = false,
    this.error,
  });

  final String? fileName;
  final String? csvText;

  final CsvImportPreview? preview;
  final CsvImportResult? result;

  final bool isSelecting;
  final bool isImporting;

  final String? error;

  bool get isBusy => isSelecting || isImporting;
}

// =====================================================
// MAIN WIDGET
// =====================================================

class TransactionImportCard extends ConsumerStatefulWidget {
  const TransactionImportCard({
    super.key,
  });

  @override
  ConsumerState<TransactionImportCard> createState() {
    return _TransactionImportCardState();
  }
}

class _TransactionImportCardState
    extends ConsumerState<TransactionImportCard> {
  final TransactionRepository _repository =
      TransactionRepository();

  late final TransactionCsvImportService _importService =
      TransactionCsvImportService(_repository);

  final ValueNotifier<_ImportUiState> _ui =
      ValueNotifier<_ImportUiState>(
    const _ImportUiState(),
  );

  // ===================================================
  // ERROR MESSAGE
  // ===================================================

  String _errorMessage(Object error) {
    if (error is FormatException) {
      return error.message;
    }

    if (error is FileSystemException) {
      return 'File tidak dapat dibaca. '
          'Periksa izin akses penyimpanan.';
    }

    return 'Terjadi kesalahan saat membaca atau '
        'mengimport file CSV.';
  }

  // ===================================================
  // MEMBACA HASIL FILE PICKER
  // ===================================================

  // Versi 11:
  // FilePicker.pickFiles() menghasilkan FilePickerResult.
  //
  // Versi 12 dan 13:
  // FilePicker.pickFiles() menghasilkan List<PlatformFile>.
  //
  // Fungsi ini menangani kedua bentuk tersebut.

  dynamic _getSelectedFile(dynamic pickerResult) {
    if (pickerResult == null) {
      return null;
    }

    if (pickerResult is List) {
      if (pickerResult.isEmpty) {
        return null;
      }

      if (pickerResult.length > 1) {
        throw const FormatException(
          'Silakan pilih satu file CSV saja.',
        );
      }

      return pickerResult.first;
    }

    final dynamic files = pickerResult.files;

    if (files is List) {
      if (files.isEmpty) {
        return null;
      }

      if (files.length > 1) {
        throw const FormatException(
          'Silakan pilih satu file CSV saja.',
        );
      }

      return files.first;
    }

    throw const FormatException(
      'Format hasil pemilihan file tidak dikenali.',
    );
  }

  // ===================================================
  // VALIDASI UKURAN FILE
  // ===================================================

  Future<void> _checkFileSize(dynamic file) async {
    // file_picker 11 dan beberapa versi 12
    // memiliki properti size.

    try {
      final dynamic reportedSize = file.size;

      if (reportedSize is int &&
          reportedSize > _maxCsvBytes) {
        throw const FormatException(
          'Ukuran file terlalu besar. Maksimal 15 MB.',
        );
      }
    } on NoSuchMethodError {
      // Properti size sudah berubah pada versi baru.
    }

    // Pada Android versi lama, path menunjuk
    // pada file cache yang dapat diperiksa.

    try {
      final dynamic rawPath = file.path;

      if (rawPath is String && rawPath.isNotEmpty) {
        final localFile = File(rawPath);

        if (await localFile.exists()) {
          final length = await localFile.length();

          if (length > _maxCsvBytes) {
            throw const FormatException(
              'Ukuran file terlalu besar. Maksimal 15 MB.',
            );
          }
        }
      }
    } on NoSuchMethodError {
      // Path tidak tersedia pada implementasi tertentu.
    }
  }

  // ===================================================
  // MEMBACA BYTE FILE
  // ===================================================

  Future<Uint8List> _readFileBytes(dynamic file) async {
    // Versi lama menyediakan file.bytes.
    try {
      final dynamic data = file.bytes;

      if (data is Uint8List) {
        return data;
      }

      if (data is List<int>) {
        return Uint8List.fromList(data);
      }
    } on NoSuchMethodError {
      // Lanjut ke API terbaru.
    }

    // Versi 12 dan 13 menyediakan readAsBytes().
    try {
      final dynamic data = await file.readAsBytes();

      if (data is Uint8List) {
        return data;
      }

      if (data is List<int>) {
        return Uint8List.fromList(data);
      }
    } on NoSuchMethodError {
      // Versi 11 menggunakan path jika bytes null.
    }

    // Fallback untuk Android menggunakan cache path.
    try {
      final dynamic path = file.path;

      if (path is String && path.isNotEmpty) {
        final localFile = File(path);

        if (await localFile.exists()) {
          final length = await localFile.length();

          if (length > _maxCsvBytes) {
            throw const FormatException(
              'Ukuran file terlalu besar. Maksimal 15 MB.',
            );
          }

          return await localFile.readAsBytes();
        }
      }
    } on NoSuchMethodError {
      // Path tidak tersedia.
    }

    throw const FormatException(
      'Isi file tidak dapat dibaca. '
      'Coba pilih file dari penyimpanan HP.',
    );
  }

  // ===================================================
  // MEMILIH FILE CSV
  // ===================================================

  Future<void> _pickCsvFile() async {
    if (_ui.value.isBusy) {
      return;
    }

    final previousState = _ui.value;

    _ui.value = const _ImportUiState(
      isSelecting: true,
    );

    try {
      // API file_picker 11+.
      //
      // Tidak menggunakan FilePicker.platform.
      //
      // Pemilihan satu file divalidasi setelah
      // picker mengembalikan hasil.

      final dynamic pickerResult =
          await FilePicker.pickFiles(
        type: FileType.any,
      );

      if (!mounted) {
        return;
      }

      final dynamic file =
          _getSelectedFile(pickerResult);

      if (file == null) {
        _ui.value = previousState;
        return;
      }

      // ===============================================
      // VALIDASI NAMA FILE
      // ===============================================

      final String fileName = file.name as String;

      if (!fileName.toLowerCase().endsWith('.csv')) {
        throw const FormatException(
          'Pilih file dengan ekstensi .csv.',
        );
      }

      // ===============================================
      // VALIDASI UKURAN
      // ===============================================

      await _checkFileSize(file);

      // ===============================================
      // BACA FILE
      // ===============================================

      final bytes = await _readFileBytes(file);

      if (bytes.lengthInBytes > _maxCsvBytes) {
        throw const FormatException(
          'Ukuran file terlalu besar. Maksimal 15 MB.',
        );
      }

      if (bytes.isEmpty) {
        throw const FormatException(
          'File CSV kosong.',
        );
      }

      // ===============================================
      // DECODE UTF-8
      // ===============================================

      final csvText = utf8.decode(
        bytes,
        allowMalformed: false,
      );

      // ===============================================
      // PREVIEW
      // ===============================================

      final preview =
          await _importService.previewCsv(csvText);

      if (!mounted) {
        return;
      }

      _ui.value = _ImportUiState(
        fileName: fileName,
        csvText: csvText,
        preview: preview,
      );
    } catch (error) {
      if (!mounted) {
        return;
      }

      _ui.value = _ImportUiState(
        error: _errorMessage(error),
      );
    }
  }

  // ===================================================
  // KONFIRMASI IMPORT
  // ===================================================

  Future<void> _confirmImport() async {
    final current = _ui.value;

    if (current.isBusy ||
        current.preview == null ||
        current.csvText == null ||
        !current.preview!.canImport) {
      return;
    }

    final preview = current.preview!;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'Konfirmasi Import Transaksi',
          ),
          content: Text(
            'FinPlan akan menambahkan '
            '${preview.importableRows} transaksi baru.\n\n'
            '${preview.duplicateRows} transaksi identik '
            'akan dilewati.\n\n'
            'Transaksi yang sudah tersimpan tidak '
            'akan dihapus atau ditimpa.\n\n'
            'Lanjutkan proses import?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _finPlanGreen,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Ya, Import'),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true) {
      return;
    }

    await _executeImport(current);
  }

  // ===================================================
  // MENJALANKAN IMPORT
  // ===================================================

  Future<void> _executeImport(
    _ImportUiState previousState,
  ) async {
    final csvText = previousState.csvText;

    if (csvText == null) {
      return;
    }

    _ui.value = _ImportUiState(
      fileName: previousState.fileName,
      csvText: csvText,
      preview: previousState.preview,
      isImporting: true,
    );

    try {
      final result =
          await _importService.importCsv(csvText);

      if (!mounted) {
        return;
      }

      // Data berhasil diimport.
      // Simpan hasil terlebih dahulu.

      _ui.value = _ImportUiState(
        fileName: previousState.fileName,
        preview: previousState.preview,
        result: result,
      );

      // ===============================================
      // REFRESH RIVERPOD
      // ===============================================

      try {
        await ref
            .read(transactionStateProvider.notifier)
            .refresh();
      } catch (_) {
        if (!mounted) {
          return;
        }

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Data berhasil diimport, tetapi tampilan '
              'belum diperbarui. Buka kembali Transaksi.',
            ),
          ),
        );

        return;
      }

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _finPlanGreen,
          content: Text(
            '${result.importedRows} transaksi '
            'berhasil ditambahkan.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }

      _ui.value = _ImportUiState(
        fileName: previousState.fileName,
        csvText: csvText,
        preview: previousState.preview,
        error: _errorMessage(error),
      );
    }
  }

  // ===================================================
  // RESET PILIHAN
  // ===================================================

  void _resetSelection() {
    if (_ui.value.isBusy) {
      return;
    }

    _ui.value = const _ImportUiState();
  }

  // ===================================================
  // SUMMARY ROW
  // ===================================================

  Widget _summaryRow({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // ===================================================
  // PREVIEW CARD
  // ===================================================

  Widget _buildPreview(
    _ImportUiState state,
    CsvImportPreview preview,
  ) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(
          alpha: 0.40,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: scheme.primary.withValues(
            alpha: 0.20,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.description_outlined,
                color: scheme.primary,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Pratinjau Import',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          Text(
            state.fileName ?? 'File CSV',
            style: Theme.of(context).textTheme.bodySmall,
          ),

          const SizedBox(height: 12),

          _summaryRow(
            label: 'Jumlah Transaksi',
            value: '${preview.totalRows}',
            icon: Icons.receipt_long_rounded,
            color: scheme.onSurface,
          ),

          _summaryRow(
            label: 'Transaksi Baru',
            value: '${preview.importableRows}',
            icon: Icons.add_circle_outline_rounded,
            color: const Color(0xFF059669),
          ),

          _summaryRow(
            label: 'Transaksi Identik',
            value: '${preview.duplicateRows}',
            icon: Icons.copy_rounded,
            color: const Color(0xFFD97706),
          ),

          const SizedBox(height: 16),

          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: state.isBusy ||
                      state.result != null ||
                      !preview.canImport
                  ? null
                  : _confirmImport,
              icon: state.isImporting
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(
                      Icons.file_download_done_rounded,
                    ),
              label: Text(
                state.isImporting
                    ? 'Mengimport Transaksi...'
                    : 'Import ${preview.importableRows} Transaksi',
              ),
              style: FilledButton.styleFrom(
                backgroundColor: _finPlanGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  vertical: 14,
                ),
              ),
            ),
          ),

          if (!preview.canImport &&
              state.result == null) ...[
            const SizedBox(height: 10),
            const Text(
              'Tidak ada transaksi baru yang '
              'perlu diimport.',
            ),
          ],
        ],
      ),
    );
  }

  // ===================================================
  // RESULT CARD
  // ===================================================

  Widget _buildResult(CsvImportResult result) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(
          alpha: 0.45,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.check_circle_rounded,
                color: scheme.primary,
              ),
              const SizedBox(width: 9),
              const Expanded(
                child: Text(
                  'Import Selesai',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          _summaryRow(
            label: 'Berhasil Ditambahkan',
            value: '${result.importedRows}',
            icon: Icons.check_circle_outline_rounded,
            color: const Color(0xFF059669),
          ),

          _summaryRow(
            label: 'Dilewati',
            value: '${result.duplicateRows}',
            icon: Icons.remove_circle_outline_rounded,
            color: const Color(0xFFD97706),
          ),

          const SizedBox(height: 12),

          Text(
            'Riwayat transaksi sudah diproses '
            'dan tersimpan di database FinPlan.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  // ===================================================
  // ERROR CARD
  // ===================================================

  Widget _buildError(String message) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: scheme.onErrorContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: scheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===================================================
  // BUILD
  // ===================================================

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ValueListenableBuilder<_ImportUiState>(
      valueListenable: _ui,
      builder: (context, state, _) {
        return SettingsSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // =======================================
              // HEADER
              // =======================================

              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SettingsIconBox(
                    icon: Icons.upload_file_rounded,
                    color: scheme.primary,
                    background: scheme.primaryContainer,
                  ),

                  const SizedBox(width: 12),

                  Expanded(
                    child: Column(
                      crossAxisAlignment:
                          CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Import Transaksi',
                          style: theme.textTheme.titleMedium
                              ?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),

                        const SizedBox(height: 5),

                        Text(
                          'Pulihkan riwayat transaksi '
                          'menggunakan file backup CSV FinPlan.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 18),

              // =======================================
              // PICK FILE BUTTON
              // =======================================

              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: state.isBusy || kIsWeb
                      ? null
                      : _pickCsvFile,
                  icon: state.isSelecting
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(
                          Icons.folder_open_rounded,
                        ),
                  label: Text(
                    state.isSelecting
                        ? 'Membaca File...'
                        : 'Pilih File CSV',
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                    ),
                    side: BorderSide(
                      color: scheme.primary,
                    ),
                    foregroundColor: scheme.primary,
                  ),
                ),
              ),

              if (kIsWeb) ...[
                const SizedBox(height: 10),
                Text(
                  'Import CSV saat ini tersedia '
                  'pada aplikasi HP.',
                  style: theme.textTheme.bodySmall,
                ),
              ],

              // =======================================
              // ERROR
              // =======================================

              if (state.error != null) ...[
                const SizedBox(height: 14),
                _buildError(state.error!),
              ],

              // =======================================
              // PREVIEW
              // =======================================

              if (state.preview != null) ...[
                const SizedBox(height: 16),
                _buildPreview(
                  state,
                  state.preview!,
                ),
              ],

              // =======================================
              // RESULT
              // =======================================

              if (state.result != null) ...[
                const SizedBox(height: 16),
                _buildResult(state.result!),
              ],

              // =======================================
              // RESET BUTTON
              // =======================================

              if (state.preview != null ||
                  state.result != null) ...[
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: state.isBusy
                      ? null
                      : _resetSelection,
                  icon: const Icon(
                    Icons.refresh_rounded,
                  ),
                  label: const Text('Pilih File Lain'),
                ),
              ],

              const SizedBox(height: 10),

              Text(
                'Gunakan file CSV hasil export FinPlan. '
                'Periksa pratinjau sebelum melanjutkan. '
                'Transaksi yang sudah ada tidak akan ditimpa.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ===================================================
  // DISPOSE
  // ===================================================

  @override
  void dispose() {
    _ui.dispose();
    super.dispose();
  }
}
