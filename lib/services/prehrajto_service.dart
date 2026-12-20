import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../models/models.dart';
import 'html_utils.dart';
import 'storage_service.dart';
import 'stream_parser.dart';

class PrehrajtoService {
  static const String baseUrl = 'https://prehraj.to';
  static const String userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
      'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const int _cookieTtlSec = 6 * 3600;

  static final RegExp _aTagRe =
      RegExp(r'<a\b([^>]*)>(.*?)</a>', caseSensitive: false, dotAll: true);
  static final RegExp _hrefRe = RegExp(
      r'''href\s*=\s*(?:["']([^"']*)["']|([^\s>]+))''',
      caseSensitive: false);
  static final RegExp _headerLinksRe = RegExp(
    r'''<ul\b[^>]*class\s*=\s*["'][^"']*header__links[^"']*["'][^>]*>(.*?)</ul>''',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _colorGreenRe = RegExp(
    r'''<span\b[^>]*class\s*=\s*["'][^"']*color-green[^"']*["'][^>]*>(.*?)</span>''',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _linkCardRe = RegExp(
    r'''<a\b(?=[^>]*class\s*=\s*["'][^"']*video--link[^"']*["'])(?=[^>]*href\s*=\s*["']([^"']+)["'])[^>]*>(.*?)</a>''',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _titleTagRe = RegExp(
    r'''<h3\b[^>]*class\s*=\s*["'][^"']*video__title[^"']*["'][^>]*>(.*?)</h3>''',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _sizeTagRe = RegExp(
    r'''<div\b[^>]*class\s*=\s*["'][^"']*video__tag--size[^"']*["'][^>]*>(.*?)</div>''',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _sizeValueRe = RegExp(
      r'([\d.,]+)\s*(TB|GB|GiB|MB|MiB|KB|KiB|B)\b',
      caseSensitive: false);
  static final RegExp _scriptTagRe = RegExp(
      r'<script\b[^>]*>(.*?)</script>',
      caseSensitive: false,
      dotAll: true);
  static final RegExp _sourcesVarRe = RegExp(
    r'(?:var\s+)?sources\s*[:=]\s*(\[.*?\])(?:\s*;|\s*,|\s*\n)',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _sourceTagRe =
      RegExp(r'<source\b([^>]*)>', caseSensitive: false, dotAll: true);
  static final List<RegExp> _videoPatterns = [
    RegExp(r'''file\s*:\s*["']([^"']+\.(?:mp4|mkv|avi|m3u8|ts)[^"']*)["']''',
        caseSensitive: false),
    RegExp(r'''src\s*:\s*["']([^"']+\.(?:mp4|mkv|avi|m3u8|ts)[^"']*)["']''',
        caseSensitive: false),
    RegExp(r'"file"\s*:\s*"([^"]+\.(?:mp4|mkv|avi|m3u8|ts)[^"]*)"',
        caseSensitive: false),
    RegExp(
        r'''<source[^>]+src=["']([^"']+\.(?:mp4|mkv|avi|m3u8|ts)[^"']*)["']''',
        caseSensitive: false),
    RegExp(
        r'''["']?(https?://[^"'>\s]+\.(?:mp4|mkv|avi|m3u8|ts)(?:\?[^"'>\s]*)?)["']?''',
        caseSensitive: false),
  ];
  static final RegExp _tracksVarRe = RegExp(
      r'var\s+tracks\s*=\s*(\[.*?\])\s*;',
      caseSensitive: false,
      dotAll: true);
  static final RegExp _videoLinkHrefRe = RegExp(
    r'''<a\b[^>]*class\s*=\s*["'][^"']*video--link[^"']*["'][^>]*href\s*=\s*["']([^"']+)["']''',
    caseSensitive: false,
  );
  static final RegExp _res4kRe = RegExp(r'\b(?:2160p?|4k|uhd)\b');
  static final RegExp _res1440Re = RegExp(r'\b1440p?\b');
  static final RegExp _res1080Re = RegExp(r'\b1080p?\b');
  static final RegExp _res720Re = RegExp(r'\b720p?\b');
  static final RegExp _res480Re = RegExp(r'\b480p?\b');
  static final RegExp _res360Re = RegExp(r'\b360p?\b');
  static final RegExp _resNumRe = RegExp(r'\b(\d{3,4})p\b');
  static final RegExp _jsKeysRe =
      RegExp(r'([{,]\s*)([A-Za-z_][A-Za-z0-9_]*)\s*:');
  static final RegExp _jsSingleQRe = RegExp(r"'([^'\\]*(?:\\.[^'\\]*)*)'");
  static final RegExp _jsTrailingCommaRe = RegExp(r',\s*([\]}])');
  static final RegExp _objBlockRe = RegExp(r'\{([^{}]+)\}', dotAll: true);
  static final RegExp _objFileRe = RegExp(
      r'''["']?(?:file|src|url)["']?\s*:\s*["']([^"']+)["']''',
      caseSensitive: false);
  static final RegExp _objLabelRe = RegExp(
      r'''["']?(?:label|res|quality|size)["']?\s*:\s*["']([^"']*)["']''',
      caseSensitive: false);
  static final RegExp _trackSrcRe =
      RegExp(r'''["']?src["']?\s*:\s*["']([^"']+)["']''');
  static final RegExp _trackLabelRe =
      RegExp(r'''["']?label["']?\s*:\s*["']([^"']*)["']''');
  static final RegExp _trackLangRe =
      RegExp(r'''["']?srclang["']?\s*:\s*["']([^"']*)["']''');
  static final RegExp _hasSourcesRe = RegExp(r'(?:var\s+)?sources\s*[:=]\s*\[');
  static final RegExp _attrSrcRe =
      RegExp(r'''src\s*=\s*["']([^"']+)["']''', caseSensitive: false);
  static final RegExp _attrLabelRe = RegExp(
      r'''(?:label|res|title|size)\s*=\s*["']([^"']*)["']''',
      caseSensitive: false);
  static final RegExp _videoSrcTagRe = RegExp(
      r'''<video\b[^>]*src\s*=\s*["']([^"']+)["']''',
      caseSensitive: false);
  static final RegExp _isoDateAttrRe =
      RegExp(r'(\d{4}-\d{2}-\d{2}(?:[T\s]\d{2}:\d{2}(?::\d{2})?)?)');

  final StorageService _storage;
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(milliseconds: 3500),
      receiveTimeout: const Duration(seconds: 6),
      sendTimeout: const Duration(seconds: 6),
      headers: {
        'User-Agent': userAgent,
        'Accept-Language': 'cs,sk;q=0.9,en;q=0.8',
      },
    ),
  );

  Map<String, dynamic>? _memSession;

  PrehrajtoService(this._storage);

  String _credFingerprint(String email, String password) =>
      sha256.convert(utf8.encode('$email\x00$password')).toString();

  Map<String, dynamic>? _loadSession(String email, String password) {
    final fp = _credFingerprint(email, password);
    final raw = _memSession ?? _storage.loadPrehrajtoSession();
    if (raw == null || raw['cred'] != fp) return null;
    final ts = (raw['timestamp'] as num?)?.toInt() ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (now - ts > _cookieTtlSec) return null;
    final cookies = raw['cookies'];
    if (cookies is! Map) return null;
    return {
      'cred': fp,
      'timestamp': ts,
      'cookies': cookies.map((k, v) => MapEntry(k.toString(), v.toString())),
      'logged_in': raw['logged_in'] == true,
      'premium': raw['premium'] == true,
      'status_text': (raw['status_text'] ?? '').toString(),
    };
  }

  Future<void> _saveSession(
    String email,
    String password,
    Map<String, String> cookies,
    bool loggedIn,
    bool premium,
    String statusText,
  ) async {
    final data = {
      'cred': _credFingerprint(email, password),
      'timestamp': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'cookies': cookies,
      'logged_in': loggedIn,
      'premium': premium,
      'status_text': statusText,
    };
    _memSession = data;
    await _storage.savePrehrajtoSession(data);
  }

  Future<void> clearSession() async {
    _memSession = null;
    await _storage.savePrehrajtoSession(null);
  }

  void _mergeSetCookies(
    List<String>? setCookieHeaders,
    Map<String, String> jar,
  ) {
    if (setCookieHeaders == null) return;
    for (final line in setCookieHeaders) {
      final firstPart = line.split(';').first.trim();
      final eq = firstPart.indexOf('=');
      if (eq > 0) {
        final name = firstPart.substring(0, eq).trim();
        final val = firstPart.substring(eq + 1).trim();
        if (name.isNotEmpty) jar[name] = val;
      }
    }
  }

  Future<
      (
        int,
        Map<String, List<String>>,
        Uint8List,
        Map<String, String>,
        String
      )> requestEx(
    String method,
    String url, {
    dynamic data,
    Map<String, String>? cookies,
    Map<String, String>? headers,
    bool allowRedirects = true,
    Duration? timeout,
    bool streamProbe = false,
  }) async {
    final jar = Map<String, String>.from(cookies ?? const {});
    var currentUrl = url;
    var currentMethod = method.toUpperCase();
    dynamic currentData = data;

    for (int hop = 0; hop <= 5; hop++) {
      final reqHeaders = <String, String>{
        'User-Agent': userAgent,
        'Accept-Language': 'cs,sk;q=0.9,en;q=0.8',
        ...?headers,
      };
      if (jar.isNotEmpty) {
        reqHeaders['Cookie'] =
            jar.entries.map((e) => '${e.key}=${e.value}').join('; ');
      }
      if (currentData is Map<String, dynamic>) {
        reqHeaders.putIfAbsent('Content-Type',
            () => 'application/x-www-form-urlencoded; charset=UTF-8');
        currentData = currentData.entries
            .map((e) =>
                '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value.toString())}')
            .join('&');
      }

      if (streamProbe) {
        final resp = await _dio.request<ResponseBody>(
          currentUrl,
          data: currentData,
          options: Options(
            method: currentMethod,
            headers: reqHeaders,
            followRedirects: false,
            receiveTimeout: timeout,
            sendTimeout: timeout,
            responseType: ResponseType.stream,
            validateStatus: (s) => s != null && s < 600,
          ),
        );
        _mergeSetCookies(resp.headers['set-cookie'], jar);
        final status = resp.statusCode ?? 0;
        try {
          await resp.data?.stream.listen((_) {}).cancel();
        } catch (_) {}

        if (allowRedirects && status >= 300 && status < 400 && hop < 5) {
          final loc = resp.headers.value('location');
          if (loc != null && loc.isNotEmpty) {
            currentUrl = Uri.parse(currentUrl).resolve(loc).toString();
            if (status == 301 || status == 302 || status == 303) {
              currentMethod = 'GET';
              currentData = null;
            }
            continue;
          }
        }
        return (status, resp.headers.map, Uint8List(0), jar, currentUrl);
      } else {
        final resp = await _dio.request<List<int>>(
          currentUrl,
          data: currentData,
          options: Options(
            method: currentMethod,
            headers: reqHeaders,
            followRedirects: false,
            receiveTimeout: timeout,
            sendTimeout: timeout,
            responseType: ResponseType.bytes,
            validateStatus: (s) => s != null && s < 600,
          ),
        );
        _mergeSetCookies(resp.headers['set-cookie'], jar);
        final status = resp.statusCode ?? 0;

        if (allowRedirects && status >= 300 && status < 400 && hop < 5) {
          final loc = resp.headers.value('location');
          if (loc != null && loc.isNotEmpty) {
            currentUrl = Uri.parse(currentUrl).resolve(loc).toString();
            if (status == 301 || status == 302 || status == 303) {
              currentMethod = 'GET';
              currentData = null;
            }
            continue;
          }
        }
        final bytes = Uint8List.fromList(resp.data ?? const []);
        return (status, resp.headers.map, bytes, jar, currentUrl);
      }
    }
    throw Exception('Přehraj.to: příliš mnoho přesměrování.');
  }

  (bool, bool, String) _parseAccountHtml(String htmlText) {
    var loggedIn = false;
    for (final m in _aTagRe.allMatches(htmlText)) {
      final attrs = m.group(1) ?? '';
      final inner = HtmlUtils.stripHtml(m.group(2) ?? '').toLowerCase();
      final hrefM = _hrefRe.firstMatch(attrs);
      final href = ((hrefM?.group(1) ?? hrefM?.group(2) ?? '')).toLowerCase();
      if (href.contains('logout') ||
          href.contains('odhlas') ||
          inner.contains('odhlás') ||
          inner.contains('odhlas')) {
        loggedIn = true;
        break;
      }
    }

    var premium = false;
    var statusText = '';
    final linksM = _headerLinksRe.firstMatch(htmlText);
    if (linksM != null) {
      final greenM = _colorGreenRe.firstMatch(linksM.group(1) ?? '');
      if (greenM != null) {
        premium = true;
        loggedIn = true;
        statusText = HtmlUtils.stripHtml(greenM.group(1) ?? '');
      }
    }
    return (loggedIn, premium, statusText);
  }

  Future<Map<String, dynamic>> login(
    String email,
    String password, {
    Duration? timeout,
  }) async {
    final (_, _, _, c1, _) =
        await requestEx('GET', '$baseUrl/', timeout: timeout);

    final (_, _, _, c2, _) = await requestEx(
      'POST',
      '$baseUrl/?frm=loginDialog-login-loginForm',
      data: {
        'password': password,
        'email': email,
        'remember_login': 'on',
        'login': 'Prihlásiť sa',
        '_do': 'loginDialog-login-loginForm-submit',
      },
      cookies: c1,
      headers: const {
        'X-Requested-With': 'XMLHttpRequest',
        'Accept': 'application/json',
      },
      timeout: timeout,
    );

    final (_, _, body, c3, _) = await requestEx(
      'POST',
      '$baseUrl/',
      data: '',
      cookies: c2,
      timeout: timeout,
    );

    final htmlText = utf8.decode(body, allowMalformed: true);
    final (loggedIn, premium, statusText) = _parseAccountHtml(htmlText);
    return {
      'logged_in': loggedIn,
      'premium': premium,
      'status_text': statusText,
      'cookies': c3,
    };
  }

  Future<Map<String, dynamic>?> ensureSession(
    AppSettings settings, {
    bool forceRefresh = false,
    Duration? timeout,
  }) async {
    if (!settings.hasPrehrajtoCreds) return null;
    final email = settings.prehrajtoEmail.trim();
    final password = settings.prehrajtoPassword;

    if (!forceRefresh) {
      final cached = _loadSession(email, password);
      if (cached != null &&
          ((cached['logged_in'] == true) || (cached['premium'] == true)) &&
          (cached['cookies'] as Map).isNotEmpty) {
        return cached;
      }
    }

    try {
      final status = await login(email, password, timeout: timeout);
      if (status['logged_in'] == true || status['premium'] == true) {
        await _saveSession(
          email,
          password,
          Map<String, String>.from(status['cookies'] as Map),
          status['logged_in'] == true,
          status['premium'] == true,
          (status['status_text'] ?? '').toString(),
        );
        return status;
      }
      await clearSession();
    } catch (_) {}
    return null;
  }

  Future<Map<String, dynamic>> verifyAccount(AppSettings settings) async {
    final email = settings.prehrajtoEmail.trim();
    final password = settings.prehrajtoPassword;
    if (email.isEmpty || password.isEmpty) {
      throw Exception(
          'Nejprve zadejte e-mail a heslo pro Přehraj.to v nastavení.');
    }
    await clearSession();
    final status = await login(email, password);
    final cookies = Map<String, String>.from(status['cookies'] as Map);
    if (status['premium'] == true) {
      final info = (status['status_text'] as String).isNotEmpty
          ? status['status_text'] as String
          : 'Aktivní';
      await _saveSession(email, password, cookies, true, true, info);
      return {
        'ok': true,
        'logged_in': true,
        'premium': true,
        'email': email,
        'info': 'Premium aktivní ($info)',
      };
    }
    if (status['logged_in'] == true) {
      await _saveSession(email, password, cookies, true, false, '');
      return {
        'ok': true,
        'logged_in': true,
        'premium': false,
        'email': email,
        'info': 'Přihlášeno (bez aktivního Premium)',
      };
    }
    return {
      'ok': false,
      'logged_in': false,
      'premium': false,
      'email': email,
      'info': 'Neplatné přihlašovací údaje',
    };
  }

  static int parseSizeBytes(String sizeText) {
    final m = _sizeValueRe.firstMatch(sizeText);
    if (m == null) return 0;
    final numVal = double.tryParse(m.group(1)!.replaceAll(',', '.')) ?? 0.0;
    final unit = m.group(2)!.toUpperCase();
    const mult = {
      'B': 1,
      'KB': 1024,
      'KIB': 1024,
      'MB': 1024 * 1024,
      'MIB': 1024 * 1024,
      'GB': 1024 * 1024 * 1024,
      'GIB': 1024 * 1024 * 1024,
      'TB': 1024 * 1024 * 1024 * 1024,
    };
    return (numVal * (mult[unit] ?? 1)).round();
  }

  static DateTime? _extractDateFromCard(String innerHtml) {
    final m = _isoDateAttrRe.firstMatch(innerHtml);
    if (m == null) return null;
    return DateTime.tryParse(m.group(1)!.replaceFirst(' ', 'T'));
  }

  static List<RawFileEntry> parseSearchResults(String htmlText) {
    final results = <RawFileEntry>[];
    final seenPaths = <String>{};

    for (final m in _linkCardRe.allMatches(htmlText)) {
      final href = HtmlUtils.unescape((m.group(1) ?? '').trim());
      final inner = m.group(2) ?? '';
      final tm = _titleTagRe.firstMatch(inner);
      if (href.isEmpty || tm == null) continue;
      final title = HtmlUtils.stripHtml(tm.group(1));
      if (title.isEmpty) continue;
      final sm = _sizeTagRe.firstMatch(inner);
      final sizeBytes =
          sm != null ? parseSizeBytes(HtmlUtils.stripHtml(sm.group(1))) : 0;
      var ptPath = Uri.tryParse(href)?.path ?? href;
      if (!ptPath.startsWith('/')) ptPath = '/$ptPath';
      if (!seenPaths.add(ptPath)) continue;
      final normName = StreamParser.allowedVideoExtRe.hasMatch(title)
          ? title
          : '$title.mp4';
      results.add(RawFileEntry(
        ident: ptPath,
        ptPath: ptPath,
        name: normName,
        size: sizeBytes,
        source: 'prehrajto',
        uploadedAt: _extractDateFromCard(inner),
      ));
    }

    if (results.isEmpty) {
      final titles = _titleTagRe
          .allMatches(htmlText)
          .map((m) => HtmlUtils.stripHtml(m.group(1)))
          .toList();
      final sizes = _sizeTagRe
          .allMatches(htmlText)
          .map((m) => parseSizeBytes(HtmlUtils.stripHtml(m.group(1))))
          .toList();
      final hrefs = _videoLinkHrefRe
          .allMatches(htmlText)
          .map((m) => HtmlUtils.unescape((m.group(1) ?? '').trim()))
          .toList();
      final count =
          [titles.length, hrefs.length].reduce((a, b) => a < b ? a : b);
      for (int idx = 0; idx < count; idx++) {
        final title = titles[idx];
        final href = hrefs[idx];
        if (title.isEmpty || href.isEmpty) continue;
        var ptPath = Uri.tryParse(href)?.path ?? href;
        if (!ptPath.startsWith('/')) ptPath = '/$ptPath';
        if (!seenPaths.add(ptPath)) continue;
        final sizeBytes = idx < sizes.length ? sizes[idx] : 0;
        final normName = StreamParser.allowedVideoExtRe.hasMatch(title)
            ? title
            : '$title.mp4';
        results.add(RawFileEntry(
          ident: ptPath,
          ptPath: ptPath,
          name: normName,
          size: sizeBytes,
          source: 'prehrajto',
        ));
      }
    }
    return results;
  }

  List<String> _buildQueries({
    String titleCs = '',
    String titleOriginal = '',
    String year = '',
    String mediaType = 'movie',
    int? season,
    int? episode,
  }) {
    final queries = <String>[];
    final seen = <String>{};
    void add(String q) {
      final norm = StreamParser.stripDiacritics(q)
          .replaceAll(StreamParser.multiSpaceRe, ' ')
          .trim();
      if (norm.length < 2) return;
      if (seen.add(norm.toLowerCase())) queries.add(norm);
    }

    final csClean = StreamParser.cleanWebshareQuery(titleCs);
    final origClean = StreamParser.cleanWebshareQuery(titleOriginal);
    if (mediaType == 'tv' && season != null && episode != null) {
      final epTag =
          'S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}';
      if (csClean.isNotEmpty) add('$csClean $epTag');
      if (origClean.isNotEmpty) add('$origClean $epTag');
    } else {
      if (csClean.isNotEmpty) {
        add(year.isNotEmpty ? '$csClean $year' : csClean);
      }
      if (origClean.isNotEmpty) {
        add(year.isNotEmpty ? '$origClean $year' : origClean);
      }
      if (year.isEmpty && queries.isEmpty) {
        add(csClean.isNotEmpty ? csClean : origClean);
      }
    }
    return queries.take(2).toList();
  }

  Future<List<StreamItem>> searchStreams(
    AppSettings settings, {
    String titleCs = '',
    String titleOriginal = '',
    String year = '',
    String mediaType = 'movie',
    int? season,
    int? episode,
    List<String> altTitles = const [],
    int durationSec = 0,
    String vodDate = '',
  }) async {
    if (!settings.hasPrehrajtoCreds) return [];
    final sessionInfo = await ensureSession(
      settings,
      timeout: const Duration(milliseconds: 2500),
    );
    if (sessionInfo == null) return [];

    final queries = _buildQueries(
      titleCs: titleCs,
      titleOriginal: titleOriginal,
      year: year,
      mediaType: mediaType,
      season: season,
      episode: episode,
    );
    if (queries.isEmpty) return [];

    final cookies = Map<String, String>.from(sessionInfo['cookies'] as Map);

    final rawLists = await Future.wait(
      queries.map((q) async {
        try {
          final url = '$baseUrl/hledej/${Uri.encodeComponent(q)}?vp-page=1';
          final (status, _, body, _, _) = await requestEx(
            'GET',
            url,
            cookies: cookies,
            timeout: const Duration(milliseconds: 2800),
          );
          if (status >= 400) return <RawFileEntry>[];
          return parseSearchResults(utf8.decode(body, allowMalformed: true));
        } catch (_) {
          return <RawFileEntry>[];
        }
      }),
    ).timeout(const Duration(milliseconds: 3500), onTimeout: () => []);

    final rawFiles = <RawFileEntry>[];
    for (final lst in rawLists) {
      rawFiles.addAll(lst);
    }
    if (rawFiles.isEmpty) return [];

    const qualMap = {0: 'Auto', 1: '4K', 2: '1080p', 3: '720p'};
    final prefQuality = qualMap[settings.preferredQuality] ?? 'Auto';

    return StreamParser.filterAndSortStreams(
      rawFiles,
      titleCs: titleCs,
      titleOriginal: titleOriginal,
      year: year,
      mediaType: mediaType,
      season: season,
      episode: episode,
      prefQuality: prefQuality,
      prefLangMode: settings.preferredLanguage,
      checkEpisode: true,
      altTitles: altTitles,
      durationSec: durationSec,
      hideDovi: settings.filterDovi,
      hideHdr: settings.filterHdr,
      vodDate: vodDate,
      prioritizePostVod: settings.prioritizePostVod,
    );
  }

  static int _parseResScore(String labelText, String url) {
    final combined = '$labelText $url'.toLowerCase();
    if (_res4kRe.hasMatch(combined)) return 2160;
    if (_res1440Re.hasMatch(combined)) return 1440;
    if (_res1080Re.hasMatch(combined)) return 1080;
    if (_res720Re.hasMatch(combined)) return 720;
    if (_res480Re.hasMatch(combined)) return 480;
    if (_res360Re.hasMatch(combined)) return 360;
    final m = _resNumRe.firstMatch(combined);
    if (m != null) return int.tryParse(m.group(1) ?? '0') ?? 0;
    return 0;
  }

  static String _normalizeVideoUrl(String? rawUrl) {
    var url = HtmlUtils.unescape((rawUrl ?? '').replaceAll(r'\/', '/').trim());
    if (url.isEmpty) return '';
    if (!(url.startsWith('http://') || url.startsWith('https://'))) {
      url = Uri.parse('$baseUrl/').resolve(url).toString();
    }
    return (url.startsWith('http://') || url.startsWith('https://')) ? url : '';
  }

  static List<(int, int, int, String)> _parseSourcesArray(String scriptText) {
    final candidates = <(int, int, int, String)>[];
    for (final m in _sourcesVarRe.allMatches(scriptText)) {
      final rawBlock = m.group(1)!.trim();
      var items = <dynamic>[];
      try {
        final parsed = jsonDecode(rawBlock);
        if (parsed is List) items = parsed;
      } catch (_) {
        try {
          var jsNorm = rawBlock
              .replaceAllMapped(
                  _jsKeysRe, (km) => '${km.group(1)}"${km.group(2)}":')
              .replaceAllMapped(_jsSingleQRe, (qm) => jsonEncode(qm.group(1)))
              .replaceAllMapped(_jsTrailingCommaRe, (cm) => cm.group(1)!);
          final parsed = jsonDecode(jsNorm);
          if (parsed is List) items = parsed;
        } catch (_) {
          items = [];
        }
      }

      if (items.isEmpty) {
        for (final objM in _objBlockRe.allMatches(rawBlock)) {
          final objTxt = objM.group(1)!;
          final fileM = _objFileRe.firstMatch(objTxt);
          if (fileM == null) continue;
          final lblM = _objLabelRe.firstMatch(objTxt);
          items.add({
            'file': fileM.group(1),
            'label': lblM?.group(1) ?? '',
          });
        }
      }

      for (int idx = 0; idx < items.length; idx++) {
        final entry = items[idx];
        if (entry is! Map) continue;
        final rawUrl =
            (entry['file'] ?? entry['src'] ?? entry['url'] ?? '').toString();
        final normUrl = _normalizeVideoUrl(rawUrl);
        if (normUrl.isEmpty) continue;
        final lbl =
            '${entry['label'] ?? ''} ${entry['res'] ?? ''} ${entry['quality'] ?? ''}'
                .trim();
        final resScore = _parseResScore(lbl, normUrl);
        final mp4Bonus = normUrl.toLowerCase().contains('.mp4') ? 1 : 0;
        candidates.add((resScore, mp4Bonus, idx, normUrl));
      }
    }
    return candidates;
  }

  static String? _extractVideoFromScript(String scriptText) {
    final candidates = _parseSourcesArray(scriptText);
    if (candidates.isNotEmpty) {
      candidates.sort((a, b) {
        if (a.$1 != b.$1) return b.$1.compareTo(a.$1);
        if (a.$2 != b.$2) return b.$2.compareTo(a.$2);
        return b.$3.compareTo(a.$3);
      });
      return candidates.first.$4;
    }

    final fallback = <(int, int, int, String)>[];
    int idx = 0;
    for (final pattern in _videoPatterns) {
      for (final m in pattern.allMatches(scriptText)) {
        final normUrl = _normalizeVideoUrl(m.group(1));
        if (normUrl.isEmpty) continue;
        final resScore = _parseResScore('', normUrl);
        final mp4Bonus = normUrl.toLowerCase().contains('.mp4') ? 1 : 0;
        fallback.add((resScore, mp4Bonus, idx, normUrl));
        idx++;
      }
    }
    if (fallback.isNotEmpty) {
      fallback.sort((a, b) {
        if (a.$1 != b.$1) return b.$1.compareTo(a.$1);
        if (a.$2 != b.$2) return b.$2.compareTo(a.$2);
        return b.$3.compareTo(a.$3);
      });
      return fallback.first.$4;
    }
    return null;
  }

  static List<Map<String, String>> _extractTracksFromHtml(String htmlText) {
    final match = _tracksVarRe.firstMatch(htmlText);
    if (match == null) return [];
    final rawBlock = match.group(1)!.trim();
    var tracks = <dynamic>[];
    try {
      final parsed = jsonDecode(rawBlock);
      if (parsed is List) tracks = parsed;
    } catch (_) {
      try {
        final jsNorm = rawBlock
            .replaceAllMapped(
                _jsKeysRe, (km) => '${km.group(1)}"${km.group(2)}":')
            .replaceAllMapped(_jsSingleQRe, (qm) => jsonEncode(qm.group(1)))
            .replaceAllMapped(_jsTrailingCommaRe, (cm) => cm.group(1)!);
        final parsed = jsonDecode(jsNorm);
        if (parsed is List) tracks = parsed;
      } catch (_) {}
    }

    final out = <Map<String, String>>[];
    for (final item in tracks) {
      if (item is Map && (item['src'] ?? '').toString().isNotEmpty) {
        out.add({
          'src': HtmlUtils.unescape(
              item['src'].toString().replaceAll(r'\/', '/').trim()),
          'label': (item['label'] ?? item['srclang'] ?? '').toString().trim(),
          'srclang': (item['srclang'] ?? '').toString().trim().toLowerCase(),
        });
      }
    }

    if (out.isEmpty) {
      for (final objM in _objBlockRe.allMatches(rawBlock)) {
        final objTxt = objM.group(1)!;
        final srcM = _trackSrcRe.firstMatch(objTxt);
        if (srcM == null) continue;
        final lblM = _trackLabelRe.firstMatch(objTxt);
        final langM = _trackLangRe.firstMatch(objTxt);
        out.add({
          'src': HtmlUtils.unescape(
              srcM.group(1)!.replaceAll(r'\/', '/').trim()),
          'label': (lblM?.group(1) ?? '').trim(),
          'srclang': (langM?.group(1) ?? '').trim().toLowerCase(),
        });
      }
    }
    return out;
  }

  static (String?, String) extractMediaLinks(
    String htmlContent, {
    bool preferCz = true,
  }) {
    final scripts = _scriptTagRe
        .allMatches(htmlContent)
        .map((m) => m.group(1) ?? '')
        .toList();

    String? videoUrl;
    for (final sc in scripts) {
      if (_hasSourcesRe.hasMatch(sc)) {
        videoUrl = _extractVideoFromScript(sc);
        if (videoUrl != null) break;
      }
    }
    if (videoUrl == null) {
      for (final sc in scripts) {
        videoUrl = _extractVideoFromScript(sc);
        if (videoUrl != null) break;
      }
    }
    if (videoUrl == null) {
      final sourceCandidates = <(int, int, int, String)>[];
      int idx = 0;
      for (final sm in _sourceTagRe.allMatches(htmlContent)) {
        final attrs = sm.group(1) ?? '';
        final srcM = _attrSrcRe.firstMatch(attrs);
        if (srcM == null) continue;
        final normUrl = _normalizeVideoUrl(srcM.group(1));
        if (normUrl.isEmpty) continue;
        final lblM = _attrLabelRe.firstMatch(attrs);
        final resScore = _parseResScore(lblM?.group(1) ?? '', normUrl);
        final mp4Bonus = normUrl.toLowerCase().contains('.mp4') ? 1 : 0;
        sourceCandidates.add((resScore, mp4Bonus, idx, normUrl));
        idx++;
      }
      if (sourceCandidates.isNotEmpty) {
        sourceCandidates.sort((a, b) {
          if (a.$1 != b.$1) return b.$1.compareTo(a.$1);
          if (a.$2 != b.$2) return b.$2.compareTo(a.$2);
          return b.$3.compareTo(a.$3);
        });
        videoUrl = sourceCandidates.first.$4;
      }
    }
    if (videoUrl == null) {
      final vidM = _videoSrcTagRe.firstMatch(htmlContent);
      if (vidM != null) videoUrl = _normalizeVideoUrl(vidM.group(1));
    }

    final tracks = _extractTracksFromHtml(htmlContent);
    var subUrl = '';
    if (tracks.isNotEmpty) {
      int trackScore(Map<String, String> tr) {
        final info = StreamParser.stripDiacritics(
                '${tr['srclang'] ?? ''} ${tr['label'] ?? ''}')
            .toLowerCase();
        final isCz = const ['cs', 'cz', 'ces', 'cze', 'cest'].any(info.contains);
        final isSk = const ['sk', 'slk', 'slo', 'sloven'].any(info.contains);
        if (preferCz) return isCz ? 3 : (isSk ? 2 : 1);
        return isSk ? 3 : (isCz ? 2 : 1);
      }

      tracks.sort((a, b) => trackScore(b).compareTo(trackScore(a)));
      subUrl = tracks.first['src'] ?? '';
      if (subUrl.isNotEmpty &&
          !(subUrl.startsWith('http://') || subUrl.startsWith('https://'))) {
        subUrl = Uri.parse('$baseUrl/').resolve(subUrl).toString();
      }
    }
    return (videoUrl, subUrl);
  }

  bool _isLoggedOutHtml(String htmlText, String? extractedVideoUrl) {
    final (loggedIn, _, _) = _parseAccountHtml(htmlText);
    if (loggedIn) return false;
    final low = StreamParser.stripDiacritics(htmlText).toLowerCase();
    final hasLoginMarkers = low.contains('logindialog') ||
        low.contains('header__links') ||
        low.contains('prihlasit') ||
        low.contains('prihlaseni');
    return hasLoginMarkers ||
        extractedVideoUrl == null ||
        extractedVideoUrl.isEmpty;
  }

  Future<(String, String, Map<String, String>)> getStreamInfo(
    AppSettings settings,
    String ptPath,
  ) async {
    if (!settings.hasPrehrajtoCreds) {
      throw Exception(
          'Zdroj Přehraj.to není povolen nebo nemá nastavené přihlášení.');
    }

    var cleanPath = Uri.tryParse(ptPath)?.path ?? ptPath;
    if (!cleanPath.startsWith('/')) cleanPath = '/$cleanPath';
    final cleanUrl = '$baseUrl$cleanPath';

    Future<(String, String, Map<String, String>)> resolveWithSession(
      Map<String, dynamic> sessionInfo, {
      required bool allowRelogin,
    }) async {
      final cookies =
          Map<String, String>.from(sessionInfo['cookies'] as Map? ?? const {});
      final (_, _, pageBytes, respCookies, _) =
          await requestEx('GET', cleanUrl, cookies: cookies);
      cookies.addAll(respCookies);
      final pageHtml = utf8.decode(pageBytes, allowMalformed: true);
      var (videoUrl, subUrl) =
          extractMediaLinks(pageHtml, preferCz: settings.preferCzSubs);

      if (allowRelogin && _isLoggedOutHtml(pageHtml, videoUrl)) {
        await clearSession();
        final fresh = await ensureSession(settings, forceRefresh: true);
        if (fresh != null) {
          return resolveWithSession(fresh, allowRelogin: false);
        }
      }

      try {
        final (dlStatus, dlHeaders, _, dlCookies, dlFinalUrl) = await requestEx(
          'GET',
          '$cleanUrl?do=download',
          cookies: cookies,
          headers: const {'Range': 'bytes=0-1'},
          allowRedirects: true,
          streamProbe: true,
        );
        cookies.addAll(dlCookies);
        final ct = (dlHeaders['content-type']?.first ?? '')
            .split(';')
            .first
            .trim()
            .toLowerCase();
        if ((dlStatus == 200 || dlStatus == 206) &&
            (dlFinalUrl.startsWith('http://') ||
                dlFinalUrl.startsWith('https://')) &&
            !ct.startsWith('text/html')) {
          videoUrl = dlFinalUrl;
        }
      } catch (_) {}

      if (videoUrl == null ||
          videoUrl.isEmpty ||
          !(videoUrl.startsWith('http://') ||
              videoUrl.startsWith('https://'))) {
        throw Exception('Nepodařilo se získat platný stream z Přehraj.to.');
      }
      return (videoUrl, subUrl, cookies);
    }

    final sessionInfo = await ensureSession(settings);
    if (sessionInfo == null) {
      throw Exception('Přihlášení k Přehraj.to se nezdařilo.');
    }

    try {
      return await resolveWithSession(sessionInfo, allowRelogin: true);
    } catch (_) {
      await clearSession();
      final fresh = await ensureSession(settings, forceRefresh: true);
      if (fresh == null) rethrow;
      return resolveWithSession(fresh, allowRelogin: false);
    }
  }
}