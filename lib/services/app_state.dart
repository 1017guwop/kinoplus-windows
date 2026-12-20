import 'dart:async';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import '../models/models.dart';
import 'csfd_tv_service.dart';
import 'prehrajto_service.dart';
import 'storage_service.dart';
import 'stream_parser.dart';
import 'subtitle_service.dart';
import 'titulky_service.dart';
import 'tmdb_service.dart';
import 'trakt_service.dart';
import 'webshare_service.dart';

class AppState extends ChangeNotifier {
  late final StorageService storage;
  late final WebshareService webshare;
  late final PrehrajtoService prehrajto;
  late final CsfdTvService csfdTv;
  late final TmdbService tmdb;
  late final TraktService trakt;
  late final SubtitleService subtitles;
  late final TitulkyService titulky;

  AppSettings settings = const AppSettings();
  List<UserProfile> profiles = [
    const UserProfile(id: 'default', name: 'Hlavní profil'),
  ];
  String activeProfileId = 'default';

  List<Map<String, String>> searchHistory = [];

  bool loadingHome = false;
  String? homeError;
  MediaItem? heroItem;
  List<MediaItem> trending = [];
  List<MediaItem> newReleases = [];
  List<MediaItem> popularMovies = [];
  List<MediaItem> popularTv = [];
  List<MediaItem> dubbedReleases = [];
  List<MediaItem> csfdTips = [];

  List<GenreOption> movieGenres = [];
  List<GenreOption> tvGenres = [];

  UserProfile get activeProfile {
    for (final p in profiles) {
      if (p.id == activeProfileId) return p;
    }
    return profiles.first;
  }

  List<MediaItem> get watchlist => activeProfile.watchlist;
  List<MediaItem> get favorites => activeProfile.favorites;
  List<MediaItem> get history => activeProfile.history;
  TraktSession? get traktSession => activeProfile.traktSession;
  Set<String> get watchedKeys => activeProfile.watchedKeys;
  Set<String> get watchedEpisodes => activeProfile.watchedEpisodes;

  Future<void> init() async {
    storage = StorageService();
    await storage.init();
    webshare = WebshareService(storage);
    prehrajto = PrehrajtoService(storage);
    csfdTv = CsfdTvService(storage);
    tmdb = TmdbService(storage, webshare);
    trakt = TraktService();
    subtitles = SubtitleService(webshare, prehrajto);
    titulky = TitulkyService();

    settings = storage.loadSettings();
    AppHaptics.enabled = settings.hapticsEnabled;

    profiles = storage.loadProfiles();
    activeProfileId = storage.loadActiveProfileId();
    if (!profiles.any((p) => p.id == activeProfileId)) {
      activeProfileId = profiles.first.id;
    }
    searchHistory = storage.loadSearchHistory();

    if (traktSession != null) {
      unawaited(syncTrakt(silent: true));
    }
  }

  Future<void> _updateProfileById(
    String profileId,
    UserProfile Function(UserProfile current) transform,
  ) async {
    profiles = [
      for (final p in profiles)
        if (p.id == profileId) transform(p) else p,
    ];
    await storage.saveProfiles(profiles);
    notifyListeners();
  }

  Future<void> _updateActiveProfile(
    UserProfile Function(UserProfile current) transform,
  ) =>
      _updateProfileById(activeProfile.id, transform);

  Future<void> switchProfile(String profileId) async {
    if (profileId == activeProfileId ||
        !profiles.any((p) => p.id == profileId)) {
      return;
    }
    activeProfileId = profileId;
    await storage.saveActiveProfileId(profileId);
    notifyListeners();
    if (traktSession != null) {
      unawaited(syncTrakt(silent: true));
    }
    unawaited(_hydrateMissingUserImages());
  }

  Future<UserProfile> addProfile(
    String name, {
    int? colorIndex,
    String pin = '',
    bool switchTo = true,
  }) async {
    final clean = name.trim();
    final id = 'prof_${DateTime.now().millisecondsSinceEpoch}';
    final nextColor = colorIndex ?? (profiles.length % 6);
    final newProfile = UserProfile(
      id: id,
      name: clean.isNotEmpty ? clean : 'Profil ${profiles.length + 1}',
      colorIndex: nextColor,
      pin: pin.trim(),
    );
    profiles = [...profiles, newProfile];
    if (switchTo) {
      activeProfileId = id;
      await storage.saveActiveProfileId(id);
    }
    await storage.saveProfiles(profiles);
    notifyListeners();
    return newProfile;
  }

  Future<void> renameProfile(String profileId, String newName) async {
    final clean = newName.trim();
    if (clean.isEmpty) return;
    await _updateProfileById(profileId, (p) => p.copyWith(name: clean));
  }

  Future<void> setProfilePin(String profileId, String pin) async {
    await _updateProfileById(profileId, (p) => p.copyWith(pin: pin.trim()));
  }

  Future<void> deleteProfile(String profileId) async {
    if (profiles.length <= 1) return;
    final target = profiles.firstWhere((p) => p.id == profileId);
    if (target.avatarPath != null && target.avatarPath!.isNotEmpty) {
      try {
        final f = File(target.avatarPath!);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
    profiles = profiles.where((p) => p.id != profileId).toList();
    if (!profiles.any((p) => p.id == activeProfileId)) {
      activeProfileId = profiles.first.id;
      await storage.saveActiveProfileId(activeProfileId);
    }
    await storage.saveProfiles(profiles);
    notifyListeners();
  }

  Future<void> setProfileAvatar(String profileId, String sourceFilePath) async {
    try {
      final docDir = await getApplicationDocumentsDirectory();
      final ext = sourceFilePath.split('.').last;
      final targetPath =
          '${docDir.path}/avatar_${profileId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final sourceFile = File(sourceFilePath);
      if (await sourceFile.exists()) {
        await sourceFile.copy(targetPath);
        final current = profiles.firstWhere((p) => p.id == profileId);
        if (current.avatarPath != null && current.avatarPath!.isNotEmpty) {
          try {
            final oldF = File(current.avatarPath!);
            if (await oldF.exists()) await oldF.delete();
          } catch (_) {}
        }
        await _updateProfileById(
          profileId,
          (p) => p.copyWith(avatarPath: targetPath),
        );
      }
    } catch (_) {}
  }

  Future<void> removeProfileAvatar(String profileId) async {
    try {
      final current = profiles.firstWhere((p) => p.id == profileId);
      if (current.avatarPath != null && current.avatarPath!.isNotEmpty) {
        final oldF = File(current.avatarPath!);
        if (await oldF.exists()) await oldF.delete();
      }
      await _updateProfileById(
        profileId,
        (p) => p.copyWith(clearAvatar: true),
      );
    } catch (_) {}
  }

  Future<void> updateSettings(
    AppSettings next, {
    bool reloadHome = true,
  }) async {
    settings = next;
    AppHaptics.enabled = next.hapticsEnabled;
    await storage.saveSettings(next);
    notifyListeners();
    if (reloadHome) {
      await loadHome(forceRefresh: true);
    }
  }

  Future<void> clearAllCaches() async {
    await storage.clearAllCaches();
    webshare.clearToken(settings);
    await prehrajto.clearSession();
    titulky.clearSession();
    notifyListeners();
  }

  Future<void> loadHome({bool forceRefresh = false}) async {
    loadingHome = true;
    homeError = null;
    notifyListeners();

    try {
      final csfdFuture = _loadCsfdMatched(forceRefresh: forceRefresh);

      if (!settings.hasTmdbKey) {
        csfdTips = await csfdFuture;
        heroItem = null;
        trending = [];
        newReleases = [];
        popularMovies = [];
        popularTv = [];
        dubbedReleases = [];
        loadingHome = false;
        notifyListeners();
        return;
      }

      final results = await Future.wait([
        tmdb.fetchFeed(settings, mediaType: 'movie', feed: 'trending'),
        tmdb.fetchFeed(settings, mediaType: 'movie', feed: 'new_releases'),
        tmdb.fetchFeed(settings, mediaType: 'movie', feed: 'popular'),
        tmdb.fetchFeed(settings, mediaType: 'tv', feed: 'popular'),
        csfdFuture,
      ]);

      trending = (results[0] as FeedPageResult).items.take(20).toList();
      newReleases = (results[1] as FeedPageResult).items.take(20).toList();
      popularMovies = (results[2] as FeedPageResult).items.take(20).toList();
      popularTv = (results[3] as FeedPageResult).items.take(20).toList();
      csfdTips = results[4] as List<MediaItem>;

      final heroCount = trending.length.clamp(0, 5);
      if (heroCount > 0) {
        final hydratedHero = await Future.wait(
          trending.take(heroCount).map((cand) async {
            try {
              final det = await tmdb.getDetailCached(
                  settings, cand.mediaType, cand.id);
              return cand.copyWith(
                imdbId: (det['imdb_id'] ?? '').toString(),
                clearlogo: (det['clearlogo'] ?? '').toString(),
                landscape: ((det['landscape'] ?? '').toString().isNotEmpty)
                    ? det['landscape'].toString()
                    : cand.landscape,
                poster: ((det['poster'] ?? '').toString().isNotEmpty)
                    ? det['poster'].toString()
                    : cand.poster,
                fanart: ((det['fanart'] ?? '').toString().isNotEmpty)
                    ? det['fanart'].toString()
                    : cand.fanart,
                duration: (det['duration'] as int?) ?? 0,
                genres: List<String>.from((det['genres'] ?? const []) as List),
                overview: ((det['overview'] ?? '').toString().isNotEmpty)
                    ? det['overview'].toString()
                    : cand.overview,
                rating:
                    (det['rating'] as num?)?.toDouble() ?? cand.rating,
                altTitles:
                    List<String>.from((det['alt_titles'] ?? const []) as List),
                vodInfo: VodInfo.tryParse(det['vod_info']),
              );
            } catch (_) {
              return cand;
            }
          }),
        );
        trending = [
          ...hydratedHero,
          ...trending.skip(heroCount),
        ];
      }

      final heroCandidates = trending
          .where((e) => e.fanart.isNotEmpty || e.poster.isNotEmpty)
          .toList();
      heroItem = heroCandidates.isNotEmpty
          ? heroCandidates.first
          : (trending.isNotEmpty
              ? trending.first
              : (popularMovies.isNotEmpty ? popularMovies.first : null));

      if (heroItem != null && settings.hasWebshareCreds) {
        try {
          final enriched =
              await webshare.enrichLanguagesParallel(settings, [heroItem!]);
          if (enriched.isNotEmpty) heroItem = enriched.first;
        } catch (_) {}
      }

      loadingHome = false;
      notifyListeners();

      unawaited(_enrichHomeBadgesAndDubbed());
      unawaited(_hydrateMissingUserImages());
    } catch (e) {
      homeError = e.toString().replaceFirst('Exception: ', '');
      loadingHome = false;
      notifyListeners();
    }
  }

  Future<void> _enrichHomeBadgesAndDubbed() async {
    if (settings.hasWebshareCreds) {
      try {
        trending = await webshare.enrichLanguagesParallel(settings, trending);
        newReleases =
            await webshare.enrichLanguagesParallel(settings, newReleases);
        popularMovies =
            await webshare.enrichLanguagesParallel(settings, popularMovies);
        notifyListeners();
      } catch (_) {}

      if (settings.hasTmdbKey) {
        try {
          final dubRes = await tmdb.collectDubbedReleases(settings, 'movie');
          dubbedReleases = dubRes.items;
          notifyListeners();
        } catch (_) {}
      }
    }

    if (settings.hasTmdbKey) {
      try {
        final enrichedVod = await Future.wait([
          tmdb.enrichCatalogVodInfoParallel(settings, newReleases),
          tmdb.enrichCatalogVodInfoParallel(settings, trending),
          if (dubbedReleases.isNotEmpty)
            tmdb.enrichCatalogVodInfoParallel(settings, dubbedReleases),
        ]);
        newReleases = enrichedVod[0];
        trending = enrichedVod[1];
        if (enrichedVod.length > 2) {
          dubbedReleases = enrichedVod[2];
        }
        notifyListeners();
      } catch (_) {}

      if (movieGenres.isEmpty) {
        try {
          final res = await Future.wait([
            tmdb.getGenres(settings, mediaType: 'movie'),
            tmdb.getGenres(settings, mediaType: 'tv'),
          ]);
          movieGenres = res[0];
          tvGenres = res[1];
          notifyListeners();
        } catch (_) {}
      }
    }
  }

  Future<void> _hydrateMissingUserImages() async {
    if (!settings.hasTmdbKey) return;
    final targetId = activeProfile.id;

    Future<(List<MediaItem>, bool)> hydrateList(List<MediaItem> list) async {
      var changed = false;
      final out = List<MediaItem>.from(list);
      final indices = <int>[];
      for (int i = 0; i < out.length; i++) {
        final it = out[i];
        if (it.id > 0 &&
            (it.poster.isEmpty || it.landscape.isEmpty || it.fanart.isEmpty)) {
          indices.add(i);
        }
      }
      if (indices.isEmpty) return (out, false);

      for (int start = 0; start < indices.length; start += 6) {
        final chunk = indices.skip(start).take(6);
        await Future.wait(chunk.map((idx) async {
          final it = out[idx];
          try {
            final det =
                await tmdb.getDetailCached(settings, it.mediaType, it.id);
            var still = '';
            if (it.mediaType == 'tv' &&
                it.season != null &&
                it.episode != null &&
                it.landscape.isEmpty) {
              try {
                final eps = await tmdb.getTvSeasonEpisodes(
                    settings, it.id, it.season!);
                for (final ep in eps) {
                  if (ep.episode == it.episode && ep.still.isNotEmpty) {
                    still = ep.still;
                    break;
                  }
                }
              } catch (_) {}
            }
            final newPoster = it.poster.isNotEmpty
                ? it.poster
                : (det['poster'] ?? '').toString();
            final newFanart = it.fanart.isNotEmpty
                ? it.fanart
                : (det['fanart'] ?? '').toString();
            final newLandscape = still.isNotEmpty
                ? still
                : (it.landscape.isNotEmpty
                    ? it.landscape
                    : (det['landscape'] ?? '').toString());

            if (newPoster != it.poster ||
                newFanart != it.fanart ||
                newLandscape != it.landscape) {
              changed = true;
              out[idx] = it.copyWith(
                poster: newPoster,
                fanart: newFanart,
                landscape: newLandscape,
                clearlogo: it.clearlogo.isNotEmpty
                    ? it.clearlogo
                    : (det['clearlogo'] ?? '').toString(),
                overview: it.overview.isNotEmpty
                    ? it.overview
                    : (det['overview'] ?? '').toString(),
                rating: it.rating > 0
                    ? it.rating
                    : ((det['rating'] as num?)?.toDouble() ?? 0.0),
                duration: it.duration > 0
                    ? it.duration
                    : ((det['duration'] as int?) ?? 0),
                vodInfo: it.vodInfo ?? VodInfo.tryParse(det['vod_info']),
              );
            }
          } catch (_) {}
        }));
      }
      return (out, changed);
    }

    final prof = profiles.firstWhere(
      (p) => p.id == targetId,
      orElse: () => activeProfile,
    );
    final (newWl, wlChanged) = await hydrateList(prof.watchlist);
    final (newFav, favChanged) = await hydrateList(prof.favorites);
    final (newHist, histChanged) = await hydrateList(prof.history);

    if (wlChanged || favChanged || histChanged) {
      await _updateProfileById(
        targetId,
        (p) => p.copyWith(
          watchlist: wlChanged ? newWl : p.watchlist,
          favorites: favChanged ? newFav : p.favorites,
          history: histChanged ? newHist : p.history,
        ),
      );
    }
  }

  Future<List<MediaItem>> _loadCsfdMatched({bool forceRefresh = false}) async {
    try {
      final tips = await csfdTv.getTvTips(forceRefresh: forceRefresh);
      if (tips.isEmpty) return [];
      final matched = await tmdb.matchCsfdTipsParallel(settings, tips);
      return matched.take(30).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> refreshCsfd() async {
    csfdTips = await _loadCsfdMatched(forceRefresh: true);
    notifyListeners();
  }

  bool isInWatchlist(String mediaType, int id) =>
      watchlist.any((it) => it.id == id && it.mediaType == mediaType);

  bool isInFavorites(String mediaType, int id) =>
      favorites.any((it) => it.id == id && it.mediaType == mediaType);

  bool isWatched(String mediaType, int id) =>
      watchedKeys.contains('$mediaType:$id');

  bool isEpisodeWatched(int tvId, int season, int episode) =>
      watchedEpisodes.contains('$tvId:$season:$episode');

  Future<bool> toggleWatchlist(MediaItem item) async {
    final targetId = activeProfile.id;
    final list = List<MediaItem>.from(watchlist);
    final idx =
        list.indexWhere((it) => it.id == item.id && it.mediaType == item.mediaType);
    bool added = false;
    if (idx >= 0) {
      list.removeAt(idx);
    } else {
      list.insert(0, item);
      added = true;
    }
    await _updateProfileById(targetId, (p) => p.copyWith(watchlist: list));

    final sess = traktSession;
    if (sess != null) {
      unawaited(
          trakt.toggleWatchlist(settings, sess, item, add: added).then((updated) {
        if (updated != null) {
          _updateProfileById(targetId, (p) => p.copyWith(traktSession: updated));
        }
      }));
    }
    return added;
  }

  Future<void> removeWatchlistKeys(Set<String> uniqueKeys) async {
    if (uniqueKeys.isEmpty) return;
    final targetId = activeProfile.id;
    final toRemove = activeProfile.watchlist
        .where((it) => uniqueKeys.contains(it.uniqueKey))
        .toList();
    if (toRemove.isEmpty) return;

    final nextList = activeProfile.watchlist
        .where((it) => !uniqueKeys.contains(it.uniqueKey))
        .toList();
    await _updateProfileById(targetId, (p) => p.copyWith(watchlist: nextList));

    final sess = traktSession;
    if (sess != null) {
      unawaited(() async {
        TraktSession? latest = sess;
        for (final item in toRemove) {
          final updated = await trakt.toggleWatchlist(
            settings,
            latest,
            item,
            add: false,
          );
          if (updated != null) latest = updated;
        }
        if (latest != null && latest != sess) {
          await _updateProfileById(
            targetId,
            (p) => p.copyWith(traktSession: latest),
          );
        }
      }());
    }
  }

  Future<bool> toggleFavorite(MediaItem item) async {
    final list = List<MediaItem>.from(favorites);
    final idx =
        list.indexWhere((it) => it.id == item.id && it.mediaType == item.mediaType);
    bool added = false;
    if (idx >= 0) {
      list.removeAt(idx);
    } else {
      list.insert(0, item);
      added = true;
    }
    await _updateActiveProfile((p) => p.copyWith(favorites: list));
    return added;
  }

  int getSavedPositionSec(PlayContext ctx) {
    final key = ctx.historyKey;
    final match = history.where((h) => h.historyKey == key).toList();
    if (match.isEmpty) return 0;
    final pos = match.first.resumePositionSec;
    final dur = match.first.resumeDurationSec;
    if (pos < 10) return 0;
    if (dur > 0 && (pos / dur) >= 0.90) return 0;
    return pos;
  }

  Future<void> recordWatchProgress(
    PlayContext ctx, {
    int positionSec = 0,
    int durationSec = 0,
  }) async {
    final key = ctx.historyKey;
    final next = history.where((h) => h.historyKey != key).toList();
    next.insert(
      0,
      MediaItem(
        id: ctx.tmdbId,
        mediaType: ctx.mediaType,
        imdbId: ctx.imdbId,
        title: ctx.titleCs,
        originalTitle: ctx.titleOrig,
        year: ctx.year,
        season: ctx.season,
        episode: ctx.episode,
        episodeTitle: ctx.episodeTitle,
        poster: ctx.poster,
        fanart: ctx.fanart,
        landscape: ctx.landscape,
        clearlogo: ctx.clearlogo,
        rating: ctx.rating,
        duration: ctx.duration,
        overview: ctx.overview,
        altTitles: ctx.altTitles,
        vodInfo: ctx.vodInfo,
        historyKey: key,
        playedAt: DateTime.now().millisecondsSinceEpoch,
        resumePositionSec: positionSec,
        resumeDurationSec: durationSec,
      ),
    );

    final nextWatchedKeys = Set<String>.from(watchedKeys);
    final nextWatchedEps = Set<String>.from(watchedEpisodes);
    if (durationSec > 0 && (positionSec / durationSec) >= 0.85) {
      if (ctx.mediaType == 'movie' && ctx.tmdbId > 0) {
        nextWatchedKeys.add('movie:${ctx.tmdbId}');
      } else if (ctx.mediaType == 'tv' &&
          ctx.tmdbId > 0 &&
          ctx.season != null &&
          ctx.episode != null) {
        nextWatchedEps.add('${ctx.tmdbId}:${ctx.season}:${ctx.episode}');
      }
    }

    await _updateActiveProfile(
      (p) => p.copyWith(
        history: next.take(60).toList(),
        watchedKeys: nextWatchedKeys,
        watchedEpisodes: nextWatchedEps,
      ),
    );
  }

  Future<void> removeHistoryKeys(Set<String> historyKeys) async {
    if (historyKeys.isEmpty) return;
    await _updateActiveProfile(
      (p) => p.copyWith(
        history:
            p.history.where((h) => !historyKeys.contains(h.historyKey)).toList(),
      ),
    );
  }

  Future<void> clearHistory() async {
    await _updateActiveProfile((p) => p.copyWith(history: const []));
  }

  Future<void> addSearchHistory(String mode, String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return;
    searchHistory = [
      {'mode': mode, 'query': clean},
      ...searchHistory.where((h) => !(h['mode'] == mode &&
          (h['query'] ?? '').toLowerCase() == clean.toLowerCase())),
    ].take(20).toList();
    await storage.saveSearchHistory(searchHistory);
    notifyListeners();
  }

  Future<void> clearSearchHistory() async {
    searchHistory = [];
    await storage.saveSearchHistory([]);
    notifyListeners();
  }

  Future<void> setTraktSession(TraktSession? session) async {
    await _updateActiveProfile(
      (p) => p.copyWith(
        traktSession: session,
        clearTrakt: session == null,
      ),
    );
  }

  Future<void> syncTrakt({bool silent = false}) async {
    final targetId = activeProfile.id;
    final sess = activeProfile.traktSession;
    if (sess == null) return;
    try {
      final prof = activeProfile;
      final res = await trakt.syncAll(settings, sess, prof.watchlist, tmdb);

      var nextWl = List<MediaItem>.from(prof.watchlist);
      if (res.pulledWatchlist.isNotEmpty) {
        final existing = nextWl.map((e) => e.uniqueKey).toSet();
        nextWl = [
          ...res.pulledWatchlist.where((e) => !existing.contains(e.uniqueKey)),
          ...nextWl,
        ];
      }

      var nextHist = List<MediaItem>.from(prof.history);
      if (res.pulledHistory.isNotEmpty) {
        final byKey = <String, MediaItem>{
          for (final h in nextHist) h.historyKey: h,
        };
        for (final remote in res.pulledHistory) {
          final existing = byKey[remote.historyKey];
          if (existing == null || remote.playedAt > existing.playedAt) {
            byKey[remote.historyKey] = remote;
          }
        }
        nextHist = byKey.values.toList()
          ..sort((a, b) => b.playedAt.compareTo(a.playedAt));
        nextHist = nextHist.take(60).toList();
      }

      await _updateProfileById(
        targetId,
        (p) => p.copyWith(
          traktSession: res.session ?? p.traktSession,
          watchedKeys: res.watchedKeys,
          watchedEpisodes: res.watchedEpisodes,
          watchlist: nextWl,
          history: nextHist,
        ),
      );

      unawaited(_hydrateMissingUserImages());
    } catch (_) {
      if (!silent) rethrow;
    }
  }

  Future<(List<StreamItem>, PlayContext)> searchAllStreams(
    PlayContext ctx,
  ) async {
    final wsOk = settings.hasWebshareCreds;
    final ptOk = settings.hasPrehrajtoCreds;
    if (!wsOk && !ptOk) {
      throw Exception(
          'Zadejte nebo povolte přihlašovací údaje Webshare.cz nebo Přehraj.to v Nastavení účtu.');
    }

    var enrichedCtx = ctx;
    if (ctx.tmdbId > 0 && settings.hasTmdbKey) {
      try {
        final det =
            await tmdb.getDetailCached(settings, ctx.mediaType, ctx.tmdbId);
        final vod = ctx.vodInfo ?? VodInfo.tryParse(det['vod_info']);
        enrichedCtx = PlayContext(
          mediaType: ctx.mediaType,
          tmdbId: ctx.tmdbId,
          imdbId: ctx.imdbId.isNotEmpty
              ? ctx.imdbId
              : (det['imdb_id'] ?? '').toString(),
          titleCs: ctx.titleCs,
          titleOrig: ctx.titleOrig,
          year: ctx.year,
          season: ctx.season,
          episode: ctx.episode,
          episodeTitle: ctx.episodeTitle,
          poster: ctx.poster,
          fanart: ctx.fanart,
          landscape: ctx.landscape,
          clearlogo: ctx.clearlogo,
          duration: ctx.duration > 0
              ? ctx.duration
              : ((det['duration'] as int?) ?? 0),
          rating: ctx.rating,
          overview: ctx.overview,
          altTitles: ctx.altTitles.isNotEmpty
              ? ctx.altTitles
              : List<String>.from((det['alt_titles'] ?? const []) as List),
          seasonEpisodes: ctx.seasonEpisodes,
          vodInfo: vod,
        );
      } catch (_) {}
    }

    final vodDate = enrichedCtx.vodInfo?.vodDate ?? '';
    final futures = <Future<List<StreamItem>>>[];
    if (wsOk) {
      futures.add(webshare.searchStreams(
        settings,
        titleCs: enrichedCtx.titleCs,
        titleOriginal: enrichedCtx.titleOrig,
        year: enrichedCtx.year,
        mediaType: enrichedCtx.mediaType,
        season: enrichedCtx.season,
        episode: enrichedCtx.episode,
        altTitles: enrichedCtx.altTitles,
        durationSec: enrichedCtx.duration,
        vodDate: vodDate,
      ));
    }
    if (ptOk) {
      futures.add(prehrajto
          .searchStreams(
            settings,
            titleCs: enrichedCtx.titleCs,
            titleOriginal: enrichedCtx.titleOrig,
            year: enrichedCtx.year,
            mediaType: enrichedCtx.mediaType,
            season: enrichedCtx.season,
            episode: enrichedCtx.episode,
            altTitles: enrichedCtx.altTitles,
            durationSec: enrichedCtx.duration,
            vodDate: vodDate,
          )
          .catchError((_) => <StreamItem>[]));
    }

    final lists = await Future.wait(futures);
    var combined = <StreamItem>[];
    for (final l in lists) {
      combined.addAll(l);
    }

    if (combined.any((s) => !s.isSampleFallback)) {
      combined = combined.where((s) => !s.isSampleFallback).toList();
    }
    StreamParser.sortStreams(
      combined,
      prioritizePostVod: settings.prioritizePostVod,
    );
    return (combined, enrichedCtx);
  }

  Future<ResolvedStream> resolveAndVerifyStream(StreamItem stream) async {
    if (stream.source == 'prehrajto') {
      final ptTarget =
          stream.ptPath.isNotEmpty ? stream.ptPath : stream.ident;
      final (videoUrl, ptSubUrl, ptCookies) =
          await prehrajto.getStreamInfo(settings, ptTarget);
      final headers = <String, String>{'Referer': 'https://prehraj.to/'};
      if (ptCookies.isNotEmpty) {
        headers['Cookie'] =
            ptCookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
      }
      final (ok, _, reason, _) = await webshare.verifyPlayableStreamUrl(
        videoUrl,
        extraHeaders: headers,
        source: 'prehrajto',
      );
      if (!ok) {
        throw Exception(
            reason.isNotEmpty ? reason : 'Stream z Přehraj.to není dostupný.');
      }
      return ResolvedStream(
        url: videoUrl,
        prehrajtoSubUrl: ptSubUrl,
        headers: headers,
        source: 'prehrajto',
        name: stream.name,
      );
    }

    var wsUrl = await webshare.getFileLink(settings, stream.ident);
    var (ok, _, reason, is300k) = await webshare.verifyPlayableStreamUrl(
      wsUrl,
      extraHeaders: const {'Referer': 'https://webshare.cz/'},
      source: 'webshare',
    );
    if (!ok && is300k) {
      webshare.clearToken(settings);
      await webshare.ensureToken(settings, forceRefresh: true);
      wsUrl = await webshare.getFileLink(settings, stream.ident);
      (ok, _, reason, is300k) = await webshare.verifyPlayableStreamUrl(
        wsUrl,
        extraHeaders: const {'Referer': 'https://webshare.cz/'},
        source: 'webshare',
      );
      if (!ok && is300k) {
        final (isVip, _) = await webshare.checkVipActive(settings);
        if (!isVip) {
          throw Exception(
              'Váš Webshare.cz VIP účet vypršel nebo není aktivní. Obnovte prosím VIP předplatné.');
        }
        throw Exception(
            'Webshare.cz vrátil omezený free odkaz (/300000/) – zkontrolujte prosím aktivní VIP předplatné.');
      }
    }
    if (!ok) {
      throw Exception(
          reason.isNotEmpty ? reason : 'Vybraný stream není dostupný.');
    }
    return ResolvedStream(
      url: wsUrl,
      headers: const {'Referer': 'https://webshare.cz/'},
      source: 'webshare',
      name: stream.name,
    );
  }
}

class AppStateScope extends InheritedNotifier<AppState> {
  const AppStateScope({
    super.key,
    required AppState notifier,
    required super.child,
  }) : super(notifier: notifier);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppStateScope>();
    assert(scope != null, 'AppStateScope not found in context');
    return scope!.notifier!;
  }
}