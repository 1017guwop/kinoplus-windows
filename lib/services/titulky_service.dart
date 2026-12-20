import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import '../models/models.dart';
import 'html_utils.dart';
import 'stream_parser.dart';
import 'subtitle_service.dart';

class TitulkyService {
  static const String baseUrl = 'https://www.titulky.com';
  static const String userAgent =
      'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) '
      'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';

  static final RegExp _logoutMarkerRe =
      RegExp(r'(?:odhl[aá]sit|logout)', caseSensitive: false);
  static final RegExp _trRowRe =
      RegExp(r'<tr\b[^>]*>(.*?)</tr>', caseSensitive: false, dotAll: true);
  static final RegExp _tdCellRe =
      RegExp(r'<td\b[^>]*>(.*?)</td>', caseSensitive: false, dotAll: true);
  static final RegExp _detailLinkRe = RegExp(
    r'''<a\b[^>]*href\s*=\s*["']([^"']*?-(\d+)\.htm[^"']*)["'][^>]*>(.*?)</a>''',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _titleAttrRe =
      RegExp(r'''title\s*=\s*["']([^"']+)["']''', caseSensitive: false);
  static final RegExp _idownHrefRe = RegExp(
    r'''(?:href|src)\s*=\s*["']([^"']*idown\.php[^"']*)["']''',
    caseSensitive: false,
  );
  static final RegExp _metaRefreshRe = RegExp(
    r'''<meta[^>]+http-equiv\s*=\s*["']?refresh["']?[^>]+content\s*=\s*["'][^"']*url=([^"'>\s]+)["']''',
    caseSensitive: false,
  );
  static final RegExp _skMarkerRe = RegExp(
    r'(?:slovak|sloven[sš]tina|/sk\.gif|flag_sk|\bsk\b)',
    caseSensitive: false,
  );
  static final RegExp _digitsOnlyRe = RegExp(r'^\d[\d\s\.,]*$');

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 12),
      headers: {
        'User-Agent': userAgent,
        'Accept-Language': 'cs-CZ,cs;q=0.9,sk;q=0.8',
      },
    ),
  );

  final Map<String, String> _cookies = {};
  String _credFingerprint = '';
  bool _loggedIn = false;

  String _fingerprint(String user, String pass) =>
      sha256.convert(utf8.encode('$user\x00$pass')).toString();

  void clearSession() {
    _cookies.clear();
    _credFingerprint = '';
    _loggedIn = false;
  }

  void _mergeCookies(List<String>? setCookies) {
    if (setCookies == null) return;
    for (final line in setCookies) {
      final part = line.split(';').first.trim();
      final eq = part.indexOf('=');
      if (eq > 0) {
        final name = part.substring(0, eq).trim();
        final val = part.substring(eq + 1).trim();
        if (name.isNotEmpty) _cookies[name] = val;
      }
    }
  }

  static String _decodeHtmlBytes(Uint8List bytes) {
    try {
      final txt = utf8.decode(bytes, allowMalformed: false);
      if (txt.toLowerCase().contains('windows-1250') ||
          txt.toLowerCase().contains('cp1250')) {
        return SubtitleService.decodeCp1250(bytes);
      }
      return txt;
    } catch (_) {
      return SubtitleService.decodeCp1250(bytes);
    }
  }

  Future<(int, Map<String, List<String>>, Uint8List, String)> _request(
    String method,
    String url, {
    Map<String, dynamic>? formData,
    Map<String, String>? headers,
  }) async {
    var curUrl = url;
    var curMethod = method.toUpperCase();
    dynamic bodyData;

    if (formData != null) {
      bodyData = formData.entries
          .map((e) =>
              '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value.toString())}')
          .join('&');
    }

    for (int hop = 0; hop <= 5; hop++) {
      final reqHeaders = <String, String>{
        'User-Agent': userAgent,
        'Referer': '$baseUrl/',
        ...?headers,
      };
      if (_cookies.isNotEmpty) {
        reqHeaders['Cookie'] =
            _cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
      }
      if (bodyData != null) {
        reqHeaders['Content-Type'] =
            'application/x-www-form-urlencoded; charset=UTF-8';
      }

      final resp = await _dio.request<List<int>>(
        curUrl,
        data: bodyData,
        options: Options(
          method: curMethod,
          headers: reqHeaders,
          followRedirects: false,
          responseType: ResponseType.bytes,
          validateStatus: (s) => s != null && s < 600,
        ),
      );

      _mergeCookies(resp.headers['set-cookie']);
      final status = resp.statusCode ?? 0;

      if (status >= 300 && status < 400 && hop < 5) {
        final loc = resp.headers.value('location');
        if (loc != null && loc.isNotEmpty) {
          curUrl = Uri.parse(curUrl).resolve(loc).toString();
          if (status == 301 || status == 302 || status == 303) {
            curMethod = 'GET';
            bodyData = null;
          }
          continue;
        }
      }

      final bytes = Uint8List.fromList(resp.data ?? const []);
      return (status, resp.headers.map, bytes, curUrl);
    }
    throw Exception('Titulky.com: příliš mnoho přesměrování.');
  }

  Future<bool> ensureLoggedIn(
    AppSettings settings, {
    bool forceRefresh = false,
  }) async {
    final user = settings.titulkyUsername.trim();
    final pass = settings.titulkyPassword;
    if (user.isEmpty || pass.isEmpty) return false;

    final fp = _fingerprint(user, pass);
    if (!forceRefresh && _loggedIn && _credFingerprint == fp) {
      return true;
    }

    clearSession();
    _credFingerprint = fp;

    // 1. Získat úvodní cookies
    await _request('GET', '$baseUrl/');

    // 2. Odeslat přihlášení
    final (status, _, respBytes, _) = await _request(
      'POST',
      '$baseUrl/',
      formData: {
        'Login': user,
        'Password': pass,
        'foreverlog': '1',
        'prihlasit': 'Přihlásit',
      },
    );

    if (status >= 400) {
      throw Exception('Titulky.com odpověděly chybou HTTP $status.');
    }

    final html = _decodeHtmlBytes(respBytes);
    if (_logoutMarkerRe.hasMatch(html)) {
      _loggedIn = true;
      return true;
    }

    // Ověření přes hlavní stránku po přesměrování
    final (_, _, homeBytes, _) = await _request('GET', '$baseUrl/');
    final homeHtml = _decodeHtmlBytes(homeBytes);
    if (_logoutMarkerRe.hasMatch(homeHtml)) {
      _loggedIn = true;
      return true;
    }

    clearSession();
    return false;
  }

  Future<Map<String, dynamic>> verifyAccount(AppSettings settings) async {
    if (!settings.hasTitulkyCreds) {
      throw Exception('Zadejte uživatelské jméno a heslo pro Titulky.com.');
    }
    final ok = await ensureLoggedIn(settings, forceRefresh: true);
    if (!ok) {
      return {
        'ok': false,
        'info': 'Neplatné jméno nebo heslo na Titulky.com',
      };
    }
    return {
      'ok': true,
      'info': 'Přihlášeno (${settings.titulkyUsername.trim()})',
    };
  }

  Future<List<TitulkyItem>> searchSubtitles(
    AppSettings settings,
    String query, {
    int? season,
    int? episode,
  }) async {
    var effectiveQ = StreamParser.cleanWebshareQuery(query);
    if (effectiveQ.isEmpty) return [];

    if (season != null &&
        episode != null &&
        !RegExp(r'S\d{1,2}E\d{1,2}', caseSensitive: false)
            .hasMatch(effectiveQ)) {
      final code =
          'S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}';
      effectiveQ = '$effectiveQ $code';
    }

    if (settings.hasTitulkyCreds) {
      try {
        await ensureLoggedIn(settings);
      } catch (_) {}
    }

    final searchUrl =
        '$baseUrl/?Fulltext=${Uri.encodeQueryComponent(effectiveQ)}';
    final (status, _, bytes, _) = await _request('GET', searchUrl);
    if (status >= 400) {
      throw Exception('Titulky.com vyhledávání selhalo (HTTP $status).');
    }

    final html = _decodeHtmlBytes(bytes);
    return _parseSearchHtml(html);
  }

  List<TitulkyItem> _parseSearchHtml(String html) {
    final results = <TitulkyItem>[];
    final seenIds = <String>{};

    for (final rowM in _trRowRe.allMatches(html)) {
      final rowHtml = rowM.group(1) ?? '';
      final linkM = _detailLinkRe.firstMatch(rowHtml);
      if (linkM == null) continue;

      final rawHref = HtmlUtils.unescape(linkM.group(1) ?? '').trim();
      final subId = (linkM.group(2) ?? '').trim();
      final titleText = HtmlUtils.stripHtml(linkM.group(3) ?? '');
      if (subId.isEmpty || titleText.isEmpty || !seenIds.add(subId)) continue;

      final detailUrl = Uri.parse('$baseUrl/').resolve(rawHref).toString();
      final cells = _tdCellRe
          .allMatches(rowHtml)
          .map((m) => m.group(1) ?? '')
          .toList();

      String releaseName = '';
      final titleAttrM = _titleAttrRe.firstMatch(linkM.group(0) ?? '');
      if (titleAttrM != null) {
        releaseName = HtmlUtils.unescape(titleAttrM.group(1)).trim();
      }
      if (releaseName.isEmpty && cells.length >= 2) {
        final c1 = HtmlUtils.stripHtml(cells[1]);
        if (c1.isNotEmpty && c1 != titleText) releaseName = c1;
      }

      String downloads = '';
      String author = '';
      for (final cell in cells.skip(1)) {
        final plain = HtmlUtils.stripHtml(cell);
        if (plain.isEmpty) continue;
        final cleanedNum = plain.replaceAll(RegExp(r'[xX\s]'), '');
        if (downloads.isEmpty &&
            _digitsOnlyRe.hasMatch(cleanedNum) &&
            cleanedNum.length <= 7) {
          downloads = plain;
        } else if (author.isEmpty &&
            cell.toLowerCase().contains('uzivatel') ||
            cell.toLowerCase().contains('author')) {
          author = plain;
        }
      }
      if (author.isEmpty && cells.length >= 6) {
        author = HtmlUtils.stripHtml(cells.last);
      }

      final lang = _skMarkerRe.hasMatch(rowHtml) ? 'SK' : 'CZ';

      results.add(TitulkyItem(
        id: subId,
        title: titleText,
        releaseName: releaseName,
        downloads: downloads,
        author: author,
        language: lang,
        detailUrl: detailUrl,
      ));

      if (results.length >= 30) break;
    }

    return results;
  }

  Future<String> downloadAndSaveSubtitle(
    AppSettings settings,
    TitulkyItem item,
  ) async {
    if (!settings.hasTitulkyCreds) {
      throw Exception(
          'Pro stažení titulků z Titulky.com zadejte přihlášení v Nastavení účtu.');
    }

    final ok = await ensureLoggedIn(settings);
    if (!ok) {
      throw Exception('Přihlášení na Titulky.com se nezdařilo.');
    }

    // 1. Načíst detail titulků pro nalezení idown.php odkazu
    final (detStatus, _, detBytes, _) = await _request('GET', item.detailUrl);
    if (detStatus >= 400) {
      throw Exception('Nepodařilo se otevřít stránku titulků (HTTP $detStatus).');
    }
    final detHtml = _decodeHtmlBytes(detBytes);
    final idownM = _idownHrefRe.firstMatch(detHtml);
    final firstDownloadUrl = idownM != null
        ? Uri.parse(item.detailUrl)
            .resolve(HtmlUtils.unescape(idownM.group(1)!))
            .toString()
        : '$baseUrl/idown.php?id=${item.id}';

    // 2. Stáhnout soubor (případně následovat mezikrok idown.php / meta refresh)
    var (dlStatus, dlHeaders, dlBytes, dlFinalUrl) = await _request(
      'GET',
      firstDownloadUrl,
      headers: {'Referer': item.detailUrl},
    );

    for (int step = 0; step < 3; step++) {
      final ct = (dlHeaders['content-type']?.first ?? '').toLowerCase();
      final isZip = dlBytes.length >= 4 &&
          dlBytes[0] == 0x50 &&
          dlBytes[1] == 0x4B;
      if (!isZip && ct.contains('text/html')) {
        final interHtml = _decodeHtmlBytes(dlBytes);
        final metaM = _metaRefreshRe.firstMatch(interHtml);
        final nextIduM = _idownHrefRe.firstMatch(interHtml);
        String? nextUrl;
        if (metaM != null) {
          nextUrl = Uri.parse(dlFinalUrl)
              .resolve(HtmlUtils.unescape(metaM.group(1)!))
              .toString();
        } else if (nextIduM != null) {
          nextUrl = Uri.parse(dlFinalUrl)
              .resolve(HtmlUtils.unescape(nextIduM.group(1)!))
              .toString();
        }
        if (nextUrl != null && nextUrl != dlFinalUrl) {
          await Future.delayed(const Duration(milliseconds: 300));
          (dlStatus, dlHeaders, dlBytes, dlFinalUrl) = await _request(
            'GET',
            nextUrl,
            headers: {'Referer': dlFinalUrl},
          );
          continue;
        }
      }
      break;
    }

    if (dlStatus >= 400 || dlBytes.isEmpty) {
      throw Exception('Stažení souboru titulků selhalo (HTTP $dlStatus).');
    }

    Uint8List subBytes = dlBytes;
    var ext = 'srt';

    // 3. Rozbalit ZIP archiv, pokud Titulky.com vrátily .zip
    if (dlBytes.length >= 4 && dlBytes[0] == 0x50 && dlBytes[1] == 0x4B) {
      final archive = ZipDecoder().decodeBytes(dlBytes);
      ArchiveFile? bestFile;
      for (final file in archive.files) {
        if (!file.isFile) continue;
        final nameLow = file.name.toLowerCase();
        if (nameLow.contains('__macosx')) continue;
        if (nameLow.endsWith('.srt') ||
            nameLow.endsWith('.vtt') ||
            nameLow.endsWith('.sub')) {
          if (bestFile == null ||
              (nameLow.endsWith('.srt') &&
                  !bestFile.name.toLowerCase().endsWith('.srt')) ||
              file.size > bestFile.size) {
            bestFile = file;
          }
        }
      }
      if (bestFile == null) {
        throw Exception('ZIP archiv neobsahuje žádný soubor .srt nebo .vtt.');
      }
      final rawContent = bestFile.content;
      if (rawContent is List<int>) {
        subBytes = Uint8List.fromList(rawContent);
      }
      if (bestFile.name.toLowerCase().endsWith('.vtt')) {
        ext = 'vtt';
      }
    }

    // 4. Dekódovat (Windows-1250 / UTF-8) a uložit jako čisté UTF-8 do tempu
    final text = SubtitleService.decodeSubtitleBytes(subBytes);
    if (text.trim().isEmpty || text.trimLeft().toLowerCase().startsWith('<!doctype')) {
      throw Exception(
          'Titulky.com vrátily neplatný obsah (zkontrolujte denní limit nebo přihlášení).');
    }
    if (text.trimLeft().toUpperCase().startsWith('WEBVTT')) {
      ext = 'vtt';
    }

    final tempDir = await getTemporaryDirectory();
    final outPath =
        '${tempDir.path}/titulky_${item.id}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    final outFile = File(outPath);
    await outFile.writeAsString(text, encoding: utf8, flush: true);
    return outFile.path;
  }
}