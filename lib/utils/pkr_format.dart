import 'package:intl/intl.dart';

final _pkrNumberFormat = NumberFormat('#,##0', 'en_US');

String formatPkr(int amountPkr, {bool withPrefix = true}) {
  final formatted = _pkrNumberFormat.format(amountPkr);
  return withPrefix ? 'Rs. $formatted' : formatted;
}

String formatReceiptTime(DateTime dt) =>
    DateFormat('dd-MMM-yyyy hh:mm a').format(dt);

String formatDateOnly(DateTime dt) => DateFormat('dd-MMM-yyyy').format(dt);

/// Formats a two-column line strictly within [width] characters (32 for 58mm).
String formatTwoColLine(String left, String right, {int width = 32}) {
  final cleanLeft = left.trim();
  final cleanRight = right.trim();
  if (cleanRight.length >= width) {
    return cleanRight.substring(0, width);
  }
  final maxLeft = width - cleanRight.length - 1;
  final clippedLeft = cleanLeft.length > maxLeft
      ? cleanLeft.substring(0, maxLeft)
      : cleanLeft;
  final spaces = width - clippedLeft.length - cleanRight.length;
  return '$clippedLeft${' ' * spaces}$cleanRight';
}

/// Wraps text to lines of at most [width] characters.
List<String> wrapLine(String text, {int width = 32}) {
  final words = text.trim().split(RegExp(r'\s+'));
  final lines = <String>[];
  var current = '';
  for (final word in words) {
    if (word.isEmpty) continue;
    if (current.isEmpty) {
      current = word.length > width ? word.substring(0, width) : word;
    } else if (current.length + 1 + word.length <= width) {
      current = '$current $word';
    } else {
      lines.add(current);
      current = word.length > width ? word.substring(0, width) : word;
    }
  }
  if (current.isNotEmpty) lines.add(current);
  return lines.isEmpty ? [''] : lines;
}
