import 'dart:async';
import 'package:dio/dio.dart';

import '../models/models.dart';
import 'csfd_tv_service.dart';
import 'storage_service.dart';
import 'stream_parser.dart';
import 'webshare_service.dart';

class TmdbService {
  static const String apiBase = 'https://api.themoviedb.org/3';
  static const String imgPoster = 'https://image.tmdb.org/t/p/w500';
  static const String imgPerson = 'https://image.tmdb.org/t/p/h632';
  static const String imgBackdrop = 'https://image.tmdb.org/t/p/original';
  static const String imgLandscape = 'https://image.tmdb.org/t/p/w1280';
  static const String imgLogo = 'https://image.tmdb.org/t/p/w500';

  static const int cacheTtlSec = 7 * 24 * 3600;
  static const int personCacheTtlSec = 7 * 24 * 3600;
  static const int listCacheTtlSec = 2 * 3600;
  static const int minDubbedPageItems = 15;

  static final RegExp _detailPathRe =
      RegExp(r'^/(?:movie|tv)/\d+(?:/videos)?$');
  static final RegExp _multiSpaceRe = RegExp(r'\s+');

  static const Map<String, String> _personDeptCs = {
    'directing': 'Režie',
    'director': 'Režie',
    'writing': 'Scénář',
    'screenplay': 'Scénář',
    'writer': 'Scénář',
    'story': 'Scénář',
    'production': 'Produkce',
    'producer': 'Produkce',
    'executive producer': 'Produkce',
    'creator': 'Tvůrce',
    'sound': 'Zvuk',
    'original music composer': 'Zvuk',
    'music': 'Zvuk',
    'camera': 'Kamera',
    'director of photography': 'Kamera',
    'cinematography': 'Kamera',
    'editing': 'Střih',
    'editor': 'Střih',
    'art': 'Výprava / Efekty',
    'visual effects': 'Výprava / Efekty',
    'art direction': 'Výprava / Efekty',
    'production design': 'Výprava / Efekty',
  };

  final StorageService _storage;
  final WebshareService _webshare;
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 4),
      receiveTimeout: const Duration(seconds: 6),
      headers: {'Accept': 'application/json'},
    ),
  );

  TmdbService(this._storage, this._webshare);

  static String normalizeGenreName(String raw) {
    final trimmed = raw.trim();
    final low = trimmed.toLowerCase();
    if (low == 'vědeckofantastický' ||
        low == 'vedeckofantasticky' ||
        low == 'science fiction') {
      return 'Sci-Fi';
    }
    return trimmed;
  }

  String _buildListCacheKey(String path, Map<String, String>? queryParams) {
    if (queryParams == null || queryParams.isEmpty) return path;
    final entries = queryParams.entries
        .where((e) => e.value.isNotEmpty && e.key != 'api_key')
        .toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    if (entries.isEmpty) return path;
    return '$path?${Uri(queryParameters: Map.fromEntries(entries)).query}';
  }

  Future<Map<String, dynamic>> fetchTmdb(
    AppSettings settings,
    String tmdbPath, {
    Map<String, String>? queryParams,
    bool useListCache = true,
    bool useMemTtlCache = true,
  }) async {
    final apiKey = settings.tmdbApiKey.trim();
    if (apiKey.isEmpty) {
      throw Exception('Zadejte TMDB API klíč v nastavení.');
    }

    final memKey = _buildListCacheKey(tmdbPath, queryParams);
    if (useMemTtlCache) {
      final memHit = _storage.getApiMemCache(memKey);
      if (memHit != null) return memHit;
    }

    final canCache = useListCache && !_detailPathRe.hasMatch(tmdbPath);
    Map<String, dynamic>? listCache;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    if (canCache) {
      listCache = _storage.loadTmdbListCache();
      final entry = listCache[memKey];
      if (entry is Map<String, dynamic> &&
          ((entry['expires_at'] as num?)?.toInt() ?? 0) > nowSec &&
          entry['data'] is Map<String, dynamic>) {
        final cachedMap = Map<String, dynamic>.from(entry['data'] as Map);
        if (useMemTtlCache) {
          _storage.setApiMemCache(memKey, cachedMap);
        }
        return cachedMap;
      }
    }

    final isBearer = apiKey.length > 45 || apiKey.contains('.');
    final params = <String, String>{...?queryParams};
    if (!isBearer) params['api_key'] = apiKey;
    params.removeWhere((k, v) => v.isEmpty);

    final uri = Uri.parse('$apiBase$tmdbPath').replace(
      queryParameters: params.isNotEmpty ? params : null,
    );
    final headers = <String, String>{'Accept': 'application/json'};
    if (isBearer) headers['Authorization'] = 'Bearer $apiKey';

    try {
      final resp = await _dio.getUri<Map<String, dynamic>>(
        uri,
        options: Options(headers: headers),
      );
      final payload = resp.data ?? const <String, dynamic>{};
      if (useMemTtlCache) {
        _storage.setApiMemCache(memKey, payload);
      }
      if (canCache && listCache != null) {
        listCache[memKey] = {
          'expires_at': nowSec + listCacheTtlSec,
          'data': payload,
        };
        await _storage.saveTmdbListCache(listCache);
      }
      return payload;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        throw Exception('Neplatný TMDB API klíč. Zkontrolujte nastavení.');
      }
      throw Exception(
          'TMDB chyba (${e.response?.statusCode ?? e.message ?? "síť"})');
    }
  }

  static VodInfo? parseVodInfo(
    Map<String, dynamic> details, {
    String mediaType = 'movie',
  }) {
    if (mediaType != 'movie') return null;

    final relDates = details['release_dates'];
    final results =
        (relDates is Map ? relDates['results'] : null) as List<dynamic>? ??
            const [];

    const preferredRegions = ['US', 'CZ', 'SK', 'GB'];
    final preferredDates = <DateTime>[];
    final anyDates = <DateTime>[];

    for (final regionEntry in results.whereType<Map>()) {
      final iso = (regionEntry['iso_3166_1'] ?? '').toString().toUpperCase();
      final isPref = preferredRegions.contains(iso);
      final entries = regionEntry['release_dates'];
      if (entries is! List) continue;

      for (final rd in entries.whereType<Map>()) {
        final type = int.tryParse((rd['type'] ?? '0').toString()) ?? 0;
        if (type != 4 && type != 5) continue;
        final rawDate = (rd['release_date'] ?? '').toString().trim();
        if (rawDate.length < 10) continue;
        final dateOnlyStr = rawDate.substring(0, 10);
        final dt = DateTime.tryParse(dateOnlyStr);
        if (dt == null) continue;
        final normalized = DateTime(dt.year, dt.month, dt.day);
        if (isPref) {
          preferredDates.add(normalized);
        } else {
          anyDates.add(normalized);
        }
      }
    }

    final pool = preferredDates.isNotEmpty ? preferredDates : anyDates;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (pool.isNotEmpty) {
      pool.sort();
      final earliest = pool.first;
      final isoDate =
          '${earliest.year}-${earliest.month.toString().padLeft(2, '0')}-${earliest.day.toString().padLeft(2, '0')}';
      if (!earliest.isAfter(today)) {
        return VodInfo(
          isOnVod: true,
          vodDate: isoDate,
          vodLabel: 'Na VOD',
        );
      } else {
        final dateLabel = earliest.year == now.year
            ? '${earliest.day}. ${earliest.month}.'
            : '${earliest.day}. ${earliest.month}. ${earliest.year}';
        return VodInfo(
          isOnVod: false,
          vodDate: isoDate,
          vodLabel: 'VOD od $dateLabel',
        );
      }
    }

    final relStr = (details['release_date'] ?? '').toString().trim();
    if (relStr.length >= 10) {
      final relDt = DateTime.tryParse(relStr.substring(0, 10));
      if (relDt != null) {
        final diffDays = today.difference(relDt).inDays;
        if (diffDays <= 240) {
          return const VodInfo(
            isOnVod: false,
            vodDate: '',
            vodLabel: 'Pouze v kinech',
          );
        }
      }
    }
    return null;
  }

  /// Preferuje grafické PNG logo z TMDB: cs -> en -> bez jazyka -> sk
  static String selectBestTmdbLogo(Map<String, dynamic>? imagesObj) {
    final logos = imagesObj?['logos'];
    if (logos is! List || logos.isEmpty) return '';

    int langRank(dynamic lang) {
      final norm = (lang ?? '').toString().toLowerCase().trim();
      if (norm == 'cs') return 4;
      if (norm == 'en') return 3;
      if (norm.isEmpty || norm == 'null') return 2;
      if (norm == 'sk') return 1;
      return 0;
    }

    final valid = logos
        .whereType<Map<String, dynamic>>()
        .where((lg) =>
            (lg['file_path'] ?? '').toString().isNotEmpty &&
            langRank(lg['iso_639_1']) > 0)
        .toList();
    if (valid.isEmpty) return '';

    valid.sort((a, b) {
      final rA = langRank(a['iso_639_1']);
      final rB = langRank(b['iso_639_1']);
      if (rA != rB) return rB.compareTo(rA);
      final pngA =
          a['file_path'].toString().toLowerCase().endsWith('.png') ? 1 : 0;
      final pngB =
          b['file_path'].toString().toLowerCase().endsWith('.png') ? 1 : 0;
      if (pngA != pngB) return pngB.compareTo(pngA);
      final vaA = (a['vote_average'] as num?)?.toDouble() ?? 0.0;
      final vaB = (b['vote_average'] as num?)?.toDouble() ?? 0.0;
      if (vaA != vaB) return vaB.compareTo(vaA);
      final vcA = (a['vote_count'] as num?)?.toInt() ?? 0;
      final vcB = (b['vote_count'] as num?)?.toInt() ?? 0;
      return vcB.compareTo(vcA);
    });

    return '$imgLogo${valid.first['file_path']}';
  }

  static List<String> _extractAlternativeTitles(Map<String, dynamic> details) {
    final altBlock = details['alternative_titles'];
    if (altBlock is! Map) return const [];
    final rawList =
        (altBlock['titles'] ?? altBlock['results'] ?? const []) as List;
    const allowedRegions = {'CZ', 'SK', 'US', 'GB'};
    final titles = <String>[];
    final seen = <String>{};
    for (final entry in rawList.whereType<Map>()) {
      final iso = (entry['iso_3166_1'] ?? '').toString().toUpperCase();
      final t = (entry['title'] ?? '').toString().trim();
      if (allowedRegions.contains(iso) &&
          t.isNotEmpty &&
          seen.add(t.toLowerCase())) {
        titles.add(t);
      }
    }
    return titles.take(12).toList();
  }

  static MediaItem normalizeItem(
    Map<String, dynamic> item, {
    String? forcedType,
  }) {
    final mediaType = forcedType ??
        ((item['media_type'] == 'tv' ||
                (item['first_air_date'] ?? '').toString().isNotEmpty)
            ? 'tv'
            : 'movie');
    final title = (item['title'] ?? item['name'] ?? '').toString();
    final origTitle =
        (item['original_title'] ?? item['original_name'] ?? title).toString();
    final releaseDate =
        (item['release_date'] ?? item['first_air_date'] ?? '').toString();
    final year = releaseDate.length >= 4 ? releaseDate.substring(0, 4) : '';
    final posterPath = (item['poster_path'] ?? '').toString();
    final backdropPath = (item['backdrop_path'] ?? '').toString();
    final voteAvg = item['vote_average'];
    final rating = voteAvg is num
        ? double.parse(voteAvg.toDouble().toStringAsFixed(1))
        : 0.0;

    return MediaItem(
      id: (item['id'] is int)
          ? item['id'] as int
          : int.tryParse(item['id'].toString()) ?? 0,
      mediaType: mediaType,
      imdbId: (item['imdb_id'] ?? '').toString(),
      title: title,
      originalTitle: origTitle,
      overview: (item['overview'] ?? '').toString(),
      year: year,
      releaseDate: releaseDate,
      poster: posterPath.isNotEmpty ? '$imgPoster$posterPath' : '',
      fanart: backdropPath.isNotEmpty ? '$imgBackdrop$backdropPath' : '',
      landscape: backdropPath.isNotEmpty ? '$imgLandscape$backdropPath' : '',
      rating: rating,
    );
  }

  Map<String, dynamic> _extractDetailFields(
    Map<String, dynamic> details,
    String mediaType,
  ) {
    int runtimeMin = 0;
    if (mediaType == 'movie') {
      runtimeMin = int.tryParse((details['runtime'] ?? '0').toString()) ?? 0;
    } else {
      final epRt = details['episode_run_time'];
      if (epRt is List && epRt.isNotEmpty) {
        runtimeMin = int.tryParse(epRt.first.toString()) ?? 45;
      } else {
        runtimeMin = 45;
      }
    }

    final genres = ((details['genres'] ?? const []) as List)
        .whereType<Map>()
        .map((g) => normalizeGenreName((g['name'] ?? '').toString()))
        .where((s) => s.isNotEmpty)
        .toList();

    final imagesMap = details['images'] is Map<String, dynamic>
        ? details['images'] as Map<String, dynamic>
        : null;
    final clearlogo = selectBestTmdbLogo(imagesMap);
    final voteAvg = details['vote_average'];
    final rating = voteAvg is num
        ? double.parse(voteAvg.toDouble().toStringAsFixed(1))
        : 0.0;
    final altTitles = _extractAlternativeTitles(details);
    final extIds = (details['external_ids'] is Map)
        ? details['external_ids'] as Map
        : const {};
    final imdbId = (details['imdb_id'] ?? extIds['imdb_id'] ?? '').toString();
    final releaseDate =
        (details['release_date'] ?? details['first_air_date'] ?? '').toString();
    final vodInfo = parseVodInfo(details, mediaType: mediaType);

    var bPath = (details['backdrop_path'] ?? '').toString();
    if (bPath.isEmpty && imagesMap != null) {
      final backdrops = imagesMap['backdrops'];
      if (backdrops is List && backdrops.isNotEmpty && backdrops.first is Map) {
        bPath = ((backdrops.first as Map)['file_path'] ?? '').toString();
      }
    }
    final pPath = (details['poster_path'] ?? '').toString();
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    return {
      'imdb_id': imdbId,
      'duration': runtimeMin > 0 ? runtimeMin * 60 : 0,
      'genres': genres,
      'clearlogo': clearlogo,
      'tagline': (details['tagline'] ?? '').toString(),
      'overview': (details['overview'] ?? '').toString(),
      'rating': rating,
      'release_date': releaseDate,
      'alt_titles': altTitles,
      'poster': pPath.isNotEmpty ? '$imgPoster$pPath' : '',
      'fanart': bPath.isNotEmpty ? '$imgBackdrop$bPath' : '',
      'landscape': bPath.isNotEmpty ? '$imgLandscape$bPath' : '',
      if (vodInfo != null) 'vod_info': vodInfo.toJson(),
      'af_images_ok': true,
      'vod_ok': true,
      'expires_at': nowSec + cacheTtlSec,
    };
  }

  Future<Map<String, dynamic>> getDetailCached(
    AppSettings settings,
    String mediaType,
    int tmdbId,
  ) async {
    final cacheKey = '$mediaType:$tmdbId';
    final cache = _storage.loadTmdbCache();
    final cached = cache[cacheKey];
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    if (cached is Map<String, dynamic> &&
        ((cached['expires_at'] as num?)?.toInt() ?? 0) > nowSec &&
        cached.containsKey('alt_titles') &&
        cached.containsKey('imdb_id') &&
        cached['af_images_ok'] == true &&
        cached['vod_ok'] == true) {
      return cached;
    }

    final appendStr = mediaType == 'movie'
        ? 'external_ids,alternative_titles,images,release_dates'
        : 'external_ids,alternative_titles,images';
    final details = await fetchTmdb(
      settings,
      '/$mediaType/$tmdbId',
      queryParams: {
        'language': 'cs-CZ',
        'append_to_response': appendStr,
        'include_image_language': 'cs,en,sk,null',
      },
    );
    final fields = _extractDetailFields(details, mediaType);
    cache[cacheKey] = fields;
    await _storage.saveTmdbCache(cache);
    return fields;
  }

  Future<List<MediaItem>> enrichCatalogVodInfoParallel(
    AppSettings settings,
    List<MediaItem> items,
  ) async {
    if (items.isEmpty || !settings.hasTmdbKey) return items;
    final curYear = DateTime.now().year;
    final out = List<MediaItem>.from(items);
    final indices = <int>[];

    for (int i = 0; i < out.length; i++) {
      final it = out[i];
      if (it.mediaType != 'movie' || it.id <= 0 || it.vodInfo != null) continue;
      final y = int.tryParse(it.year.trim());
      if (y != null && y >= curYear - 1) {
        indices.add(i);
      }
    }
    if (indices.isEmpty) return out;

    for (int start = 0; start < indices.length; start += 6) {
      final chunk = indices.skip(start).take(6);
      await Future.wait(chunk.map((idx) async {
        final it = out[idx];
        try {
          final det = await getDetailCached(settings, 'movie', it.id);
          final vod = VodInfo.tryParse(det['vod_info']);
          if (vod != null) {
            out[idx] = it.copyWith(vodInfo: vod);
          }
        } catch (_) {}
      }));
    }
    return out;
  }

  Future<List<MediaItem>> getRecommendations(
    AppSettings settings,
    int tmdbId, {
    String mediaType = 'movie',
    int limit = 12,
  }) async {
    if (tmdbId <= 0 || !settings.hasTmdbKey) return [];
    try {
      var data = await fetchTmdb(
        settings,
        '/$mediaType/$tmdbId/recommendations',
        queryParams: const {'language': 'cs-CZ', 'page': '1'},
      );
      var results = ((data['results'] ?? const []) as List)
          .whereType<Map<String, dynamic>>()
          .where((r) => (r['poster_path'] ?? '').toString().isNotEmpty)
          .toList();
      if (results.isEmpty) {
        data = await fetchTmdb(
          settings,
          '/$mediaType/$tmdbId/similar',
          queryParams: const {'language': 'cs-CZ', 'page': '1'},
        );
        results = ((data['results'] ?? const []) as List)
            .whereType<Map<String, dynamic>>()
            .where((r) => (r['poster_path'] ?? '').toString().isNotEmpty)
            .toList();
      }
      return results
          .take(limit)
          .map((r) => normalizeItem(r, forcedType: mediaType))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<MediaDetail> getFullMediaDetail(
    AppSettings settings,
    String mediaType,
    int tmdbId,
  ) async {
    final appendStr = mediaType == 'movie'
        ? 'external_ids,alternative_titles,images,credits,videos,release_dates'
        : 'external_ids,alternative_titles,images,credits,videos';
    final details = await fetchTmdb(
      settings,
      '/$mediaType/$tmdbId',
      queryParams: {
        'language': 'cs-CZ',
        'append_to_response': appendStr,
        'include_image_language': 'cs,en,sk,null',
      },
      useListCache: false,
    );

    final fields = _extractDetailFields(details, mediaType);
    final cache = _storage.loadTmdbCache();
    cache['$mediaType:$tmdbId'] = fields;
    await _storage.saveTmdbCache(cache);

    final vodInfo = VodInfo.tryParse(fields['vod_info']);
    var item = normalizeItem(details, forcedType: mediaType).copyWith(
      imdbId: (fields['imdb_id'] ?? '').toString(),
      duration: (fields['duration'] as int?) ?? 0,
      genres: List<String>.from(fields['genres'] as List),
      clearlogo: (fields['clearlogo'] ?? '').toString(),
      tagline: (fields['tagline'] ?? '').toString(),
      overview: ((fields['overview'] ?? '').toString().isNotEmpty)
          ? fields['overview'].toString()
          : null,
      rating: (fields['rating'] as double?) ?? 0.0,
      altTitles: List<String>.from(fields['alt_titles'] as List),
      poster: ((fields['poster'] ?? '').toString().isNotEmpty)
          ? fields['poster'].toString()
          : null,
      fanart: ((fields['fanart'] ?? '').toString().isNotEmpty)
          ? fields['fanart'].toString()
          : null,
      landscape: ((fields['landscape'] ?? '').toString().isNotEmpty)
          ? fields['landscape'].toString()
          : null,
      vodInfo: vodInfo,
    );

    final credits = (details['credits'] is Map)
        ? details['credits'] as Map
        : const {};
    final castList = <PersonCredit>[];
    for (final c in ((credits['cast'] ?? const []) as List).take(20)) {
      if (c is! Map) continue;
      final cid = int.tryParse((c['id'] ?? '').toString());
      final cname = (c['name'] ?? '').toString();
      if (cid == null || cname.isEmpty) continue;
      final pp = (c['profile_path'] ?? '').toString();
      castList.add(PersonCredit(
        id: cid,
        name: cname,
        role: (c['character'] ?? '').toString(),
        profile: pp.isNotEmpty ? '$imgPerson$pp' : '',
      ));
    }

    final crewList = <PersonCredit>[];
    final seenCrew = <int>{};
    for (final cr in ((credits['crew'] ?? const []) as List)) {
      if (cr is! Map) continue;
      final job = (cr['job'] ?? '').toString();
      if (!const {
        'director',
        'writer',
        'screenplay',
        'creator',
        'executive producer',
      }.contains(job.toLowerCase())) {
        continue;
      }
      final cid = int.tryParse((cr['id'] ?? '').toString());
      if (cid == null || !seenCrew.add(cid)) continue;
      final pp = (cr['profile_path'] ?? '').toString();
      crewList.add(PersonCredit(
        id: cid,
        name: (cr['name'] ?? '').toString(),
        role: translatePersonDepartment(job, cr['gender']),
        profile: pp.isNotEmpty ? '$imgPerson$pp' : '',
      ));
      if (crewList.length >= 8) break;
    }

    final seasons = <TvSeason>[];
    if (mediaType == 'tv') {
      for (final s in ((details['seasons'] ?? const []) as List)) {
        if (s is! Map) continue;
        final sNum = int.tryParse((s['season_number'] ?? '0').toString()) ?? 0;
        if (sNum <= 0) continue;
        final sp = (s['poster_path'] ?? '').toString();
        seasons.add(TvSeason(
          seasonNumber: sNum,
          name: (s['name'] ?? 'Série $sNum').toString(),
          episodeCount:
              int.tryParse((s['episode_count'] ?? '0').toString()) ?? 0,
          poster: sp.isNotEmpty ? '$imgPoster$sp' : item.poster,
          airDate: (s['air_date'] ?? '').toString(),
        ));
      }
    }

    var ytVideos =
        (((details['videos'] as Map?)?['results'] ?? const []) as List)
            .whereType<Map<String, dynamic>>()
            .where((v) =>
                v['site'] == 'YouTube' &&
                (v['key'] ?? '').toString().isNotEmpty)
            .toList();
    if (ytVideos.isEmpty) {
      try {
        final enVids = await fetchTmdb(
          settings,
          '/$mediaType/$tmdbId/videos',
          queryParams: const {'language': 'en-US'},
          useListCache: false,
        );
        ytVideos = ((enVids['results'] ?? const []) as List)
            .whereType<Map<String, dynamic>>()
            .where((v) =>
                v['site'] == 'YouTube' &&
                (v['key'] ?? '').toString().isNotEmpty)
            .toList();
      } catch (_) {}
    }
    ytVideos.sort((a, b) {
      final tA = a['type'].toString().toLowerCase() == 'trailer' ? 0 : 1;
      final tB = b['type'].toString().toLowerCase() == 'trailer' ? 0 : 1;
      return tA.compareTo(tB);
    });
    final trailerKey =
        ytVideos.isNotEmpty ? ytVideos.first['key'].toString() : '';

    final similar = await getRecommendations(
      settings,
      tmdbId,
      mediaType: mediaType,
      limit: 12,
    );

    if (settings.hasWebshareCreds) {
      try {
        final enriched =
            await _webshare.enrichLanguagesParallel(settings, [item]);
        if (enriched.isNotEmpty) item = enriched.first;
      } catch (_) {}
    }

    return MediaDetail(
      item: item,
      seasons: seasons,
      cast: castList,
      crew: crewList,
      trailerKey: trailerKey,
      similar: similar,
    );
  }

  Future<List<TvEpisode>> getTvSeasonEpisodes(
    AppSettings settings,
    int tvId,
    int season,
  ) async {
    final seasonData = await fetchTmdb(
      settings,
      '/tv/$tvId/season/$season',
      queryParams: const {'language': 'cs-CZ'},
    );
    final episodes = <TvEpisode>[];
    for (final ep in ((seasonData['episodes'] ?? const []) as List)) {
      if (ep is! Map) continue;
      final epNum = int.tryParse((ep['episode_number'] ?? '0').toString()) ?? 0;
      final sNum =
          int.tryParse((ep['season_number'] ?? season).toString()) ?? season;
      final rt = int.tryParse((ep['runtime'] ?? '0').toString()) ?? 0;
      final sp = (ep['still_path'] ?? '').toString();
      final va = ep['vote_average'];
      episodes.add(TvEpisode(
        season: sNum,
        episode: epNum,
        name: (ep['name'] ?? 'Epizoda $epNum').toString(),
        overview: (ep['overview'] ?? '').toString(),
        airDate: (ep['air_date'] ?? '').toString(),
        duration: rt > 0 ? rt * 60 : 0,
        runtimeMin: rt,
        rating:
            va is num ? double.parse(va.toDouble().toStringAsFixed(1)) : 0.0,
        still: sp.isNotEmpty ? '$imgLandscape$sp' : '',
      ));
    }
    return episodes;
  }

  static String translatePersonDepartment(dynamic dept, dynamic gender) {
    final raw = (dept ?? '').toString().trim();
    final low = raw.toLowerCase();
    if (low.isEmpty) return '';
    if (low == 'acting') {
      final g = int.tryParse((gender ?? 0).toString()) ?? 0;
      return g == 1 ? 'Herečka' : 'Herec';
    }
    return _personDeptCs[low] ?? raw;
  }

  static String formatCzechDate(String? dateStr) {
    final raw = (dateStr ?? '').trim();
    if (raw.isEmpty) return '';
    final parts = raw.split('-');
    if (parts.length == 3) {
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final d = int.tryParse(parts[2]);
      if (y != null && m != null && d != null) {
        return '$d. $m. $y';
      }
    }
    return raw;
  }

  List<Map<String, dynamic>> _filterAndSortPeople(List<dynamic> rawResults) {
    final byId = <int, Map<String, dynamic>>{};
    for (final p in rawResults.whereType<Map<String, dynamic>>()) {
      final name = (p['name'] ?? '').toString();
      final pid = int.tryParse((p['id'] ?? '').toString());
      if (name.isEmpty || pid == null) continue;
      final existing = byId[pid];
      if (existing == null) {
        byId[pid] = p;
      } else {
        final exPop = (existing['popularity'] as num?)?.toDouble() ?? 0.0;
        final newPop = (p['popularity'] as num?)?.toDouble() ?? 0.0;
        if (newPop > exPop) byId[pid] = p;
      }
    }

    final unique = byId.values.toList()
      ..sort((a, b) {
        final pA = (a['popularity'] as num?)?.toDouble() ?? 0.0;
        final pB = (b['popularity'] as num?)?.toDouble() ?? 0.0;
        return pB.compareTo(pA);
      });

    final hasRelevant = unique.any((p) =>
        (p['profile_path'] ?? '').toString().isNotEmpty ||
        ((p['known_for'] as List?)?.isNotEmpty ?? false));
    if (!hasRelevant) return unique;

    final namesWithPhoto = unique
        .where((p) => (p['profile_path'] ?? '').toString().isNotEmpty)
        .map((p) => StreamParser.normalizeCompareTitle(p['name']?.toString()))
        .toSet();

    final filtered = unique.where((p) {
      final hasPhoto = (p['profile_path'] ?? '').toString().isNotEmpty;
      final hasKnown = (p['known_for'] as List?)?.isNotEmpty ?? false;
      if (!hasPhoto && !hasKnown) return false;
      if (!hasPhoto &&
          namesWithPhoto.contains(
              StreamParser.normalizeCompareTitle(p['name']?.toString()))) {
        return false;
      }
      return true;
    }).toList();

    return filtered.isNotEmpty ? filtered : unique;
  }

  Future<Map<String, dynamic>> _fetchPersonDetailLocalized(
    AppSettings settings,
    int personId,
  ) async {
    final csData = await fetchTmdb(
      settings,
      '/person/$personId',
      queryParams: const {'language': 'cs-CZ'},
    );
    var bio = (csData['biography'] ?? '').toString().trim();
    final merged = Map<String, dynamic>.from(csData);
    if (bio.isEmpty) {
      try {
        final enData = await fetchTmdb(
          settings,
          '/person/$personId',
          queryParams: const {'language': 'en-US'},
        );
        bio = (enData['biography'] ?? '').toString().trim();
        for (final field in const [
          'birthday',
          'place_of_birth',
          'known_for_department',
          'profile_path',
          'gender',
        ]) {
          if ((merged[field] == null || merged[field].toString().isEmpty) &&
              enData[field] != null) {
            merged[field] = enData[field];
          }
        }
      } catch (_) {}
    }
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return {
      'birthday': (merged['birthday'] ?? '').toString(),
      'place_of_birth': (merged['place_of_birth'] ?? '').toString(),
      'biography': bio,
      'known_for_department': (merged['known_for_department'] ?? '').toString(),
      'gender': int.tryParse((merged['gender'] ?? '0').toString()) ?? 0,
      'profile_path': (merged['profile_path'] ?? '').toString(),
      'expires_at': nowSec + personCacheTtlSec,
    };
  }

  Future<List<PersonSearchItem>> searchPeople(
    AppSettings settings,
    String query, {
    int page = 1,
  }) async {
    final data = await fetchTmdb(
      settings,
      '/search/person',
      queryParams: {
        'language': 'cs-CZ',
        'query': query,
        'include_adult': 'false',
        'page': page.toString(),
      },
    );
    final people = _filterAndSortPeople((data['results'] ?? const []) as List);
    final cache = _storage.loadTmdbPersonCache();
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final missingIds = <int>[];
    final detailsMap = <String, Map<String, dynamic>>{};

    for (int i = 0; i < people.length; i++) {
      final pidKey = people[i]['id'].toString();
      final cached = cache[pidKey];
      if (cached is Map<String, dynamic> &&
          ((cached['expires_at'] as num?)?.toInt() ?? 0) > nowSec &&
          cached.containsKey('biography')) {
        detailsMap[pidKey] = cached;
      } else if (i < 12) {
        missingIds.add(int.parse(pidKey));
      }
    }

    if (missingIds.isNotEmpty) {
      final fetched = await Future.wait(missingIds.map((pid) async {
        try {
          return MapEntry(
              pid.toString(), await _fetchPersonDetailLocalized(settings, pid));
        } catch (_) {
          return null;
        }
      }));
      for (final entry
          in fetched.whereType<MapEntry<String, Map<String, dynamic>>>()) {
        cache[entry.key] = entry.value;
        detailsMap[entry.key] = entry.value;
      }
      await _storage.saveTmdbPersonCache(cache);
    }

    return people.map((p) {
      final pid = int.parse(p['id'].toString());
      final det = detailsMap[pid.toString()] ?? const <String, dynamic>{};
      final pp = (p['profile_path'] ?? det['profile_path'] ?? '').toString();
      final known = List<Map<String, dynamic>>.from(
        ((p['known_for'] ?? const []) as List).whereType<Map<String, dynamic>>(),
      )..sort((a, b) {
          final pA = (a['popularity'] as num?)?.toDouble() ?? 0.0;
          final pB = (b['popularity'] as num?)?.toDouble() ?? 0.0;
          return pB.compareTo(pA);
        });
      var fanart = '';
      for (final kf in known) {
        final bd = (kf['backdrop_path'] ?? '').toString();
        if (bd.isNotEmpty) {
          fanart = '$imgBackdrop$bd';
          break;
        }
      }
      final dept = translatePersonDepartment(
        det['known_for_department'] ?? p['known_for_department'],
        det['gender'] ?? p['gender'],
      );
      return PersonSearchItem(
        id: pid,
        name: (p['name'] ?? '').toString().trim(),
        poster: pp.isNotEmpty ? '$imgPerson$pp' : '',
        fanart: fanart,
        department: dept,
        plot: (det['biography'] ?? '')
            .toString()
            .replaceAll(_multiSpaceRe, ' ')
            .trim(),
      );
    }).toList();
  }

  Future<PersonProfile> getPersonProfileAndCredits(
    AppSettings settings,
    int personId,
  ) async {
    final person = Map<String, dynamic>.from(await fetchTmdb(
      settings,
      '/person/$personId',
      queryParams: const {
        'language': 'cs-CZ',
        'append_to_response': 'combined_credits',
      },
      useListCache: false,
    ));

    var bioText = (person['biography'] ?? '').toString().trim();
    if (bioText.isEmpty) {
      try {
        final enPerson = await fetchTmdb(
          settings,
          '/person/$personId',
          queryParams: const {'language': 'en-US'},
          useListCache: false,
        );
        bioText = (enPerson['biography'] ?? '').toString().trim();
        for (final field in const [
          'birthday',
          'place_of_birth',
          'known_for_department',
          'profile_path',
          'gender',
        ]) {
          if ((person[field] == null || person[field].toString().isEmpty) &&
              enPerson[field] != null) {
            person[field] = enPerson[field];
          }
        }
      } catch (_) {}
    }

    final credits = (person['combined_credits'] is Map)
        ? person['combined_credits'] as Map
        : const {};
    final personGender = person['gender'] ?? 0;
    final rawCast = ((credits['cast'] ?? const []) as List)
        .whereType<Map<String, dynamic>>()
        .toList();
    final rawCrew = ((credits['crew'] ?? const []) as List)
        .whereType<Map<String, dynamic>>()
        .toList();

    String creditRoleLine(Map<String, dynamic> raw, bool isCast) {
      if (isCast) {
        final ch = (raw['character'] ?? '').toString().trim();
        return ch.isNotEmpty ? 'Role: $ch' : '';
      }
      final jobRaw = (raw['job'] ?? raw['department'] ?? '').toString().trim();
      final jobCs = translatePersonDepartment(jobRaw, personGender);
      return jobCs.isNotEmpty ? 'Pozice: $jobCs' : '';
    }

    List<MediaItem> buildCreditBucket({String? filterType}) {
      final bucket = <String, (double, MediaItem)>{};
      final allRaw = [
        for (final r in rawCast) (r, true),
        for (final r in rawCrew) (r, false),
      ];
      for (final (raw, isCast) in allRaw) {
        final mtype = (raw['media_type'] ?? '').toString();
        if (mtype != 'movie' && mtype != 'tv') continue;
        if ((raw['poster_path'] ?? '').toString().isEmpty) continue;
        if (filterType != null && mtype != filterType) continue;
        final key = '$mtype:${raw['id']}';
        final pop = (raw['popularity'] as num?)?.toDouble() ?? 0.0;
        final roleTxt = creditRoleLine(raw, isCast);
        if (!bucket.containsKey(key)) {
          final norm = normalizeItem(raw, forcedType: mtype)
              .copyWith(roleLine: roleTxt);
          bucket[key] = (pop, norm);
        } else {
          final (oldPop, oldItem) = bucket[key]!;
          final bestPop = pop > oldPop ? pop : oldPop;
          final bestRole =
              oldItem.roleLine.isEmpty ? roleTxt : oldItem.roleLine;
          bucket[key] = (bestPop, oldItem.copyWith(roleLine: bestRole));
        }
      }
      final list = bucket.values.toList()
        ..sort((a, b) {
          if (a.$1 != b.$1) return b.$1.compareTo(a.$1);
          return b.$2.rating.compareTo(a.$2.rating);
        });
      return list.map((e) => e.$2).toList();
    }

    final knownItems = buildCreditBucket().take(40).toList();
    final movieItems = buildCreditBucket(filterType: 'movie').take(60).toList();
    final tvItems = buildCreditBucket(filterType: 'tv').take(60).toList();

    final allSorted = [...rawCast, ...rawCrew]..sort((a, b) {
        final pA = (a['popularity'] as num?)?.toDouble() ?? 0.0;
        final pB = (b['popularity'] as num?)?.toDouble() ?? 0.0;
        return pB.compareTo(pA);
      });
    var bestFanart = '';
    for (final r in allSorted) {
      final bd = (r['backdrop_path'] ?? '').toString();
      if (bd.isNotEmpty) {
        bestFanart = '$imgLandscape$bd';
        break;
      }
    }
    final pp = (person['profile_path'] ?? '').toString();

    return PersonProfile(
      id: int.tryParse((person['id'] ?? personId).toString()) ?? personId,
      name: (person['name'] ?? '').toString(),
      department:
          translatePersonDepartment(person['known_for_department'], personGender),
      birthday: formatCzechDate(person['birthday']?.toString()),
      placeOfBirth: (person['place_of_birth'] ?? '').toString(),
      biography: bioText,
      profile: pp.isNotEmpty ? '$imgPerson$pp' : '',
      fanart: bestFanart,
      known: knownItems,
      movies: movieItems,
      tv: tvItems,
    );
  }

  Future<FeedPageResult> searchMedia(
    AppSettings settings, {
    required String mode,
    required String query,
    int page = 1,
  }) async {
    if (mode == 'multi') {
      final data = await fetchTmdb(
        settings,
        '/search/multi',
        queryParams: {
          'language': 'cs-CZ',
          'query': query,
          'include_adult': 'false',
          'page': page.toString(),
        },
      );
      final items = ((data['results'] ?? const []) as List)
          .whereType<Map<String, dynamic>>()
          .where((r) =>
              (r['media_type'] == 'movie' || r['media_type'] == 'tv') &&
              (r['poster_path'] ?? '').toString().isNotEmpty)
          .map((r) => normalizeItem(r, forcedType: r['media_type'].toString()))
          .toList();
      final totalPages =
          int.tryParse((data['total_pages'] ?? '1').toString()) ?? 1;
      return FeedPageResult(
        items: items,
        page: page,
        totalPages: totalPages,
        hasNext: page < totalPages,
      );
    }

    final mtype = mode == 'tv' ? 'tv' : 'movie';
    final data = await fetchTmdb(
      settings,
      '/search/$mtype',
      queryParams: {
        'language': 'cs-CZ',
        'query': query,
        'include_adult': 'false',
        'page': page.toString(),
      },
    );
    final items = ((data['results'] ?? const []) as List)
        .whereType<Map<String, dynamic>>()
        .where((r) => (r['poster_path'] ?? '').toString().isNotEmpty)
        .map((r) => normalizeItem(r, forcedType: mtype))
        .toList();
    final totalPages =
        int.tryParse((data['total_pages'] ?? '1').toString()) ?? 1;
    return FeedPageResult(
      items: items,
      page: page,
      totalPages: totalPages,
      hasNext: page < totalPages,
    );
  }

  Future<List<GenreOption>> getGenres(
    AppSettings settings, {
    String mediaType = 'movie',
  }) async {
    final data = await fetchTmdb(
      settings,
      '/genre/$mediaType/list',
      queryParams: const {'language': 'cs-CZ'},
    );
    return ((data['genres'] ?? const []) as List)
        .whereType<Map<String, dynamic>>()
        .map((g) => GenreOption(
              id: int.tryParse((g['id'] ?? '0').toString()) ?? 0,
              name: normalizeGenreName((g['name'] ?? '').toString()),
            ))
        .where((g) => g.id > 0 && g.name.isNotEmpty)
        .toList();
  }

  Future<FeedPageResult> collectDubbedReleases(
    AppSettings settings,
    String mediaType, {
    int dispPage = 1,
    int startTmdbPage = 1,
  }) async {
    if (!settings.hasWebshareCreds) {
      throw Exception(
          'Pro filtrování dabovaných novinek zadejte přihlašovací údaje Webshare.cz v nastavení.');
    }

    final dateField =
        mediaType == 'movie' ? 'primary_release_date' : 'first_air_date';
    final now = DateTime.now();
    String fmtDate(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final todayStr = fmtDate(now);
    final nineMonthsAgo = fmtDate(now.subtract(const Duration(days: 275)));

    final collected = <MediaItem>[];
    final seenIds = <int>{};
    var curTmdbPage = startTmdbPage < 1 ? 1 : startTmdbPage;
    var totalPages = curTmdbPage;
    const maxPagesToScan = 6;

    for (int step = 0; step < maxPagesToScan; step++) {
      final data = await fetchTmdb(
        settings,
        '/discover/$mediaType',
        queryParams: {
          'language': 'cs-CZ',
          'sort_by': 'popularity.desc',
          '$dateField.gte': nineMonthsAgo,
          '$dateField.lte': todayStr,
          'page': curTmdbPage.toString(),
        },
      );
      totalPages = int.tryParse((data['total_pages'] ?? '1').toString()) ?? 1;
      final batch = ((data['results'] ?? const []) as List)
          .whereType<Map<String, dynamic>>()
          .where((r) =>
              (r['poster_path'] ?? '').toString().isNotEmpty &&
              !seenIds.contains(r['id']))
          .map((r) => normalizeItem(r, forcedType: mediaType))
          .toList();

      if (batch.isNotEmpty) {
        final enriched =
            await _webshare.enrichLanguagesParallel(settings, batch);
        for (final it in enriched) {
          seenIds.add(it.id);
          if (it.hasCzDub || it.langTags.contains('CZ')) {
            collected.add(it);
          }
        }
      }

      if (collected.length >= minDubbedPageItems || curTmdbPage >= totalPages) {
        break;
      }
      curTmdbPage++;
    }

    final nextTmdb = curTmdbPage + 1;
    return FeedPageResult(
      items: collected,
      page: dispPage,
      totalPages: totalPages,
      nextTmdbPage: nextTmdb <= totalPages ? nextTmdb : null,
      hasNext: nextTmdb <= totalPages,
    );
  }

  Future<FeedPageResult> fetchFeed(
    AppSettings settings, {
    String mediaType = 'movie',
    String feed = 'popular',
    int page = 1,
    int tmdbPage = 1,
    String genreId = '',
  }) async {
    if (feed == 'new_dubbed') {
      return collectDubbedReleases(
        settings,
        mediaType,
        dispPage: page,
        startTmdbPage: tmdbPage,
      );
    }

    final dateField =
        mediaType == 'movie' ? 'primary_release_date' : 'first_air_date';
    final now = DateTime.now();
    String fmtDate(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final todayStr = fmtDate(now);

    late Map<String, dynamic> data;
    if (feed == 'trending') {
      data = await fetchTmdb(
        settings,
        '/trending/$mediaType/week',
        queryParams: {'language': 'cs-CZ', 'page': page.toString()},
      );
    } else if (feed == 'new_releases' || feed == 'on_the_air') {
      final ep = (mediaType == 'movie' && feed == 'new_releases')
          ? '/movie/now_playing'
          : '/tv/on_the_air';
      final params = {'language': 'cs-CZ', 'page': page.toString()};
      if (feed == 'new_releases') params['region'] = 'CZ';
      data = await fetchTmdb(settings, ep, queryParams: params);
    } else if (feed == 'top_rated') {
      data = await fetchTmdb(
        settings,
        '/discover/$mediaType',
        queryParams: {
          'language': 'cs-CZ',
          'sort_by': 'vote_average.desc',
          'vote_count.gte': '500',
          'page': page.toString(),
        },
      );
    } else if (feed == 'cz_sk') {
      data = await fetchTmdb(
        settings,
        '/discover/$mediaType',
        queryParams: {
          'language': 'cs-CZ',
          'with_origin_country': 'CZ|SK',
          'sort_by': 'popularity.desc',
          'page': page.toString(),
        },
      );
    } else if (feed == 'kids') {
      data = await fetchTmdb(
        settings,
        '/discover/$mediaType',
        queryParams: {
          'language': 'cs-CZ',
          'with_genres': '10751|16',
          'sort_by': 'popularity.desc',
          'page': page.toString(),
        },
      );
    } else if (feed == 'genre' && genreId.isNotEmpty) {
      final twoYearsAgo = fmtDate(now.subtract(const Duration(days: 730)));
      data = await fetchTmdb(
        settings,
        '/discover/$mediaType',
        queryParams: {
          'language': 'cs-CZ',
          'with_genres': genreId,
          '$dateField.gte': twoYearsAgo,
          '$dateField.lte': todayStr,
          'sort_by': 'popularity.desc',
          'page': page.toString(),
        },
      );
    } else {
      data = await fetchTmdb(
        settings,
        '/$mediaType/popular',
        queryParams: {'language': 'cs-CZ', 'page': page.toString()},
      );
    }

    final items = ((data['results'] ?? const []) as List)
        .whereType<Map<String, dynamic>>()
        .where((r) => (r['poster_path'] ?? '').toString().isNotEmpty)
        .map((r) => normalizeItem(r, forcedType: mediaType))
        .toList();
    final totalPages =
        int.tryParse((data['total_pages'] ?? '1').toString()) ?? 1;

    return FeedPageResult(
      items: items,
      page: page,
      totalPages: totalPages,
      hasNext: page < totalPages,
    );
  }

  Future<List<MediaItem>> matchCsfdTipsParallel(
    AppSettings settings,
    List<CsfdTip> tips,
  ) async {
    if (tips.isEmpty) return [];
    final hasTmdb = settings.hasTmdbKey;

    Future<MediaItem> matchOne(CsfdTip tip) async {
      final fallback = MediaItem(
        id: 0,
        mediaType: 'movie',
        title: tip.title,
        originalTitle: tip.title,
        year: tip.year,
      );
      if (!hasTmdb) return fallback;

      try {
        var data = await fetchTmdb(
          settings,
          '/search/movie',
          queryParams: {
            'language': 'cs-CZ',
            'query': tip.title,
            'include_adult': 'false',
            'page': '1',
            if (tip.year.isNotEmpty) 'year': tip.year,
          },
        );
        var raw = ((data['results'] ?? const []) as List)
            .whereType<Map<String, dynamic>>()
            .toList();
        var results = raw
            .where((r) => (r['poster_path'] ?? '').toString().isNotEmpty)
            .toList();
        if (results.isEmpty && raw.isNotEmpty) results = raw;

        if (results.isEmpty && tip.year.isNotEmpty) {
          data = await fetchTmdb(
            settings,
            '/search/movie',
            queryParams: {
              'language': 'cs-CZ',
              'query': tip.title,
              'include_adult': 'false',
              'page': '1',
            },
          );
          raw = ((data['results'] ?? const []) as List)
              .whereType<Map<String, dynamic>>()
              .toList();
          results = raw
              .where((r) => (r['poster_path'] ?? '').toString().isNotEmpty)
              .toList();
          if (results.isEmpty && raw.isNotEmpty) results = raw;
        }
        if (results.isEmpty) return fallback;

        var item = normalizeItem(results.first, forcedType: 'movie');
        try {
          final detail = await getDetailCached(settings, 'movie', item.id);
          item = item.copyWith(
            imdbId: item.imdbId.isNotEmpty
                ? item.imdbId
                : (detail['imdb_id'] ?? '').toString(),
            duration: (detail['duration'] as int?) ?? 0,
            clearlogo: (detail['clearlogo'] ?? '').toString(),
            genres: List<String>.from((detail['genres'] ?? const []) as List),
            tagline: (detail['tagline'] ?? '').toString(),
            altTitles:
                List<String>.from((detail['alt_titles'] ?? const []) as List),
            landscape: ((detail['landscape'] ?? '').toString().isNotEmpty)
                ? detail['landscape'].toString()
                : item.landscape,
            overview: item.overview.isEmpty
                ? (detail['overview'] ?? '').toString()
                : item.overview,
            rating: item.rating == 0.0
                ? ((detail['rating'] as num?)?.toDouble() ?? 0.0)
                : item.rating,
            vodInfo: VodInfo.tryParse(detail['vod_info']),
          );
        } catch (_) {}
        return item;
      } catch (_) {
        return fallback;
      }
    }

    final matched = List<MediaItem?>.filled(tips.length, null);
    for (int start = 0; start < tips.length; start += 8) {
      final end = (start + 8).clamp(0, tips.length);
      final batchRes = await Future.wait(
        List.generate(end - start, (i) => matchOne(tips[start + i])),
      );
      for (int i = 0; i < batchRes.length; i++) {
        matched[start + i] = batchRes[i];
      }
    }

    var items = matched.whereType<MediaItem>().toList();
    if (settings.hasWebshareCreds) {
      final validTmdb = items.where((it) => it.id > 0).toList();
      if (validTmdb.isNotEmpty) {
        try {
          final enriched =
              await _webshare.enrichLanguagesParallel(settings, validTmdb);
          final enrichedMap = {
            for (final e in enriched) '${e.mediaType}:${e.id}': e,
          };
          items = items
              .map((it) => it.id > 0 ? (enrichedMap[it.uniqueKey] ?? it) : it)
              .toList();
        } catch (_) {}
      }
    }

    final combined = <(int, int, int, MediaItem)>[];
    final now = DateTime.now();
    for (int i = 0; i < tips.length; i++) {
      final tip = tips[i];
      final prog = CsfdTvService.classifyBroadcastStatus(tip, now: now);
      final enrichedItem = items[i].copyWith(
        csfdStation: tip.station,
        csfdStationLogo: tip.stationLogoUrl,
        csfdStart: tip.start,
        csfdEnd: tip.end,
        csfdStatus: prog.status,
        csfdPct: prog.pct,
        csfdElapsed: prog.elapsed,
        csfdRemaining: prog.remaining,
      );
      combined.add((prog.bucket, prog.startSortMin, i, enrichedItem));
    }

    combined.sort((a, b) {
      if (a.$1 != b.$1) return a.$1.compareTo(b.$1);
      if (a.$2 != b.$2) return a.$2.compareTo(b.$2);
      return a.$3.compareTo(b.$3);
    });
    return combined.map((e) => e.$4).toList();
  }
}