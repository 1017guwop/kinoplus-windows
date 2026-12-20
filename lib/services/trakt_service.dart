import 'package:dio/dio.dart';

import '../models/models.dart';
import 'tmdb_service.dart';

class TraktService {
  static const String apiBase = 'https://api.trakt.tv';
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 8),
    ),
  );

  Future<dynamic> _request(
    String path, {
    Map<String, dynamic>? payload,
    String accessToken = '',
    required String clientId,
  }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'trakt-api-version': '2',
      'trakt-api-key': clientId,
    };
    if (accessToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $accessToken';
    }
    final resp = await _dio.request<dynamic>(
      '$apiBase$path',
      data: payload,
      options: Options(
        method: payload != null ? 'POST' : 'GET',
        headers: headers,
      ),
    );
    return resp.data;
  }

  Future<(String?, TraktSession?)> ensureAccessToken(
    AppSettings settings,
    TraktSession? session,
  ) async {
    if (session == null || session.accessToken.isEmpty) {
      return (null, session);
    }
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (session.expiresAt > 0 && nowSec < session.expiresAt - 300) {
      return (session.accessToken, session);
    }
    if (session.refreshToken.isEmpty) {
      return (session.accessToken, session);
    }

    final cid = settings.effectiveTraktClientId;
    try {
      final resp = await _request(
        '/oauth/token',
        payload: {
          'refresh_token': session.refreshToken,
          'client_id': cid,
          'redirect_uri': 'urn:ietf:wg:oauth:2.0:oob',
          'grant_type': 'refresh_token',
        },
        clientId: cid,
      );
      if (resp is Map && (resp['access_token'] ?? '').toString().isNotEmpty) {
        final updated = TraktSession(
          accessToken: resp['access_token'].toString(),
          refreshToken:
              (resp['refresh_token'] ?? session.refreshToken).toString(),
          expiresAt:
              nowSec + (int.tryParse(resp['expires_in'].toString()) ?? 7776000),
          username: session.username,
        );
        return (updated.accessToken, updated);
      }
    } catch (_) {}
    return (session.accessToken, session);
  }

  Future<Map<String, dynamic>> requestDeviceCode(AppSettings settings) async {
    final cid = settings.effectiveTraktClientId;
    final resp = await _request(
      '/oauth/device/code',
      payload: {'client_id': cid},
      clientId: cid,
    );
    return Map<String, dynamic>.from(resp as Map);
  }

  Future<TraktSession?> pollDeviceToken(
    AppSettings settings,
    String deviceCode,
  ) async {
    final cid = settings.effectiveTraktClientId;
    try {
      final resp = await _request(
        '/oauth/device/token',
        payload: {
          'code': deviceCode,
          'client_id': cid,
          'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
        },
        clientId: cid,
      );
      if (resp is! Map || (resp['access_token'] ?? '').toString().isEmpty) {
        return null;
      }
      final accessToken = resp['access_token'].toString();
      final refreshToken = (resp['refresh_token'] ?? '').toString();
      final expiresIn = int.tryParse(resp['expires_in'].toString()) ?? 7776000;
      var username = 'Přihlášeno';
      try {
        final me = await _request(
          '/users/settings',
          accessToken: accessToken,
          clientId: cid,
        );
        if (me is Map && me['user'] is Map) {
          username = ((me['user'] as Map)['username'] ?? 'Přihlášeno').toString();
        }
      } catch (_) {}

      return TraktSession(
        accessToken: accessToken,
        refreshToken: refreshToken,
        expiresAt: (DateTime.now().millisecondsSinceEpoch ~/ 1000) + expiresIn,
        username: username,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 400 || e.response?.statusCode == 409) {
        return null;
      }
      rethrow;
    }
  }

  Future<TraktSession?> scrobble(
    AppSettings settings,
    TraktSession? session, {
    required String action,
    required PlayContext ctx,
    required double progressPct,
  }) async {
    if (!settings.traktScrobble || ctx.tmdbId <= 0) return session;
    if (!const {'start', 'pause', 'stop'}.contains(action)) return session;

    final (token, updated) = await ensureAccessToken(settings, session);
    if (token == null || token.isEmpty) return updated;

    final progress =
        double.parse(progressPct.clamp(0.0, 100.0).toStringAsFixed(2));
    late Map<String, dynamic> body;
    if (ctx.mediaType == 'tv' && ctx.season != null && ctx.episode != null) {
      final showIds = <String, dynamic>{'tmdb': ctx.tmdbId};
      if (ctx.imdbId.isNotEmpty) showIds['imdb'] = ctx.imdbId;
      body = {
        'show': {'ids': showIds},
        'episode': {'season': ctx.season, 'number': ctx.episode},
        'progress': progress,
      };
    } else {
      final movieIds = <String, dynamic>{'tmdb': ctx.tmdbId};
      if (ctx.imdbId.isNotEmpty) movieIds['imdb'] = ctx.imdbId;
      body = {
        'movie': {'ids': movieIds},
        'progress': progress,
      };
    }

    try {
      await _request(
        '/scrobble/$action',
        payload: body,
        accessToken: token,
        clientId: settings.effectiveTraktClientId,
      );
    } catch (_) {}
    return updated;
  }

  Future<(double?, TraktSession?)> getPlaybackProgress(
    AppSettings settings,
    TraktSession? session,
    PlayContext ctx,
  ) async {
    if (!settings.traktScrobble) return (null, session);
    final (token, updated) = await ensureAccessToken(settings, session);
    if (token == null || token.isEmpty) return (null, updated);

    final tmdbStr = ctx.tmdbId > 0 ? ctx.tmdbId.toString() : '';
    final imdbStr = ctx.imdbId.trim();
    if (tmdbStr.isEmpty && imdbStr.isEmpty) return (null, updated);

    try {
      if (ctx.mediaType == 'tv' && ctx.season != null && ctx.episode != null) {
        final entries = await _request(
          '/sync/playback/episodes',
          accessToken: token,
          clientId: settings.effectiveTraktClientId,
        );
        if (entries is List) {
          for (final entry in entries.whereType<Map>()) {
            final showIds =
                ((entry['show'] as Map?)?['ids'] as Map?) ?? const {};
            final epObj = (entry['episode'] as Map?) ?? const {};
            final sameTmdb = tmdbStr.isNotEmpty &&
                (showIds['tmdb'] ?? '').toString() == tmdbStr;
            final sameImdb = imdbStr.isNotEmpty &&
                (showIds['imdb'] ?? '').toString() == imdbStr;
            final s = int.tryParse((epObj['season'] ?? '-1').toString()) ?? -1;
            final e = int.tryParse((epObj['number'] ?? '-1').toString()) ?? -1;
            if ((sameTmdb || sameImdb) && s == ctx.season && e == ctx.episode) {
              final pct =
                  double.tryParse((entry['progress'] ?? '0').toString()) ?? 0.0;
              if (pct >= 3.0 && pct <= 85.0) return (pct, updated);
            }
          }
        }
      } else {
        final entries = await _request(
          '/sync/playback/movies',
          accessToken: token,
          clientId: settings.effectiveTraktClientId,
        );
        if (entries is List) {
          for (final entry in entries.whereType<Map>()) {
            final movIds =
                ((entry['movie'] as Map?)?['ids'] as Map?) ?? const {};
            final sameTmdb = tmdbStr.isNotEmpty &&
                (movIds['tmdb'] ?? '').toString() == tmdbStr;
            final sameImdb = imdbStr.isNotEmpty &&
                (movIds['imdb'] ?? '').toString() == imdbStr;
            if (sameTmdb || sameImdb) {
              final pct =
                  double.tryParse((entry['progress'] ?? '0').toString()) ?? 0.0;
              if (pct >= 3.0 && pct <= 85.0) return (pct, updated);
            }
          }
        }
      }
    } catch (_) {}
    return (null, updated);
  }

  Map<String, dynamic> _watchlistPayload(List<MediaItem> entries) {
    final movies = <Map<String, dynamic>>[];
    final shows = <Map<String, dynamic>>[];
    for (final e in entries) {
      if (e.id <= 0) continue;
      final ids = <String, dynamic>{'tmdb': e.id};
      if (e.imdbId.isNotEmpty) ids['imdb'] = e.imdbId;
      if (e.mediaType == 'tv') {
        shows.add({'ids': ids});
      } else {
        movies.add({'ids': ids});
      }
    }
    return {
      if (movies.isNotEmpty) 'movies': movies,
      if (shows.isNotEmpty) 'shows': shows,
    };
  }

  Future<TraktSession?> toggleWatchlist(
    AppSettings settings,
    TraktSession? session,
    MediaItem entry, {
    required bool add,
  }) async {
    final (token, updated) = await ensureAccessToken(settings, session);
    if (token == null || entry.id <= 0) return updated;
    final payload = _watchlistPayload([entry]);
    if (payload.isEmpty) return updated;
    try {
      await _request(
        add ? '/sync/watchlist' : '/sync/watchlist/remove',
        payload: payload,
        accessToken: token,
        clientId: settings.effectiveTraktClientId,
      );
    } catch (_) {}
    return updated;
  }

  Future<MediaItem> _hydrateItemFromTmdb(
    AppSettings settings,
    TmdbService tmdb, {
    required String mediaType,
    required int tmdbId,
    required String imdbId,
    required String fallbackTitle,
    required String fallbackYear,
    int? season,
    int? episode,
    String episodeTitle = '',
    String historyKey = '',
    int playedAt = 0,
    double? progressPct,
  }) async {
    var item = MediaItem(
      id: tmdbId,
      mediaType: mediaType,
      imdbId: imdbId,
      title: fallbackTitle,
      originalTitle: fallbackTitle,
      year: fallbackYear,
      season: season,
      episode: episode,
      episodeTitle: episodeTitle,
      historyKey: historyKey,
      playedAt: playedAt,
    );

    if (settings.hasTmdbKey && tmdbId > 0) {
      try {
        final data = await tmdb.fetchTmdb(
          settings,
          '/$mediaType/$tmdbId',
          queryParams: const {'language': 'cs-CZ'},
        );
        final norm = TmdbService.normalizeItem(data, forcedType: mediaType);
        final det = await tmdb.getDetailCached(settings, mediaType, tmdbId);
        final durSec = (det['duration'] as int?) ?? 0;
        var stillUrl = '';
        var resolvedEpTitle = episodeTitle;

        if (mediaType == 'tv' && season != null && episode != null) {
          try {
            final eps = await tmdb.getTvSeasonEpisodes(settings, tmdbId, season);
            for (final ep in eps) {
              if (ep.episode == episode) {
                if (ep.still.isNotEmpty) stillUrl = ep.still;
                if (ep.name.isNotEmpty) resolvedEpTitle = ep.name;
                break;
              }
            }
          } catch (_) {}
        }

        final effLandscape = stillUrl.isNotEmpty
            ? stillUrl
            : (((det['landscape'] ?? '').toString().isNotEmpty)
                ? det['landscape'].toString()
                : norm.landscape);
        final effDur = durSec > 0 ? durSec : (mediaType == 'tv' ? 2700 : 6600);
        final resumePos = (progressPct != null && progressPct > 0)
            ? ((progressPct / 100.0) * effDur).round()
            : 0;

        item = norm.copyWith(
          imdbId: imdbId.isNotEmpty ? imdbId : (det['imdb_id'] ?? '').toString(),
          poster: norm.poster.isNotEmpty
              ? norm.poster
              : (det['poster'] ?? '').toString(),
          fanart: norm.fanart.isNotEmpty
              ? norm.fanart
              : (det['fanart'] ?? '').toString(),
          landscape: effLandscape,
          clearlogo: (det['clearlogo'] ?? '').toString(),
          duration: effDur,
          genres: List<String>.from((det['genres'] ?? const []) as List),
          overview: norm.overview.isNotEmpty
              ? norm.overview
              : (det['overview'] ?? '').toString(),
          rating: norm.rating > 0
              ? norm.rating
              : ((det['rating'] as num?)?.toDouble() ?? 0.0),
          altTitles:
              List<String>.from((det['alt_titles'] ?? const []) as List),
          vodInfo: VodInfo.tryParse(det['vod_info']),
          season: season,
          episode: episode,
          episodeTitle: resolvedEpTitle,
          historyKey: historyKey,
          playedAt: playedAt,
          resumePositionSec: resumePos,
          resumeDurationSec: progressPct != null ? effDur : 0,
        );
      } catch (_) {}
    }
    return item;
  }

  Future<({
    TraktSession? session,
    Set<String> watchedKeys,
    Set<String> watchedEpisodes,
    List<MediaItem> pulledWatchlist,
    List<MediaItem> pulledHistory,
  })> syncAll(
    AppSettings settings,
    TraktSession? session,
    List<MediaItem> localWatchlist,
    TmdbService tmdb,
  ) async {
    final (token, updated) = await ensureAccessToken(settings, session);
    if (token == null || token.isEmpty) {
      throw Exception('Účet Trakt.tv není připojen.');
    }
    final cid = settings.effectiveTraktClientId;

    final results = await Future.wait([
      _request('/sync/watched/movies', accessToken: token, clientId: cid),
      _request('/sync/watched/shows?extended=full',
          accessToken: token, clientId: cid),
      _request('/users/me/watchlist', accessToken: token, clientId: cid),
      _request('/sync/playback/movies', accessToken: token, clientId: cid)
          .catchError((_) => const []),
      _request('/sync/playback/episodes', accessToken: token, clientId: cid)
          .catchError((_) => const []),
    ]);

    final watchedKeys = <String>{};
    final rawMovies = results[0];
    if (rawMovies is List) {
      for (final entry in rawMovies.whereType<Map>()) {
        final tmdbId = ((entry['movie'] as Map?)?['ids'] as Map?)?['tmdb'];
        if (tmdbId != null) watchedKeys.add('movie:$tmdbId');
      }
    }

    final watchedEpisodes = <String>{};
    final rawShows = results[1];
    if (rawShows is List) {
      for (final entry in rawShows.whereType<Map>()) {
        final show = (entry['show'] as Map?) ?? const {};
        final ids = (show['ids'] as Map?) ?? const {};
        final sTmdb = (ids['tmdb'] ?? '').toString();
        final airedEps =
            int.tryParse((show['aired_episodes'] ?? '0').toString()) ?? 0;
        var watchedCount = 0;
        for (final sObj
            in ((entry['seasons'] ?? const []) as List).whereType<Map>()) {
          final sInt = int.tryParse((sObj['number'] ?? '').toString());
          if (sInt == null) continue;
          for (final eObj
              in ((sObj['episodes'] ?? const []) as List).whereType<Map>()) {
            final eInt = int.tryParse((eObj['number'] ?? '').toString());
            if (eInt == null) continue;
            if (sInt > 0) watchedCount++;
            if (sTmdb.isNotEmpty) watchedEpisodes.add('$sTmdb:$sInt:$eInt');
          }
        }
        if (sTmdb.isNotEmpty && airedEps > 0 && watchedCount >= airedEps) {
          watchedKeys.add('tv:$sTmdb');
        }
      }
    }

    final remoteEntries = <Map<String, dynamic>>[];
    final remoteKeys = <String>{};
    final rawWl = results[2];
    if (rawWl is List) {
      for (final entry in rawWl.whereType<Map>()) {
        final etype = entry['type']?.toString();
        final obj = (etype == 'movie' ? entry['movie'] : entry['show']) as Map?;
        if (obj == null) continue;
        final ids = (obj['ids'] as Map?) ?? const {};
        final tmdbId = int.tryParse((ids['tmdb'] ?? '').toString());
        if (tmdbId == null) continue;
        final mtype = etype == 'movie' ? 'movie' : 'tv';
        final key = '$mtype:$tmdbId';
        if (!remoteKeys.add(key)) continue;
        remoteEntries.add({
          'id': tmdbId,
          'media_type': mtype,
          'imdb_id': (ids['imdb'] ?? '').toString(),
          'title': (obj['title'] ?? '').toString(),
          'year': (obj['year'] ?? '').toString(),
        });
      }
    }

    final localKeys = localWatchlist
        .where((it) => it.id > 0)
        .map((it) => it.uniqueKey)
        .toSet();
    final toUpload = localWatchlist
        .where((it) => it.id > 0 && !remoteKeys.contains(it.uniqueKey))
        .toList();
    if (toUpload.isNotEmpty) {
      final upPayload = _watchlistPayload(toUpload);
      if (upPayload.isNotEmpty) {
        await _request(
          '/sync/watchlist',
          payload: upPayload,
          accessToken: token,
          clientId: cid,
        );
      }
    }

    final missingRemote = remoteEntries
        .where((r) => !localKeys.contains('${r['media_type']}:${r['id']}'))
        .toList();
    final pulledItems = <MediaItem>[];
    if (missingRemote.isNotEmpty) {
      final resolved = await Future.wait(missingRemote.map((r) {
        return _hydrateItemFromTmdb(
          settings,
          tmdb,
          mediaType: r['media_type'] as String,
          tmdbId: r['id'] as int,
          imdbId: r['imdb_id'] as String,
          fallbackTitle: r['title'] as String,
          fallbackYear: r['year'] as String,
        );
      }));
      pulledItems.addAll(resolved);
    }

    // Rozkoukané z Trakt.tv (/sync/playback/movies + /sync/playback/episodes)
    final playbackSpecs = <Map<String, dynamic>>[];
    final rawPbMovies = results[3];
    if (rawPbMovies is List) {
      for (final entry in rawPbMovies.whereType<Map>()) {
        final pct =
            double.tryParse((entry['progress'] ?? '0').toString()) ?? 0.0;
        if (pct < 3.0 || pct >= 90.0) continue;
        final mov = (entry['movie'] as Map?) ?? const {};
        final ids = (mov['ids'] as Map?) ?? const {};
        final tmdbId = int.tryParse((ids['tmdb'] ?? '').toString());
        if (tmdbId == null || tmdbId <= 0) continue;
        final pausedAt = DateTime.tryParse(
                (entry['paused_at'] ?? '').toString())
            ?.millisecondsSinceEpoch ??
            0;
        playbackSpecs.add({
          'media_type': 'movie',
          'id': tmdbId,
          'imdb_id': (ids['imdb'] ?? '').toString(),
          'title': (mov['title'] ?? '').toString(),
          'year': (mov['year'] ?? '').toString(),
          'history_key': 'movie:$tmdbId',
          'played_at': pausedAt,
          'progress': pct,
        });
      }
    }

    final rawPbEps = results[4];
    if (rawPbEps is List) {
      for (final entry in rawPbEps.whereType<Map>()) {
        final pct =
            double.tryParse((entry['progress'] ?? '0').toString()) ?? 0.0;
        if (pct < 3.0 || pct >= 90.0) continue;
        final show = (entry['show'] as Map?) ?? const {};
        final ep = (entry['episode'] as Map?) ?? const {};
        final ids = (show['ids'] as Map?) ?? const {};
        final tmdbId = int.tryParse((ids['tmdb'] ?? '').toString());
        final sNum = int.tryParse((ep['season'] ?? '').toString());
        final eNum = int.tryParse((ep['number'] ?? '').toString());
        if (tmdbId == null ||
            tmdbId <= 0 ||
            sNum == null ||
            eNum == null) {
          continue;
        }
        final pausedAt = DateTime.tryParse(
                (entry['paused_at'] ?? '').toString())
            ?.millisecondsSinceEpoch ??
            0;
        playbackSpecs.add({
          'media_type': 'tv',
          'id': tmdbId,
          'imdb_id': (ids['imdb'] ?? '').toString(),
          'title': (show['title'] ?? '').toString(),
          'year': (show['year'] ?? '').toString(),
          'season': sNum,
          'episode': eNum,
          'episode_title': (ep['title'] ?? '').toString(),
          'history_key':
              'tv:$tmdbId:S${sNum.toString().padLeft(2, '0')}E${eNum.toString().padLeft(2, '0')}',
          'played_at': pausedAt,
          'progress': pct,
        });
      }
    }

    playbackSpecs.sort(
      (a, b) => (b['played_at'] as int).compareTo(a['played_at'] as int),
    );
    final pulledHistory = <MediaItem>[];
    if (playbackSpecs.isNotEmpty) {
      final resolvedPb =
          await Future.wait(playbackSpecs.take(16).map((p) => _hydrateItemFromTmdb(
                settings,
                tmdb,
                mediaType: p['media_type'] as String,
                tmdbId: p['id'] as int,
                imdbId: p['imdb_id'] as String,
                fallbackTitle: p['title'] as String,
                fallbackYear: p['year'] as String,
                season: p['season'] as int?,
                episode: p['episode'] as int?,
                episodeTitle: (p['episode_title'] ?? '').toString(),
                historyKey: p['history_key'] as String,
                playedAt: p['played_at'] as int,
                progressPct: p['progress'] as double,
              )));
      pulledHistory.addAll(resolvedPb);
    }

    return (
      session: updated,
      watchedKeys: watchedKeys,
      watchedEpisodes: watchedEpisodes,
      pulledWatchlist: pulledItems,
      pulledHistory: pulledHistory,
    );
  }
}