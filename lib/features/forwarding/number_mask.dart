/// Replaces every number of 4 or more digits with `****`, the same rule the board applies for
/// `display.mask_numbers` (protocol.md §5): a number is a run of ASCII digits where a single `.` or
/// `,` between two digits keeps the run going, so `1,234,567` is one number and `123` stays.
String maskNumbers(String text) {
  bool digit(int i) => i < text.length && text.codeUnitAt(i) >= 0x30 && text.codeUnitAt(i) <= 0x39;
  bool separator(int i) => i < text.length && (text[i] == '.' || text[i] == ',');

  final out = StringBuffer();
  var i = 0;
  while (i < text.length) {
    if (!digit(i)) {
      out.writeCharCode(text.codeUnitAt(i++));
      continue;
    }
    var j = i;
    var digits = 0;
    while (true) {
      while (digit(j)) {
        j++;
        digits++;
      }
      if (separator(j) && digit(j + 1)) {
        j++;
      } else {
        break;
      }
    }
    out.write(digits >= 4 ? '****' : text.substring(i, j));
    i = j;
  }
  return out.toString();
}
