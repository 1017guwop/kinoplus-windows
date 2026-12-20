class HtmlUtils {
  static final RegExp _numDecEntityRe = RegExp(r'&#(\d+);');
  static final RegExp _numHexEntityRe = RegExp(r'&#x([0-9a-fA-F]+);');
  static final RegExp _htmlTagRe = RegExp(r'<[^>]+>');
  static final RegExp _multiSpaceRe = RegExp(r'\s+');

  static String unescape(String? input) {
    if (input == null || input.isEmpty) return '';
    var s = input
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&ndash;', '–')
        .replaceAll('&mdash;', '—')
        .replaceAll('&hellip;', '...');

    s = s.replaceAllMapped(_numDecEntityRe, (m) {
      final code = int.tryParse(m.group(1) ?? '');
      if (code == null || code <= 0 || code > 0x10FFFF) return m.group(0)!;
      return String.fromCharCode(code);
    });
    s = s.replaceAllMapped(_numHexEntityRe, (m) {
      final code = int.tryParse(m.group(1) ?? '', radix: 16);
      if (code == null || code <= 0 || code > 0x10FFFF) return m.group(0)!;
      return String.fromCharCode(code);
    });
    return s;
  }

  static String stripHtml(String? rawHtml) {
    final noTags = (rawHtml ?? '').replaceAll(_htmlTagRe, ' ');
    return unescape(noTags).replaceAll(_multiSpaceRe, ' ').trim();
  }
}