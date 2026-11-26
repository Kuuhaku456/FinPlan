import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

// =====================================================
// RECEIPT OCR RESULT
// =====================================================

class ReceiptOcrResult {
  const ReceiptOcrResult({
    required this.rawText,
    this.merchant,
    this.totalAmount,
    this.transactionDate,
  });

  final String rawText;
  final String? merchant;
  final int? totalAmount;
  final DateTime? transactionDate;
}

// =====================================================
// RECEIPT OCR SERVICE
// =====================================================

class ReceiptOcrService {
  Future<ReceiptOcrResult> scanReceipt(String imagePath) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);

    try {
      final image = InputImage.fromFilePath(imagePath);

      final recognized = await recognizer.processImage(image);

      if (recognized.text.trim().isEmpty) {
        throw const FormatException(
          'Tulisan pada struk tidak terbaca. '
          'Coba ambil foto yang lebih jelas.',
        );
      }

      return parseReceiptText(recognized.text);
    } finally {
      await recognizer.close();
    }
  }

  // ===================================================
  // PARSE OCR TEXT
  // ===================================================

  ReceiptOcrResult parseReceiptText(String text) {
    final lines = text
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();

    return ReceiptOcrResult(
      rawText: text,
      merchant: _extractMerchant(lines),
      totalAmount: _extractTotal(lines),
      transactionDate: _extractDate(text),
    );
  }

  // ===================================================
  // EXTRACT MERCHANT
  // ===================================================

  String? _extractMerchant(List<String> lines) {
    for (final line in lines.take(5)) {
      final upper = line.toUpperCase();

      if (upper.contains('STRUK') ||
          upper.contains('RECEIPT') ||
          upper.contains('INVOICE') ||
          upper.startsWith('TEL') ||
          upper.startsWith('NPWP') ||
          upper.startsWith('JL.') ||
          upper.startsWith('JALAN')) {
        continue;
      }

      if (line.length >= 3 &&
          line.length <= 80 &&
          RegExp(r'[A-Za-z]').hasMatch(line)) {
        return line;
      }
    }

    return null;
  }

  // ===================================================
  // PARSE RUPIAH AMOUNT
  // ===================================================

  int? _parseAmount(String value) {
    var normalized = value
        .trim()
        .toUpperCase()
        .replaceFirst(RegExp(r'^(?:RP|IDR)\s*'), '')
        .trim();

    // Mendukung format:
    // 35000
    // 35.000
    // 35.000,00
    // 35,000.00

    if (RegExp(r'^\d{1,3}(?:\.\d{3})+(?:,00)?$').hasMatch(normalized)) {
      normalized = normalized
          .replaceAll('.', '')
          .replaceFirst(RegExp(r',00$'), '');
    } else if (RegExp(r'^\d{1,3}(?:,\d{3})+(?:\.00)?$').hasMatch(normalized)) {
      normalized = normalized
          .replaceAll(',', '')
          .replaceFirst(RegExp(r'\.00$'), '');
    } else if (RegExp(r'^\d+[.,]00$').hasMatch(normalized)) {
      normalized = normalized.substring(0, normalized.length - 3);
    }

    if (!RegExp(r'^\d+$').hasMatch(normalized)) {
      return null;
    }

    final amount = int.tryParse(normalized);

    if (amount == null || amount <= 0 || amount > 999999999999) {
      return null;
    }

    return amount;
  }

  // ===================================================
  // EXTRACT TOTAL
  // ===================================================

  int? _extractTotal(List<String> lines) {
    final candidates = <int, Set<int>>{};

    final labelPattern = RegExp(
      r'^(GRAND\s*TOTAL|TOTAL\s*BAYAR|'
      r'TOTAL\s*PEMBAYARAN|TOTAL\s*BELANJA|'
      r'TOTAL\s*AKHIR|AMOUNT\s*DUE|'
      r'JUMLAH\s*BAYAR|TOTAL)\b\s*[:=]?\s*',
      caseSensitive: false,
    );

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final match = labelPattern.firstMatch(line);

      if (match == null) {
        continue;
      }

      final label = match.group(1)!.toUpperCase();

      final remainder = line.substring(match.end).trim();

      // Hindari total jumlah barang,
      // total diskon, pajak, dan kembalian.

      if (RegExp(
        r'\b(?:ITEM|BARANG|QTY|DISKON|'
        r'PAJAK|PPN|HEMAT|KEMBALI)\b',
        caseSensitive: false,
      ).hasMatch(remainder)) {
        continue;
      }

      int? amount = _parseAmount(remainder);

      // Beberapa struk mencetak nominal
      // pada baris setelah label total.

      if (amount == null && remainder.isEmpty && i + 1 < lines.length) {
        amount = _parseAmount(lines[i + 1]);
      }

      if (amount == null) {
        continue;
      }

      final priority = label == 'TOTAL' ? 1 : 2;

      candidates.putIfAbsent(priority, () => <int>{}).add(amount);
    }

    for (final priority in [2, 1]) {
      final values = candidates[priority];

      if (values == null || values.isEmpty) {
        continue;
      }

      // Jangan menebak apabila ditemukan
      // lebih dari satu total berbeda.

      return values.length == 1 ? values.first : null;
    }

    return null;
  }

  // ===================================================
  // EXTRACT TRANSACTION DATE
  // ===================================================

  DateTime? _extractDate(String text) {
    final pattern = RegExp(
      r'\b(\d{1,2})[/-](\d{1,2})'
      r'[/-](\d{4}|\d{2})\b',
    );

    for (final match in pattern.allMatches(text)) {
      final day = int.parse(match.group(1)!);
      final month = int.parse(match.group(2)!);

      var year = int.parse(match.group(3)!);

      if (year < 100) {
        year += 2000;
      }

      if (year < 2000 ||
          year > 2099 ||
          month < 1 ||
          month > 12 ||
          day < 1 ||
          day > 31) {
        continue;
      }

      final date = DateTime(year, month, day);

      if (date.year == year && date.month == month && date.day == day) {
        return date;
      }
    }

    return null;
  }
}
