import 'dart:convert';
import 'dart:isolate';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../models/models.dart';
import 'html_utils.dart';
import 'storage_service.dart';

class CsfdBroadcastStatus {
  final String status; // 'live' | 'upcoming' | 'finished' | 'unknown'
  final int bucket;
  final int startSortMin;
  final bool isLive;
  final bool isFinished;
  final int pct;
  final int elapsed;
  final int remaining;

  const CsfdBroadcastStatus({
    required this.status,
    required this.bucket,
    required this.startSortMin,
    required this.isLive,
    required this.isFinished,
    required this.pct,
    required this.elapsed,
    required this.remaining,
  });
}

class CsfdTvService {
  static const String csfdTvUrl = 'https://www.csfd.cz/televize/';
  static const String anubisPassUrl =
      'https://www.csfd.cz/.within.website/x/cmd/anubis/api/pass-challenge';
  static const int cacheVersion = 2;
  static const int cacheTtlSec = 2 * 3600;
  static const String userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
      'AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/125.0.0.0 Safari/537.36';

  static final RegExp _singleTimeRe = RegExp(r'\b([01]?\d|2[0-3]):([0-5]\d)\b');
  static final RegExp _timeRangeRe = RegExp(
      r'\b([01]?\d|2[0-3]):([0-5]\d)\s*[-–—]\s*([01]?\d|2[0-3]):([0-5]\d)\b');
  static final RegExp _seriesHintRe =
      RegExp(r'\b(seri[aá]l|tv\s*po[rř]ad|epizoda)\b', caseSensitive: false);
  static final RegExp _anubisScriptRe = RegExp(
    r'''<script[^>]+id=["']anubis_challenge["'][^>]*>(.*?)</script>''',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _scriptStyleRe = RegExp(
      r'<(script|style)[^>]*>.*?</\1>',
      caseSensitive: false,
      dotAll: true);
  static final RegExp _tipsStartRe =
      RegExp(r'TV\s+tipy\s+dne', caseSensitive: false);
  static final RegExp _tipsFooterRe =
      RegExp(r'(?:<footer\b|Mobiln[íi]\s+aplikace)', caseSensitive: false);
  static final RegExp _stationImgRe = RegExp(
    r'''<img[^>]+src=["']([^"']*tv_station/logos[^"']+)["'][^>]*>''',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _imgTagRe =
      RegExp(r'<img\b([^>]+)>', caseSensitive: false, dotAll: true);
  static final RegExp _stationSrcRe = RegExp(
    r'''(?:src|data-src)\s*=\s*["']([^"']*tv_station/logos[^"']+)["']''',
    caseSensitive: false,
  );
  static final RegExp _stationNameRe = RegExp(
    r'''(?:alt|title)\s*=\s*["']([^"']+)["']''',
    caseSensitive: false,
  );
  static final RegExp _hhmmRe = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$');
  static final RegExp _titleAnchorRe = RegExp(
    r'''<a[^>]+class=["'][^"']*film-title-name[^"']*["'][^>]*>([^<]+)</a>''',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _yearRe = RegExp(r'\((\d{4})\)');
  static final RegExp _multiSpaceRe = RegExp(r'\s+');

  final StorageService _storage;
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 12),
      headers: {
        'User-Agent': userAgent,
        'Accept':
            'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        'Accept-Language': 'cs-CZ,cs;q=0.9',
        'Referer': 'https://www.csfd.cz/',
      },
    ),
  );

  CsfdTvService(this._storage);

  static String _normalizeLogoUrl(String? rawUrl) {
    final url = HtmlUtils.unescape((rawUrl ?? '').trim());
    if (url.isEmpty) return '';
    if (url.startsWith('//')) return 'https:$url';
    if (url.startsWith('/')) return 'https://www.csfd.cz$url';
    return url;
  }

  Future<(String, Map<String, String>)> _fetchWithCookies(
    String url,
    Map<String, String> cookies,
  ) async {
    final jar = Map<String, String>.from(cookies);
    var currentUrl = url;

    for (int hop = 0; hop <= 5; hop++) {
      final headers = <String, String>{
        'User-Agent': userAgent,
        'Accept':
            'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        'Accept-Language': 'cs-CZ,cs;q=0.9',
        'Referer': 'https://www.csfd.cz/',
      };
      if (jar.isNotEmpty) {
        headers['Cookie'] =
            jar.entries.map((e) => '${e.key}=${e.value}').join('; ');
      }
      final resp = await _dio.get<List<int>>(
        currentUrl,
        options: Options(
          headers: headers,
          followRedirects: false,
          responseType: ResponseType.bytes,
          validateStatus: (s) => s != null && s < 600,
        ),
      );
      final setCookies = resp.headers['set-cookie'];
      if (setCookies != null) {
        for (final line in setCookies) {
          final part = line.split(';').first.trim();
          final eq = part.indexOf('=');
          if (eq > 0) {
            jar[part.substring(0, eq).trim()] = part.substring(eq + 1).trim();
          }
        }
      }
      final status = resp.statusCode ?? 0;
      if (status >= 300 && status < 400 && hop < 5) {
        final loc = resp.headers.value('location');
        if (loc != null && loc.isNotEmpty) {
          currentUrl = Uri.parse(currentUrl).resolve(loc).toString();
          continue;
        }
      }
      if (status == 403 || status == 429) {
        throw Exception(
            'Přístup na ČSFD byl dočasně omezen (HTTP $status). Zkuste to později.');
      }
      if (status >= 400) {
        throw Exception('ČSFD vrátilo chybu HTTP $status.');
      }
      return (utf8.decode(resp.data ?? const [], allowMalformed: true), jar);
    }
    throw Exception('ČSFD: příliš mnoho přesměrování.');
  }

  /// Řeší Anubis SHA-256 PoW výzvu v background Isolate bez blokování UI iPhonu
  static Future<(String, int, int)> _solvePowInIsolate(
    String randomData,
    int difficulty,
  ) async {
    return Isolate.run(() {
      final prefix = '0' * difficulty;
      final baseBytes = utf8.encode(randomData);
      final sw = Stopwatch()..start();
      final maxIters =
          ((1 << (difficulty * 4)) * 8).clamp(1, 5000000);
      for (int nonce = 0; nonce < maxIters; nonce++) {
        final nonceBytes = ascii.encode(nonce.toString());
        final digest = sha256.convert([...baseBytes, ...nonceBytes]).toString();
        if (digest.startsWith(prefix)) {
          sw.stop();
          return (digest, nonce, sw.elapsedMilliseconds.clamp(1, 60000));
        }
      }
      throw Exception('Nepodařilo se vyřešit Anubis PoW výzvu.');
    });
  }

  Future<(String, Map<String, String>)?> _solveAnubisIfPresent(
    String htmlText,
    Map<String, String> cookies,
  ) async {
    if (!htmlText.contains('anubis_challenge')) return null;
    final m = _anubisScriptRe.firstMatch(htmlText);
    if (m == null) return null;

    Map<String, dynamic> payload;
    try {
      final decoded = jsonDecode(HtmlUtils.unescape(m.group(1)!.trim()));
      if (decoded is! Map<String, dynamic>) return null;
      payload = decoded;
    } catch (_) {
      return null;
    }

    final challengeObj = payload['challenge'];
    String challengeId = '';
    String randomData = '';
    int difficulty = 4;
    final rules = (payload['rules'] is Map) ? payload['rules'] as Map : const {};

    if (challengeObj is Map) {
      challengeId = (challengeObj['id'] ?? payload['id'] ?? '').toString();
      randomData = (challengeObj['randomData'] ??
              challengeObj['challenge'] ??
              '')
          .toString();
      difficulty = int.tryParse(
              (rules['difficulty'] ?? challengeObj['difficulty'] ?? 4)
                  .toString()) ??
          4;
    } else {
      challengeId = (payload['id'] ?? '').toString();
      randomData =
          (challengeObj ?? payload['randomData'] ?? '').toString();
      difficulty = int.tryParse(
              (rules['difficulty'] ?? payload['difficulty'] ?? 4).toString()) ??
          4;
    }

    if (randomData.isEmpty) return null;
    difficulty = difficulty.clamp(1, 8);

    final (digest, nonce, elapsedMs) =
        await _solvePowInIsolate(randomData, difficulty);

    final query = Uri(queryParameters: {
      'id': challengeId,
      'response': digest,
      'nonce': nonce.toString(),
      'redir': csfdTvUrl,
      'elapsedTime': elapsedMs.toString(),
    }).query;
    final passUrl = '$anubisPassUrl?$query';

    var (nextHtml, nextCookies) = await _fetchWithCookies(passUrl, cookies);
    if (nextHtml.isEmpty ||
        nextHtml.contains('anubis_challenge') ||
        !nextHtml.contains('film-title-name')) {
      (nextHtml, nextCookies) = await _fetchWithCookies(csfdTvUrl, nextCookies);
    }
    return (nextHtml, nextCookies);
  }

  static String _extractTipsSectionHtml(String htmlText) {
    if (htmlText.isEmpty) return '';
    final cleaned = htmlText.replaceAll(_scriptStyleRe, ' ');
    final mStart = _tipsStartRe.firstMatch(cleaned);
    if (mStart == null) return '';
    final tail = cleaned.substring(mStart.start);
    final mFooter = _tipsFooterRe.firstMatch(tail);
    if (mFooter != null) return tail.substring(0, mFooter.start);
    return tail;
  }

  static (String, String) _extractStationLogoAndName(String chunkHtml) {
    final m = _stationImgRe.firstMatch(chunkHtml);
    if (m == null) {
      for (final im in _imgTagRe.allMatches(chunkHtml)) {
        final attrs = im.group(1) ?? '';
        final srcM = _stationSrcRe.firstMatch(attrs);
        if (srcM != null) {
          final logoUrl = _normalizeLogoUrl(srcM.group(1));
          final nameM = _stationNameRe.firstMatch(attrs);
          final stationName =
              nameM != null ? HtmlUtils.stripHtml(nameM.group(1)) : 'TV';
          return (stationName.isNotEmpty ? stationName : 'TV', logoUrl);
        }
      }
      return ('', '');
    }
    final fullTag = m.group(0)!;
    final logoUrl = _normalizeLogoUrl(m.group(1));
    final nameM = _stationNameRe.firstMatch(fullTag);
    final stationName =
        nameM != null ? HtmlUtils.stripHtml(nameM.group(1)) : 'TV';
    return (stationName.isNotEmpty ? stationName : 'TV', logoUrl);
  }

  static int? _parseHhmm(String? hhmm) {
    final m = _hhmmRe.firstMatch((hhmm ?? '').trim());
    if (m == null) return null;
    return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
  }

  static String _formatHhmm(int minutes) {
    final total = minutes % 1440;
    return '${(total ~/ 60).toString().padLeft(2, '0')}:${(total % 60).toString().padLeft(2, '0')}';
  }

  static (String, String) _extractStartEndFromText(String text) {
    final tmRange = _timeRangeRe.firstMatch(text);
    if (tmRange != null) {
      final sh = int.parse(tmRange.group(1)!).toString().padLeft(2, '0');
      final sm = tmRange.group(2)!;
      final eh = int.parse(tmRange.group(3)!).toString().padLeft(2, '0');
      final em = tmRange.group(4)!;
      return ('$sh:$sm', '$eh:$em');
    }
    final tmSingle = _singleTimeRe.firstMatch(text);
    if (tmSingle != null) {
      final sh = int.parse(tmSingle.group(1)!).toString().padLeft(2, '0');
      final sm = tmSingle.group(2)!;
      return ('$sh:$sm', '');
    }
    return ('', '');
  }

  static List<CsfdTip> fillMissingEndTimes(List<CsfdTip> entries) {
    final out = List<CsfdTip>.from(entries);
    for (int i = 0; i < out.length; i++) {
      final entry = out[i];
      if (entry.end.isNotEmpty) continue;
      final startMin = _parseHhmm(entry.start);
      if (startMin == null) continue;
      final stationKey = entry.station.trim().toLowerCase();
      int? nextDiff;
      var nextStart = '';
      if (stationKey.isNotEmpty && stationKey != 'tv') {
        for (int j = 0; j < out.length; j++) {
          if (i == j) continue;
          final other = out[j];
          if (other.station.trim().toLowerCase() != stationKey) continue;
          final oMin = _parseHhmm(other.start);
          if (oMin == null) continue;
          var diff = oMin - startMin;
          if (diff <= 0 && startMin >= 1080 && oMin < 360) {
            diff = (oMin + 1440) - startMin;
          }
          if (diff >= 15 &&
              diff <= 300 &&
              (nextDiff == null || diff < nextDiff)) {
            nextDiff = diff;
            nextStart = other.start;
          }
        }
      }
      final computedEnd = nextStart.isNotEmpty
          ? nextStart
          : _formatHhmm(startMin + (entry.isSeries ? 60 : 120));
      out[i] = CsfdTip(
        title: entry.title,
        year: entry.year,
        start: entry.start,
        end: computedEnd,
        station: entry.station,
        stationLogoUrl: entry.stationLogoUrl,
        isSeries: entry.isSeries,
      );
    }
    return out;
  }

  static List<CsfdTip> parseTvHtml(String htmlText) {
    final sectionHtml = _extractTipsSectionHtml(htmlText);
    if (sectionHtml.isEmpty) return [];

    final entries = <CsfdTip>[];
    final seen = <String>{};

    final articleParts = sectionHtml.split('<article');
    if (articleParts.length >= 2) {
      var prevTail = articleParts[0].length > 1200
          ? articleParts[0].substring(articleParts[0].length - 1200)
          : articleParts[0];
      for (final rawPart in articleParts.skip(1)) {
        final endIdx = rawPart.toLowerCase().indexOf('</article>');
        final block = endIdx >= 0 ? rawPart.substring(0, endIdx) : rawPart;
        final afterBlock = endIdx >= 0 ? rawPart.substring(endIdx) : '';

        String tailOf(String s) =>
            s.length > 1200 ? s.substring(s.length - 1200) : s;

        final tmTitle = _titleAnchorRe.firstMatch(block);
        if (tmTitle == null) {
          prevTail = tailOf(block + afterBlock);
          continue;
        }
        final title = HtmlUtils.unescape(tmTitle.group(1)!)
            .replaceAll(_multiSpaceRe, ' ')
            .trim();
        if (title.isEmpty) {
          prevTail = tailOf(afterBlock);
          continue;
        }

        final afterTitleHtml = block.substring(tmTitle.end);
        final ym =
            _yearRe.firstMatch(afterTitleHtml) ?? _yearRe.firstMatch(block);
        final yearStr = ym?.group(1) ?? '';
        final blockText = HtmlUtils.stripHtml(block);
        final (startStr, endStr) = _extractStartEndFromText(blockText);
        if (startStr.isEmpty) {
          prevTail = tailOf(afterBlock);
          continue;
        }

        var (stationName, stationLogoUrl) = _extractStationLogoAndName(block);
        if (stationLogoUrl.isEmpty) {
          final (stPrev, logoPrev) = _extractStationLogoAndName(prevTail);
          if (logoPrev.isNotEmpty) {
            stationName = stPrev;
            stationLogoUrl = logoPrev;
          }
        }
        prevTail = tailOf(afterBlock);

        final key =
            '${title.toLowerCase()}|$yearStr|$startStr|${stationName.toLowerCase()}';
        if (seen.add(key)) {
          entries.add(CsfdTip(
            title: title,
            year: yearStr,
            start: startStr,
            end: endStr,
            station: stationName.isNotEmpty ? stationName : 'TV',
            stationLogoUrl: stationLogoUrl,
            isSeries: _seriesHintRe.hasMatch(blockText),
          ));
        }
      }
      if (entries.isNotEmpty) {
        return fillMissingEndTimes(entries.take(40).toList());
      }
    }

    final matches = _titleAnchorRe.allMatches(sectionHtml).toList();
    for (int i = 0; i < matches.length; i++) {
      final m = matches[i];
      final title = HtmlUtils.unescape(m.group(1)!)
          .replaceAll(_multiSpaceRe, ' ')
          .trim();
      if (title.isEmpty) continue;

      final winStart = i > 0
          ? matches[i - 1].end
          : (m.start - 1200).clamp(0, sectionHtml.length);
      final winEnd = i + 1 < matches.length
          ? matches[i + 1].start
          : (m.end + 1200).clamp(0, sectionHtml.length);
      final beforeChunk = sectionHtml.substring(winStart, m.start);
      final afterChunk = sectionHtml.substring(m.end, winEnd);

      final ym = _yearRe.firstMatch(
              afterChunk.substring(0, afterChunk.length.clamp(0, 250))) ??
          _yearRe.firstMatch(beforeChunk.substring(
              (beforeChunk.length - 250).clamp(0, beforeChunk.length)));
      final yearStr = ym?.group(1) ?? '';

      final afterText = HtmlUtils.stripHtml(afterChunk);
      final beforeText = HtmlUtils.stripHtml(beforeChunk);
      var (startStr, endStr) = _extractStartEndFromText(afterText);
      if (startStr.isEmpty) {
        (startStr, endStr) = _extractStartEndFromText(beforeText);
      }
      if (startStr.isEmpty) continue;

      var (stationName, stationLogoUrl) =
          _extractStationLogoAndName(afterChunk);
      if (stationLogoUrl.isEmpty) {
        final tailBefore = beforeChunk.substring(
            (beforeChunk.length - 1200).clamp(0, beforeChunk.length));
        (stationName, stationLogoUrl) = _extractStationLogoAndName(tailBefore);
      }

      final key =
          '${title.toLowerCase()}|$yearStr|$startStr|${stationName.toLowerCase()}';
      if (seen.add(key)) {
        entries.add(CsfdTip(
          title: title,
          year: yearStr,
          start: startStr,
          end: endStr,
          station: stationName.isNotEmpty ? stationName : 'TV',
          stationLogoUrl: stationLogoUrl,
          isSeries: _seriesHintRe.hasMatch('$afterText $beforeText'),
        ));
      }
    }
    return fillMissingEndTimes(entries.take(40).toList());
  }

  Future<List<CsfdTip>> getTvTips({bool forceRefresh = false}) async {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (!forceRefresh) {
      final cached = _storage.loadCsfdCache();
      if (cached != null &&
          cached['version'] == cacheVersion &&
          ((cached['expires_at'] as num?)?.toInt() ?? 0) > nowSec &&
          cached['items'] is List &&
          (cached['items'] as List).isNotEmpty) {
        final list = (cached['items'] as List)
            .whereType<Map<String, dynamic>>()
            .map(CsfdTip.fromJson)
            .toList();
        return fillMissingEndTimes(list);
      }
    }

    var cookies = _storage.loadCsfdCookies();
    var (htmlText, nextCookies) = await _fetchWithCookies(csfdTvUrl, cookies);
    cookies = nextCookies;

    if (htmlText.contains('anubis_challenge')) {
      final solved = await _solveAnubisIfPresent(htmlText, cookies);
      if (solved != null) {
        htmlText = solved.$1;
        cookies = solved.$2;
      }
    }

    await _storage.saveCsfdCookies(cookies);

    final lower = htmlText.toLowerCase();
    if (lower.contains('access denied') && !lower.contains('film-title-name')) {
      throw Exception('Přístup na ČSFD byl omezen (Access Denied).');
    }

    final items = parseTvHtml(htmlText);
    if (items.isNotEmpty) {
      await _storage.saveCsfdCache({
        'version': cacheVersion,
        'expires_at': nowSec + cacheTtlSec,
        'items': items.map((e) => e.toJson()).toList(),
      });
    }
    return items;
  }

  static CsfdBroadcastStatus classifyBroadcastStatus(
    CsfdTip tip, {
    DateTime? now,
  }) {
    var startMin = _parseHhmm(tip.start);
    if (startMin == null) {
      return const CsfdBroadcastStatus(
        status: 'unknown',
        bucket: 3,
        startSortMin: 9999,
        isLive: false,
        isFinished: false,
        pct: 0,
        elapsed: 0,
        remaining: 0,
      );
    }

    var endMin = _parseHhmm(tip.end) ??
        (startMin + (tip.isSeries ? 60 : 120));
    if (endMin <= startMin) endMin += 1440;

    final curDt = now ?? DateTime.now();
    final nowMin = curDt.hour * 60 + curDt.minute;

    if (nowMin >= 1080 && startMin < 360) {
      startMin += 1440;
      endMin += 1440;
    }

    int curMin;
    if (nowMin < startMin && endMin >= 1440 && (nowMin + 1440) <= endMin) {
      curMin = nowMin + 1440;
    } else if (nowMin < 360 && endMin >= 1440 && (nowMin + 1440) > endMin) {
      curMin = nowMin + 1440;
    } else {
      curMin = nowMin;
    }

    final totalMin = endMin - startMin;
    if (totalMin > 0 && curMin >= startMin && curMin < endMin) {
      final elapsed = curMin - startMin;
      final remaining = endMin - curMin;
      final pct = ((elapsed / totalMin) * 100).round().clamp(0, 100);
      return CsfdBroadcastStatus(
        status: 'live',
        bucket: 0,
        startSortMin: startMin,
        isLive: true,
        isFinished: false,
        pct: pct,
        elapsed: elapsed,
        remaining: remaining,
      );
    }

    if (curMin < startMin) {
      return CsfdBroadcastStatus(
        status: 'upcoming',
        bucket: 1,
        startSortMin: startMin,
        isLive: false,
        isFinished: false,
        pct: 0,
        elapsed: 0,
        remaining: startMin - curMin,
      );
    }

    return CsfdBroadcastStatus(
      status: 'finished',
      bucket: 2,
      startSortMin: startMin,
      isLive: false,
      isFinished: true,
      pct: 100,
      elapsed: totalMin,
      remaining: 0,
    );
  }
}