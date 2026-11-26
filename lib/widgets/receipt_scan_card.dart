import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/money.dart';
import '../services/receipt_ocr_service.dart';

class ReceiptScanCard extends StatefulWidget {
  const ReceiptScanCard({
    super.key,
    required this.onResult,
    this.enabled = true,
  });

  final ValueChanged<ReceiptOcrResult> onResult;
  final bool enabled;

  @override
  State<ReceiptScanCard> createState() {
    return _ReceiptScanCardState();
  }
}

class _ReceiptScanCardState extends State<ReceiptScanCard> {
  final ImagePicker _picker = ImagePicker();
  final ReceiptOcrService _service = ReceiptOcrService();

  bool _isScanning = false;

  ReceiptOcrResult? _result;
  String? _error;

  bool get _isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _scan(ImageSource source) async {
    if (_isScanning || !widget.enabled || !_isSupported) {
      return;
    }

    setState(() {
      _isScanning = true;
      _error = null;
    });

    try {
      final image = await _picker.pickImage(
        source: source,
        imageQuality: 100,
        maxWidth: 2400,
      );

      if (!mounted || image == null) {
        return;
      }

      final result = await _service.scanReceipt(image.path);

      if (!mounted) return;

      setState(() {
        _result = result;
      });

      if (widget.enabled) {
        widget.onResult(result);
      }
    } catch (error, stackTrace) {
      debugPrint('FINPLAN OCR ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;

      setState(() {
        _error = error is FormatException ? error.message : 'OCR Error: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isScanning = false;
        });
      }
    }
  }

  String _formatDate(DateTime? date) {
    if (date == null) {
      return 'Belum terdeteksi';
    }

    return '${date.day}/${date.month}/${date.year}';
  }

  Widget _detail(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label)),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final canScan = _isSupported && widget.enabled && !_isScanning;

    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  Icons.document_scanner_outlined,
                  color: scheme.onPrimaryContainer,
                  size: 27,
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Scan Struk Belanja',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      'Isi detail transaksi dari '
                      'foto struk menggunakan OCR.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: canScan ? () => _scan(ImageSource.camera) : null,
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('Foto'),
                ),
              ),

              const SizedBox(width: 10),

              Expanded(
                child: OutlinedButton.icon(
                  onPressed: canScan ? () => _scan(ImageSource.gallery) : null,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Galeri'),
                ),
              ),
            ],
          ),

          if (!_isSupported) ...[
            const SizedBox(height: 12),
            const Text('OCR tersedia pada Android dan iOS.'),
          ],

          if (_isScanning) ...[
            const SizedBox(height: 18),
            const LinearProgressIndicator(),
            const SizedBox(height: 10),
            const Center(child: Text('Membaca tulisan struk...')),
          ],

          if (_error != null) ...[
            const SizedBox(height: 15),
            Text(_error!, style: TextStyle(color: scheme.error)),
          ],

          if (_result != null) ...[
            const SizedBox(height: 18),

            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(15),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.check_circle_outline, color: scheme.primary),

                      const SizedBox(width: 7),

                      const Expanded(
                        child: Text(
                          'Hasil pembacaan struk',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  _detail('Nama toko', _result!.merchant ?? 'Belum terdeteksi'),

                  _detail(
                    'Total belanja',
                    _result!.totalAmount == null
                        ? 'Isi secara manual'
                        : rupiah(_result!.totalAmount!),
                  ),

                  _detail('Tanggal', _formatDate(_result!.transactionDate)),

                  const Divider(),

                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text(
                      'Lihat teks hasil OCR',
                      style: TextStyle(fontSize: 12),
                    ),
                    children: [
                      SelectableText(
                        _result!.rawText,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            Text(
              'Periksa kembali nominal, tanggal, '
              'kategori, dan sumber dana sebelum '
              'menyimpan transaksi.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}
