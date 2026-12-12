import 'package:flutter/services.dart';

/// Strips rupee symbols, commas, `/-` suffix, and whitespace from an amount string.
String stripIndianCommas(dynamic raw) {
  if (raw == null) return '';
  final text = raw.toString().trim();
  if (text.isEmpty) return '';
  final cleaned = text
      .replaceAll('₹', '')
      .replaceAll('/-', '')
      .replaceAll(',', '')
      .replaceAll(RegExp(r'\s+'), '')
      .trim();
  return cleaned;
}

/// Parses an Indian-formatted or plain numeric string into a `double`.
double parseIndianAmount(dynamic raw) {
  if (raw == null) return 0.0;
  if (raw is num) return raw.toDouble();
  final cleaned = stripIndianCommas(raw);
  return double.tryParse(cleaned) ?? 0.0;
}

/// Formats an integer digit string (e.g. "300000") in Indian grouping ("3,00,000").
String formatIndianIntegerDigits(String digits) {
  if (digits.isEmpty) return '';
  // Remove leading zeros unless the entire string is zeros.
  final normalized = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  if (normalized.length <= 3) return normalized;
  final lastThree = normalized.substring(normalized.length - 3);
  final rest = normalized.substring(0, normalized.length - 3);
  final buffer = StringBuffer();
  int firstGroupLen = rest.length % 2;
  if (firstGroupLen == 0) firstGroupLen = 2;
  buffer.write(rest.substring(0, firstGroupLen));
  for (int i = firstGroupLen; i < rest.length; i += 2) {
    buffer.write(',');
    buffer.write(rest.substring(i, i + 2));
  }
  buffer.write(',');
  buffer.write(lastThree);
  return buffer.toString();
}

/// Formats a numeric value or numeric string using Indian comma grouping
/// (e.g. `300000` -> `3,00,000`, `1250000.5` -> `12,50,000.50`).
/// If [value] is non-numeric text (e.g. "5 Lakh"), returns it unchanged.
String formatIndianNumber(dynamic value, {bool keepDecimalsIfNonZero = true}) {
  if (value == null) return '';
  if (value is num) {
    if (value.isNaN || value.isInfinite) return '0';
    final isNeg = value < 0;
    final absVal = value.abs();
    final isWhole = absVal == absVal.truncateToDouble();
    if (isWhole || !keepDecimalsIfNonZero) {
      final formatted = formatIndianIntegerDigits(absVal.round().toString());
      return isNeg ? '-$formatted' : formatted;
    }
    final fixed = absVal.toStringAsFixed(2);
    final parts = fixed.split('.');
    final intPart = formatIndianIntegerDigits(parts[0]);
    final decPart = parts[1].replaceFirst(RegExp(r'0+$'), '');
    final joined = decPart.isEmpty ? intPart : '$intPart.$decPart';
    return isNeg ? '-$joined' : joined;
  }

  final raw = value.toString().trim();
  if (raw.isEmpty) return '';
  final cleaned = stripIndianCommas(raw);
  final match = RegExp(r'^(-?)(\d+)(?:\.(\d+))?$').firstMatch(cleaned);
  if (match == null) return raw;

  final sign = match.group(1) ?? '';
  final intDigits = match.group(2) ?? '0';
  final fracDigits = match.group(3);
  final formattedInt = formatIndianIntegerDigits(intDigits);

  if (!keepDecimalsIfNonZero || fracDigits == null || RegExp(r'^0+$').hasMatch(fracDigits)) {
    return '$sign$formattedInt';
  }
  final trimmedFrac = fracDigits.length > 2
      ? fracDigits.substring(0, 2).replaceFirst(RegExp(r'0+$'), '')
      : fracDigits.replaceFirst(RegExp(r'0+$'), '');
  if (trimmedFrac.isEmpty) return '$sign$formattedInt';
  return '$sign$formattedInt.$trimmedFrac';
}

/// Formats an amount in standard Indian CRM format: e.g. `₹3,00,000/-` or `3,00,000/-`.
String formatIndianAmount(
  dynamic value, {
  bool showSymbol = true,
  bool showSuffix = true,
  String emptyFallback = '—',
}) {
  if (value == null) return emptyFallback;
  final raw = value.toString().trim();
  if (raw.isEmpty || raw.toLowerCase() == 'null') return emptyFallback;

  final cleaned = stripIndianCommas(raw);
  final isNumeric = RegExp(r'^-?\d+(?:\.\d+)?$').hasMatch(cleaned);
  if (!isNumeric) return raw;

  final formatted = formatIndianNumber(cleaned);
  final prefix = showSymbol ? '₹' : '';
  final suffix = showSuffix ? '/-' : '';
  return '$prefix$formatted$suffix';
}

/// Formats an existing amount value for pre-filling a text input field (e.g. `3,00,000`).
String formatIndianInput(dynamic value) {
  if (value == null) return '';
  final raw = value.toString().trim();
  if (raw.isEmpty || raw.toLowerCase() == 'null') return '';
  final cleaned = stripIndianCommas(raw);
  if (!RegExp(r'^-?\d+(?:\.\d+)?$').hasMatch(cleaned)) return raw;
  return formatIndianNumber(cleaned);
}

/// Live `TextInputFormatter` that automatically applies Indian comma grouping
/// while typing amounts (e.g., typing `300000` displays `3,00,000`).
class IndianNumberInputFormatter extends TextInputFormatter {
  final bool allowDecimal;

  const IndianNumberInputFormatter({this.allowDecimal = false});

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.isEmpty) {
      return newValue.copyWith(text: '', selection: const TextSelection.collapsed(offset: 0));
    }

    // Count meaningful characters (digits and optionally one '.') before the cursor.
    final rawCursor = newValue.selection.end.clamp(0, text.length);
    int meaningfulBeforeCursor = 0;
    bool seenDotBeforeCursor = false;
    for (int i = 0; i < rawCursor; i++) {
      final ch = text[i];
      if (ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57) {
        meaningfulBeforeCursor++;
      } else if (allowDecimal && ch == '.' && !seenDotBeforeCursor) {
        seenDotBeforeCursor = true;
        meaningfulBeforeCursor++;
      }
    }

    // Extract clean digits (and optional decimal part).
    final buf = StringBuffer();
    bool dotSeen = false;
    for (int i = 0; i < text.length; i++) {
      final ch = text[i];
      if (ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57) {
        buf.write(ch);
      } else if (allowDecimal && ch == '.' && !dotSeen) {
        dotSeen = true;
        buf.write('.');
      }
    }

    final clean = buf.toString();
    if (clean.isEmpty) {
      return const TextEditingValue(text: '', selection: TextSelection.collapsed(offset: 0));
    }

    String formatted;
    if (allowDecimal && clean.contains('.')) {
      final parts = clean.split('.');
      final intPart = parts[0].isEmpty ? '0' : formatIndianIntegerDigits(parts[0]);
      final decPart = parts.length > 1 ? parts[1] : '';
      formatted = '$intPart.$decPart';
    } else {
      formatted = formatIndianIntegerDigits(clean);
    }

    // Map cursor position back to formatted string.
    int newCursor = 0;
    int counted = 0;
    while (newCursor < formatted.length && counted < meaningfulBeforeCursor) {
      if (formatted[newCursor] != ',') {
        counted++;
      }
      newCursor++;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newCursor.clamp(0, formatted.length)),
    );
  }
}
