import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import '../models/models.dart';
import 'prehrajto_service.dart';
import 'stream_parser.dart';
import 'webshare_service.dart';

class SubtitleService {
  static const String openSubtitlesRestBase =
      'https://rest.opensubtitles.org/search';

  /// Kompletní mapování Windows-1250 (0x80..0xFF) pro bezchybnou CZ/SK diakritiku
  static const List<int> _cp1250HighMap = [
    0x20AC, 0x0081, 0x201A, 0x0083, 0x201E, 0x2026, 0x2020, 0x2021,
    0x0088, 0x2030, 0x0160, 0x2039, 0x015A, 0x0164, 0x017D, 0x0179,
    0x0090, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
    0x0098, 0x2122, 0x0161, 0x203A, 0x015B, 0x0165, 0x017E, 0x017A,
    0x00A0, 0x02C7, 0x02D8, 0x0141, 0x00A4, 0x0104, 0x00A6, 0x00A7,
    0x00A8, 0x00A9, 0x015E, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x017B,
    0x00B0, 0x00B1, 0x02DB, 0x0142, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
    0x00B8, 0x0105, 0x015F, 0x00BB, 0x013D, 0x02DD, 0x013E, 0x017C,
    0x0154, 0x00C1, 0x00C2, 0x0102, 0x00C4, 0x0139, 0x0106, 0x00C7,
    0x010C, 0x00C9, 0x0118, 0x00CB, 0x011A, 0x00CD, 0x00CE, 0x010E,
    0x0110, 0x0143, 0x0147, 0x00D3, 0x00D4, 0x0150, 0x00D6, 0x00D7,
    0x0158, 0x016E, 0x00DA, 0x0170, 0x00DC, 0x00DD, 0x0162, 0x00DF,
    0x0155, 0x00E1, 0x00E2, 0x0103, 0x00E4, 0x013A, 0x0107, 0x00E7,
    0x010D, 0x00E9, 0x0119, 0x00EB, 0x011B, 0x00ED, 0x00EE, 0x010F,
    0x0111, 0x0144, 0x0148, 0x00F3, 0x00F4, 0x0151, 0x00F6, 0x00F7,
    0x0159, 0x016F, 0x00FA, 0x0171, 0x00FC, 0x00FD, 0x0163, 0x02D9,
  ];

  final WebshareService _webshare;
  final PrehrajtoService _prehrajto;
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 4),
      receiveTimeout: const Duration(seconds: 6),
    ),
  );

  SubtitleService(this._webshare, this._prehrajto);

  static String decodeCp1250(Uint8List bytes) {
    final codes = List<int>.filled(bytes.length, 0);
    for (int i = 0; i < bytes.length; i++) {
      final b = bytes[i];
      codes[i] = b < 0x80 ? b : _cp1250HighMap[b - 0x80];
    }
    return String.fromCharCodes(codes);
  }

  static String decodeSubtitleBytes(Uint8List rawBytes) {
    var bytes = rawBytes;
    if (bytes.length >= 2 && bytes[0] == 0x1F && bytes[1] == 0x8B) {
      bytes = Uint8List.fromList(gzip.decode(bytes));
    }
    final hasBom = bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF;
    final payload = hasBom ? bytes.sublist(3) : bytes;
    try {
      return utf8.decode(payload, allowMalformed: false);
    } catch (_) {
      if (hasBom) return utf8.decode(payload, allowMalformed: true);
      return decodeCp1250(bytes);
    }
  }

  Future<String?> _fetchOpenSubtitlesText({
    String imdbId = '',
    String title = '',
    String year = '',
    String mediaType = 'movie',
    int? season,
    int? episode,
    bool preferCz = true,
  }) async {
    final searchUrls = <String>[];
    final imdbNum = imdbId.replaceAll(RegExp(r'\D'), '');
    if (imdbNum.isNotEmpty) {
      if (mediaType == 'tv' && season != null && episode != null) {
        searchUrls.add(
            '$openSubtitlesRestBase/episode-$episode/imdbid-$imdbNum/season-$season/sublanguageid-cze,slo');
      } else {
        searchUrls.add(
            '$openSubtitlesRestBase/imdbid-$imdbNum/sublanguageid-cze,slo');
      }
    }

    final cleanQ = StreamParser.cleanWebshareQuery(title);
    if (cleanQ.isNotEmpty) {
      final qEnc = Uri.encodeComponent(
          (mediaType == 'movie' && year.isNotEmpty) ? '$cleanQ $year' : cleanQ);
      if (mediaType == 'tv' && season != null && episode != null) {
        searchUrls.add(
            '$openSubtitlesRestBase/episode-$episode/query-$qEnc/season-$season/sublanguageid-cze,slo');
      } else {
        searchUrls
            .add('$openSubtitlesRestBase/query-$qEnc/sublanguageid-cze,slo');
      }
    }

    if (searchUrls.isEmpty) return null;

    var candidates = <dynamic>[];
    for (final url in searchUrls) {
      try {
        final resp = await _dio.get<dynamic>(
          url,
          options: Options(headers: const {
            'User-Agent': 'TemporaryUserAgent',
            'Accept': 'application/json',
          }),
        );
        if (resp.data is List && (resp.data as List).isNotEmpty) {
          candidates = resp.data as List;
          break;
        }
      } catch (_) {}
    }
    if (candidates.isEmpty) return null;

    final valid = <(int, int, int, Map<String, dynamic>)>[];
    for (final entry in candidates) {
      if (entry is! Map<String, dynamic>) continue;
      final dlLink = (entry['SubDownloadLink'] ?? '').toString().trim();
      if (!(dlLink.startsWith('http://') || dlLink.startsWith('https://'))) {
        continue;
      }
      final subFmt = (entry['SubFormat'] ?? 'srt').toString().toLowerCase();
      if (subFmt != 'srt' && subFmt != 'vtt') continue;
      final langId = (entry['SubLanguageID'] ?? '').toString().toLowerCase();
      if (!const {'cze', 'slo', 'ces', 'slk'}.contains(langId)) continue;

      final langScore = preferCz
          ? ((langId == 'cze' || langId == 'ces') ? 2 : 1)
          : ((langId == 'slo' || langId == 'slk') ? 2 : 1);
      final fmtScore = subFmt == 'srt' ? 1 : 0;
      final dlCnt =
          int.tryParse((entry['SubDownloadsCnt'] ?? '0').toString()) ?? 0;
      valid.add((langScore, fmtScore, dlCnt, entry));
    }
    if (valid.isEmpty) return null;

    valid.sort((a, b) {
      if (a.$1 != b.$1) return b.$1.compareTo(a.$1);
      if (a.$2 != b.$2) return b.$2.compareTo(a.$2);
      return b.$3.compareTo(a.$3);
    });

    final dlUrl = valid.first.$4['SubDownloadLink'].toString();
    try {
      final resp = await _dio.get<List<int>>(
        dlUrl,
        options: Options(
          headers: const {'User-Agent': 'TemporaryUserAgent'},
          responseType: ResponseType.bytes,
        ),
      );
      final raw = Uint8List.fromList((resp.data ?? const []).take(3 * 1024 * 1024).toList());
      return decodeSubtitleBytes(raw);
    } catch (_) {
      return null;
    }
  }

  /// Připraví lokální UTF-8 soubor titulků (.srt nebo .vtt) pro přímé načtení v media_kit
  Future<String?> prepareLocalSubtitleFile(
    AppSettings settings, {
    required StreamItem stream,
    required PlayContext ctx,
    String ptSubUrl = '',
  }) async {
    final subMode = settings.subtitleMode;
    final prefLang = settings.preferredLanguage;
    final isForeignAudio = (prefLang == 2) ||
        !const {'CZ dabing', 'CZ+Tit', 'SK'}.contains(stream.language);
    final wantSubs = (subMode == 1) || (subMode == 0 && isForeignAudio);
    if (!wantSubs || subMode == 2) return null;

    final preferCz = settings.preferCzSubs;
    String? subText;
    var ext = 'srt';

    if (ptSubUrl.isNotEmpty) {
      try {
        final (status, _, bytes, _, _) = await _prehrajto.requestEx(
          'GET',
          ptSubUrl,
          headers: const {'Referer': '${PrehrajtoService.baseUrl}/'},
        );
        if (status < 400 && bytes.isNotEmpty) {
          subText = decodeSubtitleBytes(
            bytes.length > 3 * 1024 * 1024
                ? bytes.sublist(0, 3 * 1024 * 1024)
                : bytes,
          );
          if (subText.trimLeft().toUpperCase().startsWith('WEBVTT')) {
            ext = 'vtt';
          }
        }
      } catch (_) {}
    }

    if (subText == null && settings.autoBgSubtitles) {
      try {
        Map<String, dynamic>? bestWsSub;
        if (stream.source == 'webshare' &&
            stream.ident.isNotEmpty &&
            settings.hasWebshareCreds) {
          final subs = await _webshare.fetchSimilarSubtitles(
            settings,
            stream.ident,
            mediaType: ctx.mediaType,
            season: ctx.season,
            episode: ctx.episode,
            preferCz: preferCz,
          );
          final czSk = subs
              .where((s) => s['language'] == 'CZ' || s['language'] == 'SK')
              .toList();
          if (czSk.isNotEmpty) bestWsSub = czSk.first;
        }

        if (bestWsSub == null && settings.hasWebshareCreds) {
          bestWsSub = await _webshare.searchSubtitleFallback(
            settings,
            titleCs: ctx.titleCs,
            titleOrig: ctx.titleOrig,
            year: ctx.year,
            mediaType: ctx.mediaType,
            season: ctx.season,
            episode: ctx.episode,
            preferCz: preferCz,
          );
        }

        if (bestWsSub != null) {
          final subUrl = await _webshare.getFileLink(
            settings,
            bestWsSub['ident'] as String,
            downloadType: 'file_download',
          );
          final resp = await _dio.get<List<int>>(
            subUrl,
            options: Options(responseType: ResponseType.bytes),
          );
          final raw = Uint8List.fromList(
              (resp.data ?? const []).take(3 * 1024 * 1024).toList());
          subText = decodeSubtitleBytes(raw);
          if ((bestWsSub['name'] as String).toLowerCase().endsWith('.vtt')) {
            ext = 'vtt';
          }
        }
      } catch (_) {}

      if (subText == null &&
          (ctx.imdbId.isNotEmpty ||
              ctx.titleOrig.isNotEmpty ||
              ctx.titleCs.isNotEmpty)) {
        subText = await _fetchOpenSubtitlesText(
          imdbId: ctx.imdbId,
          title: ctx.titleOrig.isNotEmpty ? ctx.titleOrig : ctx.titleCs,
          year: ctx.year,
          mediaType: ctx.mediaType,
          season: ctx.season,
          episode: ctx.episode,
          preferCz: preferCz,
        );
      }
    }

    if (subText == null || subText.trim().isEmpty) return null;

    final tempDir = await getTemporaryDirectory();
    final fileName =
        'kinoplus_sub_${DateTime.now().millisecondsSinceEpoch}.$ext';
    final file = File('${tempDir.path}/$fileName');
    await file.writeAsString(subText, encoding: utf8, flush: true);
    return file.path;
  }
}