import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:xml/xml.dart';

import '../models/models.dart';
import 'storage_service.dart';
import 'stream_parser.dart';

class WebshareService {
  static const String _apiBase = 'https://webshare.cz/api';
  static const String _itoa64 =
      './0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';
  static const String _userAgent = 'KinoPlus-iOS/1.9.0';
  static const Duration _timeout = Duration(seconds: 6);
  static const Duration _probeTimeout = Duration(milliseconds: 2500);

  final StorageService _storage;
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(milliseconds: 3500),
      receiveTimeout: _timeout,
      sendTimeout: _timeout,
      headers: {'User-Agent': _userAgent},
    ),
  );

  final Map<String, String> _tokenMem = {};

  WebshareService(this._storage);

  static String _to64(int value, int count) {
    final out = StringBuffer();
    var v = value;
    for (int i = 0; i < count; i++) {
      out.write(_itoa64[v & 0x3F]);
      v >>= 6;
    }
    return out.toString();
  }

  /// Čistě Dart implementace Unix MD5-Crypt ($1$) 1:1 podle Python verze
  static String md5Crypt(String password, String salt) {
    var s = salt;
    if (s.startsWith(r'$1$')) s = s.substring(3);
    final dollarIdx = s.indexOf(r'$');
    if (dollarIdx >= 0) s = s.substring(0, dollarIdx);
    if (s.length > 8) s = s.substring(0, 8);

    final pwBytes = utf8.encode(password);
    final saltBytes = utf8.encode(s);
    final magic = utf8.encode(r'$1$');

    final altCtx = md5.convert([...pwBytes, ...saltBytes, ...pwBytes]).bytes;
    final ctx = <int>[...pwBytes, ...magic, ...saltBytes];
    final pwLen = pwBytes.length;

    var remaining = pwLen;
    while (remaining > 0) {
      final take = remaining < 16 ? remaining : 16;
      ctx.addAll(altCtx.sublist(0, take));
      remaining -= 16;
    }

    var i = pwLen;
    while (i > 0) {
      if ((i & 1) != 0) {
        ctx.add(0);
      } else if (pwBytes.isNotEmpty) {
        ctx.add(pwBytes[0]);
      }
      i >>= 1;
    }

    var finalDigest = md5.convert(ctx).bytes;

    for (int r = 0; r < 1000; r++) {
      final roundCtx = <int>[];
      roundCtx.addAll((r & 1) != 0 ? pwBytes : finalDigest);
      if (r % 3 != 0) roundCtx.addAll(saltBytes);
      if (r % 7 != 0) roundCtx.addAll(pwBytes);
      roundCtx.addAll((r & 1) != 0 ? finalDigest : pwBytes);
      finalDigest = md5.convert(roundCtx).bytes;
    }

    final rearranged =
        _to64((finalDigest[0] << 16) | (finalDigest[6] << 8) | finalDigest[12], 4) +
            _to64((finalDigest[1] << 16) | (finalDigest[7] << 8) | finalDigest[13], 4) +
            _to64((finalDigest[2] << 16) | (finalDigest[8] << 8) | finalDigest[14], 4) +
            _to64((finalDigest[3] << 16) | (finalDigest[9] << 8) | finalDigest[15], 4) +
            _to64((finalDigest[4] << 16) | (finalDigest[10] << 8) | finalDigest[5], 4) +
            _to64(finalDigest[11], 2);

    return '\$1\$$s\$$rearranged';
  }

  static (String, String) computeWebshareAuth(
    String username,
    String password,
    String salt,
  ) {
    final crypted = md5Crypt(password, salt);
    final passwordHash = sha1.convert(utf8.encode(crypted)).toString();
    final digest =
        md5.convert(utf8.encode('$username:Webshare:$passwordHash')).toString();
    return (passwordHash, digest);
  }

  String _credFingerprint(String username, String password) =>
      sha256.convert(utf8.encode('$username\x00$password')).toString();

  Future<XmlDocument> postWebshare(
    String endpoint,
    Map<String, dynamic> params, {
    Duration? timeout,
  }) async {
    final cleanEp = endpoint.replaceAll(RegExp(r'^/+|/+$'), '');
    final url = '$_apiBase/$cleanEp/';
    final formBody = params.entries
        .map((e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value.toString())}')
        .join('&');

    final resp = await _dio.post<String>(
      url,
      data: formBody,
      options: Options(
        receiveTimeout: timeout ?? _timeout,
        sendTimeout: timeout ?? _timeout,
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
          'Accept': 'text/xml, application/xml, */*',
        },
        responseType: ResponseType.plain,
      ),
    );
    return XmlDocument.parse(resp.data ?? '');
  }

  static String xmlText(XmlElement? parent, String tag, [String def = '']) {
    if (parent == null) return def;
    final el = parent.getElement(tag);
    return el?.innerText.trim() ?? def;
  }

  static int xmlInt(XmlElement? parent, String tag, [int def = 0]) {
    final txt = xmlText(parent, tag, '');
    return int.tryParse(txt) ?? def;
  }

  static DateTime? _parseXmlDate(XmlElement node) {
    for (final tag in const ['inserted', 'created', 'uploaded', 'date']) {
      final raw = xmlText(node, tag);
      if (raw.isEmpty) continue;
      final asInt = int.tryParse(raw);
      if (asInt != null && asInt > 946684800) {
        return DateTime.fromMillisecondsSinceEpoch(asInt * 1000, isUtc: true);
      }
      final parsed = DateTime.tryParse(raw.replaceFirst(' ', 'T'));
      if (parsed != null) return parsed;
    }
    return null;
  }

  static List<RawFileEntry> extractRawFilesFromXml(XmlDocument root) {
    final out = <RawFileEntry>[];
    for (final node in root.findAllElements('file')) {
      final ident = xmlText(node, 'ident');
      final name = xmlText(node, 'name');
      if (ident.isEmpty || name.isEmpty) continue;
      out.add(RawFileEntry(
        ident: ident,
        name: name,
        size: xmlInt(node, 'size', 0),
        password: xmlText(node, 'password', '0'),
        positiveVotes: xmlInt(node, 'positive_votes', 0),
        negativeVotes: xmlInt(node, 'negative_votes', 0),
        type: xmlText(node, 'type', ''),
        source: 'webshare',
        uploadedAt: _parseXmlDate(node),
      ));
    }
    return out;
  }

  static bool isAuthError(String msg) {
    final low = msg.toLowerCase();
    return const [
      'user',
      'token',
      'login',
      'logged',
      'session',
      'auth',
      'wst',
      'unauthorized',
      'not logged',
    ].any(low.contains);
  }

  static bool isVipError(String msg) {
    final low = msg.toLowerCase();
    return const ['vip', 'limit', 'slot', 'premium', 'credit', 'paid']
        .any(low.contains);
  }

  void clearToken(AppSettings settings) {
    final u = settings.webshareUsername.trim();
    final p = settings.websharePassword;
    if (u.isEmpty || p.isEmpty) return;
    _tokenMem.remove(_credFingerprint(u, p));
  }

  Future<String> ensureToken(
    AppSettings settings, {
    bool forceRefresh = false,
    Duration? timeout,
  }) async {
    final username = settings.webshareUsername.trim();
    final password = settings.websharePassword;
    if (username.isEmpty || password.isEmpty) {
      throw Exception('Zadejte přihlašovací údaje Webshare.cz v nastavení.');
    }

    final credHash = _credFingerprint(username, password);
    if (!forceRefresh && (_tokenMem[credHash]?.isNotEmpty ?? false)) {
      return _tokenMem[credHash]!;
    }

    final saltDoc = await postWebshare(
      'salt',
      {'username_or_email': username},
      timeout: timeout,
    );
    final saltRoot = saltDoc.rootElement;
    if (xmlText(saltRoot, 'status').toUpperCase() != 'OK') {
      throw Exception(
          xmlText(saltRoot, 'message', 'Účet Webshare.cz nebyl nalezen.'));
    }
    final salt = xmlText(saltRoot, 'salt');
    if (salt.isEmpty) {
      throw Exception('Server Webshare.cz nevrátil salt pro přihlášení.');
    }

    final (passwordHash, digest) = computeWebshareAuth(username, password, salt);
    final loginDoc = await postWebshare(
      'login',
      {
        'username_or_email': username,
        'password': passwordHash,
        'digest': digest,
        'keep_logged_in': 1,
      },
      timeout: timeout,
    );
    final loginRoot = loginDoc.rootElement;
    if (xmlText(loginRoot, 'status').toUpperCase() != 'OK') {
      throw Exception(xmlText(
          loginRoot, 'message', 'Nesprávné přihlašovací údaje Webshare.cz.'));
    }
    final token = xmlText(loginRoot, 'token');
    if (token.isEmpty) {
      throw Exception('Webshare.cz nevrátil přístupový token (wst).');
    }

    _tokenMem[credHash] = token;
    return token;
  }

  Future<XmlDocument> postWebshareAuth(
    AppSettings settings,
    String endpoint,
    Map<String, dynamic> params,
  ) async {
    var token = await ensureToken(settings);
    var payload = {...params, 'wst': token};
    var doc = await postWebshare(endpoint, payload);
    var root = doc.rootElement;
    if (xmlText(root, 'status').toUpperCase() != 'OK') {
      final msg = xmlText(root, 'message', '');
      if (isAuthError(msg)) {
        token = await ensureToken(settings, forceRefresh: true);
        payload = {...params, 'wst': token};
        doc = await postWebshare(endpoint, payload);
      }
    }
    return doc;
  }

  Future<(bool, int)> checkVipActive(AppSettings settings) async {
    try {
      final doc = await postWebshareAuth(settings, 'user_data', {});
      final root = doc.rootElement;
      if (xmlText(root, 'status').toUpperCase() != 'OK') return (true, 0);
      final isVip = xmlText(root, 'vip', '0') == '1';
      final vipDays = xmlInt(root, 'vip_days', 0);
      return (isVip, vipDays);
    } catch (_) {
      return (true, 0);
    }
  }

  Future<Map<String, dynamic>> verifyAccount(AppSettings settings) async {
    await ensureToken(settings, forceRefresh: true);
    final doc = await postWebshareAuth(settings, 'user_data', {});
    final root = doc.rootElement;
    if (xmlText(root, 'status').toUpperCase() != 'OK') {
      throw Exception(
          xmlText(root, 'message', 'Nepodařilo se ověřit uživatele.'));
    }
    final uname =
        xmlText(root, 'username', settings.webshareUsername.trim());
    final isVip = xmlText(root, 'vip', '0') == '1';
    final vipDays = xmlInt(root, 'vip_days', 0);
    final vipUntil = xmlText(root, 'vip_until', '');
    final infoText = isVip
        ? 'VIP aktivní: zbývá $vipDays dní'
        : 'Účet zdarma (bez aktivního VIP)';
    return {
      'ok': true,
      'username': uname,
      'vip': isVip,
      'vip_days': vipDays,
      'vip_until': vipUntil,
      'info': infoText,
    };
  }

  Future<String> getFileLink(
    AppSettings settings,
    String ident, {
    String downloadType = 'video_stream',
  }) async {
    Future<XmlDocument> requestLink(String wst) => postWebshare('file_link', {
          'ident': ident,
          'wst': wst,
          'download_type': downloadType,
          'force_https': 1,
          'device_uuid': settings.effectiveDeviceUuid,
        });

    var token = await ensureToken(settings);
    var doc = await requestLink(token);
    var root = doc.rootElement;
    var status = xmlText(root, 'status').toUpperCase();
    var streamUrl = xmlText(root, 'link');

    final needsRelogin = status != 'OK' ||
        streamUrl.isEmpty ||
        !(streamUrl.startsWith('http://') || streamUrl.startsWith('https://')) ||
        streamUrl.contains('/300000/');

    if (needsRelogin) {
      clearToken(settings);
      token = await ensureToken(settings, forceRefresh: true);
      doc = await requestLink(token);
      root = doc.rootElement;
      status = xmlText(root, 'status').toUpperCase();
      streamUrl = xmlText(root, 'link');
    }

    if (status != 'OK') {
      final msg = xmlText(root, 'message',
          'Nepodařilo se získat přímý odkaz ze Webshare.cz.');
      if (isVipError(msg)) {
        throw Exception(
            'Váš Webshare.cz VIP účet vypršel nebo není aktivní. Obnovte prosím VIP předplatné.');
      }
      final (isVip, _) = await checkVipActive(settings);
      if (!isVip) {
        throw Exception(
            'Váš Webshare.cz VIP účet vypršel nebo není aktivní. Pro přehrávání v plné kvalitě obnovte VIP.');
      }
      throw Exception(msg);
    }

    if (streamUrl.isEmpty ||
        !(streamUrl.startsWith('http://') || streamUrl.startsWith('https://'))) {
      throw Exception('Neplatná URL adresa z Webshare.cz.');
    }
    if (streamUrl.contains('/300000/')) {
      throw Exception(
          'Webshare.cz vrátil omezený free odkaz (/300000/) – zkontrolujte prosím aktivní VIP předplatné.');
    }
    return streamUrl;
  }

  Future<(bool, String, String, bool)> verifyPlayableStreamUrl(
    String baseUrl, {
    Map<String, String>? extraHeaders,
    String source = 'webshare',
  }) async {
    if (baseUrl.isEmpty ||
        !(baseUrl.startsWith('http://') || baseUrl.startsWith('https://'))) {
      return (false, baseUrl, 'Neplatná URL streamu.', false);
    }

    final reqHeaders = <String, String>{
      'User-Agent':
          'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15',
      ...?extraHeaders,
      'Range': 'bytes=0-1',
    };

    try {
      final resp = await _dio.get<ResponseBody>(
        baseUrl,
        options: Options(
          headers: reqHeaders,
          followRedirects: true,
          maxRedirects: 5,
          receiveTimeout: _probeTimeout,
          sendTimeout: _probeTimeout,
          responseType: ResponseType.stream,
          validateStatus: (s) => s != null && s < 600,
        ),
      );
      try {
        await resp.data?.stream.listen((_) {}).cancel();
      } catch (_) {}

      final status = resp.statusCode ?? 0;
      final finalUrl = resp.realUri.toString();
      final isWs300k = source == 'webshare' &&
          (finalUrl.contains('/300000/') || baseUrl.contains('/300000/'));
      if (isWs300k) {
        return (
          false,
          finalUrl,
          'Webshare.cz vrátil omezený free odkaz (/300000/).',
          true,
        );
      }
      if (status != 200 && status != 206) {
        return (
          false,
          finalUrl,
          'Stream vrátil neplatný HTTP stav $status.',
          false,
        );
      }
      final ct = (resp.headers.value('content-type') ?? '')
          .split(';')
          .first
          .trim()
          .toLowerCase();
      if (ct.startsWith('text/html')) {
        return (
          false,
          finalUrl,
          'Server vrátil HTML stránku místo video streamu.',
          false,
        );
      }
      return (true, finalUrl, '', false);
    } catch (e) {
      final isWs300k =
          source == 'webshare' && baseUrl.contains('/300000/');
      return (false, baseUrl, 'Stream neodpověděl včas: $e', isWs300k);
    }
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
    if (!settings.webshareEnabled) return [];
    var token = await ensureToken(settings);
    final queries = StreamParser.buildWebshareSearchQueries(
      titleCs: titleCs,
      titleOriginal: titleOriginal,
      year: year,
      mediaType: mediaType,
      season: season,
      episode: episode,
      altTitles: altTitles,
    );
    if (queries.isEmpty) return [];

    Future<(String, String, List<RawFileEntry>)> runOne(
      String whatQuery,
      String activeToken,
    ) async {
      final doc = await postWebshare('search', {
        'what': StreamParser.cleanWebshareQuery(whatQuery),
        'limit': 30,
        'offset': 0,
        'sort': 'largest',
        'wst': activeToken,
      });
      final root = doc.rootElement;
      final st = xmlText(root, 'status').toUpperCase();
      if (st != 'OK') {
        return (st, xmlText(root, 'message', ''), <RawFileEntry>[]);
      }
      return (st, '', extractRawFilesFromXml(doc));
    }

    final rawFiles = <RawFileEntry>[];
    var (firstSt, firstMsg, firstFiles) = await runOne(queries[0], token);
    if (firstSt != 'OK' && isAuthError(firstMsg)) {
      token = await ensureToken(settings, forceRefresh: true);
      (firstSt, firstMsg, firstFiles) = await runOne(queries[0], token);
    }
    if (firstSt == 'OK') rawFiles.addAll(firstFiles);

    if (queries.length > 1) {
      final results = await Future.wait(
        queries.skip(1).map((q) async {
          try {
            final (st, _, files) = await runOne(q, token);
            return st == 'OK' ? files : <RawFileEntry>[];
          } catch (_) {
            return <RawFileEntry>[];
          }
        }),
      );
      for (final r in results) {
        rawFiles.addAll(r);
      }
    }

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

  Future<List<MediaItem>> enrichLanguagesParallel(
    AppSettings settings,
    List<MediaItem> items,
  ) async {
    if (items.isEmpty || !settings.hasWebshareCreds) return items;

    final cache = _storage.loadWsBadgeCache();
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final missingIdx = <int>[];
    final out = List<MediaItem>.from(items);

    for (int i = 0; i < out.length; i++) {
      final item = out[i];
      final key = '${item.mediaType}:${item.id}';
      final cached = cache[key];
      if (cached is Map<String, dynamic> &&
          ((cached['expires_at'] as num?)?.toInt() ?? 0) > nowSec) {
        if (cached['none'] == true) {
          out[i] = item.copyWith(langTags: const [], hasCzDub: false);
        } else {
          final tags = StreamParser.sortCatalogLanguageTags(
            List<String>.from((cached['tags'] ?? const []) as List),
          );
          final hasCz = (cached['cz_dub'] == true) || tags.contains('CZ');
          out[i] = item.copyWith(langTags: tags, hasCzDub: hasCz);
        }
      } else {
        missingIdx.add(i);
      }
    }

    if (missingIdx.isEmpty) return out;

    String token;
    try {
      token = await ensureToken(
        settings,
        timeout: const Duration(milliseconds: 1500),
      );
    } catch (_) {
      return out;
    }

    final deadline =
        DateTime.now().add(const Duration(milliseconds: 1600));
    final newEntries = <String, Map<String, dynamic>>{};

    Future<void> probeOne(int idx) async {
      if (DateTime.now().isAfter(deadline)) return;
      final item = out[idx];
      var baseQ = StreamParser.cleanWebshareQuery(
          item.title.isNotEmpty ? item.title : item.originalTitle);
      if (baseQ.length < 2 && item.originalTitle.isNotEmpty) {
        baseQ = StreamParser.cleanWebshareQuery(item.originalTitle);
      }
      final fastQuery = (item.mediaType == 'movie' && item.year.isNotEmpty)
          ? '$baseQ ${item.year}'.trim()
          : baseQ;
      if (fastQuery.length < 2) return;

      try {
        final doc = await postWebshare(
          'search',
          {
            'what': fastQuery,
            'limit': 20,
            'offset': 0,
            'sort': 'largest',
            'wst': token,
          },
          timeout: const Duration(milliseconds: 1500),
        );
        if (xmlText(doc.rootElement, 'status').toUpperCase() != 'OK') return;
        final rawFiles = extractRawFilesFromXml(doc);
        final valid = StreamParser.filterAndSortStreams(
          rawFiles,
          titleCs: item.title,
          titleOriginal: item.originalTitle,
          year: item.year,
          mediaType: item.mediaType,
          checkEpisode: false,
          altTitles: item.altTitles,
          durationSec: item.duration,
          bypassVideoFilters: true,
        );
        final tagSet = <String>{};
        var hasCzDub = false;
        for (final st in valid) {
          if (!hasCzDub) {
            final (czDubFlag, _, _, _) =
                StreamParser.detectLanguageFlags(st.name);
            if (czDubFlag) hasCzDub = true;
          }
          tagSet.addAll(StreamParser.extractCatalogTagsFromFilename(st.name));
        }
        final sortedTags = StreamParser.sortCatalogLanguageTags(tagSet);
        final key = '${item.mediaType}:${item.id}';
        newEntries[key] = {
          'tags': sortedTags,
          'none': sortedTags.isEmpty,
          'cz_dub': hasCzDub,
          'expires_at': nowSec + 7 * 24 * 3600,
        };
        out[idx] = item.copyWith(langTags: sortedTags, hasCzDub: hasCzDub);
      } catch (_) {}
    }

    for (int start = 0; start < missingIdx.length; start += 6) {
      if (DateTime.now().isAfter(deadline)) break;
      final chunk = missingIdx.skip(start).take(6);
      await Future.wait(chunk.map(probeOne)).timeout(
        const Duration(milliseconds: 1600),
        onTimeout: () => [],
      );
    }

    if (newEntries.isNotEmpty) {
      cache.addAll(newEntries);
      await _storage.saveWsBadgeCache(cache);
    }
    return out;
  }

  Future<List<Map<String, dynamic>>> fetchSimilarSubtitles(
    AppSettings settings,
    String ident, {
    required String mediaType,
    int? season,
    int? episode,
    required bool preferCz,
  }) async {
    final doc = await postWebshareAuth(
      settings,
      'similar_files',
      {'ident': ident, 'limit': 20, 'offset': 0},
    );
    if (xmlText(doc.rootElement, 'status').toUpperCase() != 'OK') return [];
    final rawSimilar = extractRawFilesFromXml(doc);
    return _filterSubtitleFiles(
      rawSimilar,
      mediaType: mediaType,
      season: season,
      episode: episode,
      preferCz: preferCz,
    );
  }

  Future<Map<String, dynamic>?> searchSubtitleFallback(
    AppSettings settings, {
    String titleCs = '',
    String titleOrig = '',
    String year = '',
    String mediaType = 'movie',
    int? season,
    int? episode,
    bool preferCz = true,
  }) async {
    if (!settings.hasWebshareCreds) return null;
    final baseTitle = StreamParser.cleanWebshareQuery(
        titleOrig.isNotEmpty ? titleOrig : titleCs);
    if (baseTitle.length < 2) return null;

    final queries = <String>[];
    if (mediaType == 'tv' && season != null && episode != null) {
      final code =
          'S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}';
      queries.add('$baseTitle $code srt');
      if (titleCs.isNotEmpty &&
          StreamParser.cleanWebshareQuery(titleCs).toLowerCase() !=
              baseTitle.toLowerCase()) {
        queries.add(
            '${StreamParser.cleanWebshareQuery(titleCs)} $code titulky');
      }
    } else {
      queries.add('$baseTitle $year srt'.trim());
      if (titleCs.isNotEmpty &&
          StreamParser.cleanWebshareQuery(titleCs).toLowerCase() !=
              baseTitle.toLowerCase()) {
        queries.add(
            '${StreamParser.cleanWebshareQuery(titleCs)} $year titulky'.trim());
      }
    }

    final rawFiles = <RawFileEntry>[];
    for (final q in queries.take(2)) {
      try {
        final doc = await postWebshareAuth(
          settings,
          'search',
          {'what': q, 'limit': 15, 'offset': 0, 'sort': 'largest'},
        );
        if (xmlText(doc.rootElement, 'status').toUpperCase() == 'OK') {
          rawFiles.addAll(extractRawFilesFromXml(doc));
        }
      } catch (_) {}
    }
    if (rawFiles.isEmpty) return null;

    final filtered = rawFiles
        .where((f) => StreamParser.matchesStrictMovieOrShowTitle(
              f.name,
              titleCs: titleCs,
              titleOriginal: titleOrig,
              targetYear: mediaType == 'movie' ? year : '',
              mediaType: mediaType,
            ))
        .toList();

    final subs = _filterSubtitleFiles(
      filtered.isNotEmpty ? filtered : rawFiles,
      mediaType: mediaType,
      season: season,
      episode: episode,
      preferCz: preferCz,
    );
    final czSk =
        subs.where((s) => s['language'] == 'CZ' || s['language'] == 'SK').toList();
    return czSk.isNotEmpty ? czSk.first : null;
  }

  List<Map<String, dynamic>> _filterSubtitleFiles(
    List<RawFileEntry> rawFiles, {
    required String mediaType,
    int? season,
    int? episode,
    required bool preferCz,
  }) {
    final seen = <String>{};
    final results = <Map<String, dynamic>>[];
    for (final f in rawFiles) {
      if (f.ident.isEmpty || f.name.isEmpty || !seen.add(f.ident)) continue;
      if (f.password == '1') continue;
      if (!StreamParser.subtitleExtRe.hasMatch(f.name.trim())) continue;
      if (mediaType == 'tv' && season != null && episode != null) {
        if (!StreamParser.matchesStrictEpisode(f.name, season, episode)) {
          continue;
        }
      }
      results.add({
        'ident': f.ident,
        'name': f.name,
        'size_bytes': f.size,
        'language': StreamParser.detectSubtitleLanguage(f.name),
      });
    }
    final weights = preferCz
        ? const {'CZ': 4, 'SK': 3, 'EN': 2, 'Jiné': 1}
        : const {'SK': 4, 'CZ': 3, 'EN': 2, 'Jiné': 1};
    results.sort((a, b) {
      final wA = weights[a['language']] ?? 1;
      final wB = weights[b['language']] ?? 1;
      if (wA != wB) return wB.compareTo(wA);
      return (b['size_bytes'] as int).compareTo(a['size_bytes'] as int);
    });
    return results;
  }
}