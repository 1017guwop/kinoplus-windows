import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

class _MemCacheEntry {
  final Map<String, dynamic> data;
  final int expiresAtMs;
  const _MemCacheEntry(this.data, this.expiresAtMs);
}

class StorageService {
  static const _kSettings = 'kinoplus_settings_v1';
  static const _kProfiles = 'kinoplus_profiles_v1';
  static const _kActiveProfileId = 'kinoplus_active_profile_id_v1';
  static const _kWatchlist = 'kinoplus_watchlist_v1';
  static const _kFavorites = 'kinoplus_favorites_v1';
  static const _kHistory = 'kinoplus_history_v1';
  static const _kSearchHistory = 'kinoplus_search_history_v1';
  static const _kTraktSession = 'kinoplus_trakt_session_v1';
  static const _kWatchedKeys = 'kinoplus_watched_keys_v1';
  static const _kWatchedEpisodes = 'kinoplus_watched_episodes_v1';
  static const _kAllowLandscape = 'kinoplus_allow_landscape_v1';

  static const _kTmdbCache = 'kinoplus_tmdb_cache_v2';
  static const _kTmdbListCache = 'kinoplus_tmdb_list_cache_v1';
  static const _kTmdbPersonCache = 'kinoplus_tmdb_person_cache_v1';
  static const _kWsBadgeCache = 'kinoplus_ws_badge_cache_v1';
  static const _kCsfdCache = 'kinoplus_csfd_tv_cache_v2';
  static const _kCsfdCookies = 'kinoplus_csfd_cookies_v1';
  static const _kPtSession = 'kinoplus_prehrajto_session_v1';

  static final ValueNotifier<bool> allowLandscapeNotifier =
      ValueNotifier<bool>(false);

  late final SharedPreferences _prefs;

  final Map<String, Map<String, dynamic>> _memCaches = {};
  final Map<String, _MemCacheEntry> _apiShortTtlCache = {};

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    allowLandscapeNotifier.value = _prefs.getBool(_kAllowLandscape) ?? false;
  }

  Map<String, dynamic>? getApiMemCache(String key) {
    final entry = _apiShortTtlCache[key];
    if (entry == null) return null;
    if (DateTime.now().millisecondsSinceEpoch > entry.expiresAtMs) {
      _apiShortTtlCache.remove(key);
      return null;
    }
    return entry.data;
  }

  void setApiMemCache(
    String key,
    Map<String, dynamic> data, {
    Duration ttl = const Duration(minutes: 5),
  }) {
    if (_apiShortTtlCache.length > 250) {
      final now = DateTime.now().millisecondsSinceEpoch;
      _apiShortTtlCache.removeWhere((_, v) => now > v.expiresAtMs);
      if (_apiShortTtlCache.length > 250) {
        _apiShortTtlCache.remove(_apiShortTtlCache.keys.first);
      }
    }
    _apiShortTtlCache[key] = _MemCacheEntry(
      data,
      DateTime.now().millisecondsSinceEpoch + ttl.inMilliseconds,
    );
  }

  bool loadAllowLandscape() {
    final val = _prefs.getBool(_kAllowLandscape) ?? false;
    allowLandscapeNotifier.value = val;
    return val;
  }

  Future<void> saveAllowLandscape(bool allow) async {
    allowLandscapeNotifier.value = allow;
    await _prefs.setBool(_kAllowLandscape, allow);
    await applyPreferredOrientation();
  }

  static Future<void> applyPreferredOrientation(
      {bool forceLandscape = false}) {
    if (forceLandscape) {
      return SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
    if (allowLandscapeNotifier.value) {
      return SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
    return SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
    ]);
  }

  AppSettings loadSettings() {
    final raw = _prefs.getString(_kSettings);
    if (raw == null || raw.isEmpty) return const AppSettings();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AppSettings.fromJson(decoded);
      }
    } catch (_) {}
    return const AppSettings();
  }

  Future<void> saveSettings(AppSettings settings) async {
    await _prefs.setString(_kSettings, jsonEncode(settings.toJson()));
  }

  List<UserProfile> loadProfiles() {
    final raw = _prefs.getString(_kProfiles);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final list = decoded
              .whereType<Map<String, dynamic>>()
              .map(UserProfile.fromJson)
              .toList();
          if (list.isNotEmpty) return list;
        }
      } catch (_) {}
    }

    // Automatická migrace původního jediného profilu při prvním spuštění
    return [
      UserProfile(
        id: 'default',
        name: 'Hlavní profil',
        colorIndex: 0,
        traktSession: loadTraktSession(),
        watchlist: loadWatchlist(),
        favorites: loadFavorites(),
        history: loadHistory(),
        watchedKeys: loadWatchedKeys(),
        watchedEpisodes: loadWatchedEpisodes(),
      ),
    ];
  }

  Future<void> saveProfiles(List<UserProfile> profiles) async {
    await _prefs.setString(
      _kProfiles,
      jsonEncode(profiles.map((e) => e.toJson()).toList()),
    );
  }

  String loadActiveProfileId() =>
      _prefs.getString(_kActiveProfileId) ?? 'default';

  Future<void> saveActiveProfileId(String id) async {
    await _prefs.setString(_kActiveProfileId, id);
  }

  List<MediaItem> loadMediaList(String key) {
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(MediaItem.fromJson)
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<void> saveMediaList(String key, List<MediaItem> items) async {
    await _prefs.setString(
      key,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  List<MediaItem> loadWatchlist() => loadMediaList(_kWatchlist);
  Future<void> saveWatchlist(List<MediaItem> items) =>
      saveMediaList(_kWatchlist, items);

  List<MediaItem> loadFavorites() => loadMediaList(_kFavorites);
  Future<void> saveFavorites(List<MediaItem> items) =>
      saveMediaList(_kFavorites, items);

  List<MediaItem> loadHistory() => loadMediaList(_kHistory);
  Future<void> saveHistory(List<MediaItem> items) =>
      saveMediaList(_kHistory, items);

  List<Map<String, String>> loadSearchHistory() {
    final raw = _prefs.getString(_kSearchHistory);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => {
                  'mode': (e['mode'] ?? 'multi').toString(),
                  'query': (e['query'] ?? '').toString(),
                })
            .where((e) => e['query']!.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<void> saveSearchHistory(List<Map<String, String>> items) async {
    await _prefs.setString(_kSearchHistory, jsonEncode(items));
  }

  TraktSession? loadTraktSession() =>
      TraktSession.tryParse(_prefs.getString(_kTraktSession));

  Future<void> saveTraktSession(TraktSession? session) async {
    if (session == null) {
      await _prefs.remove(_kTraktSession);
    } else {
      await _prefs.setString(_kTraktSession, jsonEncode(session.toJson()));
    }
  }

  Set<String> loadStringSet(String key) =>
      (_prefs.getStringList(key) ?? const []).toSet();

  Future<void> saveStringSet(String key, Set<String> values) async {
    await _prefs.setStringList(key, values.toList());
  }

  Set<String> loadWatchedKeys() => loadStringSet(_kWatchedKeys);
  Future<void> saveWatchedKeys(Set<String> keys) =>
      saveStringSet(_kWatchedKeys, keys);

  Set<String> loadWatchedEpisodes() => loadStringSet(_kWatchedEpisodes);
  Future<void> saveWatchedEpisodes(Set<String> eps) =>
      saveStringSet(_kWatchedEpisodes, eps);

  Map<String, dynamic> loadExpiringCache(String cacheKey) {
    final existing = _memCaches[cacheKey];
    if (existing != null) return Map<String, dynamic>.from(existing);
    final raw = _prefs.getString(cacheKey);
    if (raw == null || raw.isEmpty) {
      _memCaches[cacheKey] = {};
      return {};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _memCaches[cacheKey] = decoded;
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    _memCaches[cacheKey] = {};
    return {};
  }

  Future<void> saveExpiringCache(
    String cacheKey,
    Map<String, dynamic> cache,
    int maxEntries,
  ) async {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final pruned = <String, dynamic>{};
    cache.forEach((k, v) {
      if (v is Map<String, dynamic>) {
        final exp =
            (v['expires_at'] is num) ? (v['expires_at'] as num).toInt() : 0;
        if (exp > nowSec) pruned[k] = v;
      }
    });
    if (pruned.length > maxEntries) {
      final sortedKeys = pruned.keys.toList()
        ..sort((a, b) {
          final ea = ((pruned[a] as Map)['expires_at'] as num?)?.toInt() ?? 0;
          final eb = ((pruned[b] as Map)['expires_at'] as num?)?.toInt() ?? 0;
          return eb.compareTo(ea);
        });
      final trimmed = <String, dynamic>{};
      for (final k in sortedKeys.take(maxEntries)) {
        trimmed[k] = pruned[k];
      }
      _memCaches[cacheKey] = trimmed;
      await _prefs.setString(cacheKey, jsonEncode(trimmed));
      return;
    }
    _memCaches[cacheKey] = pruned;
    await _prefs.setString(cacheKey, jsonEncode(pruned));
  }

  Map<String, dynamic> loadTmdbCache() => loadExpiringCache(_kTmdbCache);
  Future<void> saveTmdbCache(Map<String, dynamic> c) =>
      saveExpiringCache(_kTmdbCache, c, 1800);

  Map<String, dynamic> loadTmdbListCache() => loadExpiringCache(_kTmdbListCache);
  Future<void> saveTmdbListCache(Map<String, dynamic> c) =>
      saveExpiringCache(_kTmdbListCache, c, 400);

  Map<String, dynamic> loadTmdbPersonCache() =>
      loadExpiringCache(_kTmdbPersonCache);
  Future<void> saveTmdbPersonCache(Map<String, dynamic> c) =>
      saveExpiringCache(_kTmdbPersonCache, c, 1000);

  Map<String, dynamic> loadWsBadgeCache() => loadExpiringCache(_kWsBadgeCache);
  Future<void> saveWsBadgeCache(Map<String, dynamic> c) =>
      saveExpiringCache(_kWsBadgeCache, c, 5000);

  Map<String, dynamic>? loadCsfdCache() {
    final raw = _prefs.getString(_kCsfdCache);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }

  Future<void> saveCsfdCache(Map<String, dynamic> data) async {
    await _prefs.setString(_kCsfdCache, jsonEncode(data));
  }

  Map<String, String> loadCsfdCookies() {
    final raw = _prefs.getString(_kCsfdCookies);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
    } catch (_) {}
    return {};
  }

  Future<void> saveCsfdCookies(Map<String, String> cookies) async {
    await _prefs.setString(_kCsfdCookies, jsonEncode(cookies));
  }

  Map<String, dynamic>? loadPrehrajtoSession() {
    final raw = _prefs.getString(_kPtSession);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }

  Future<void> savePrehrajtoSession(Map<String, dynamic>? data) async {
    if (data == null) {
      await _prefs.remove(_kPtSession);
    } else {
      await _prefs.setString(_kPtSession, jsonEncode(data));
    }
  }

  Future<void> clearAllCaches() async {
    _memCaches.clear();
    _apiShortTtlCache.clear();
    await Future.wait([
      _prefs.remove(_kTmdbCache),
      _prefs.remove(_kTmdbListCache),
      _prefs.remove(_kTmdbPersonCache),
      _prefs.remove(_kWsBadgeCache),
      _prefs.remove(_kCsfdCache),
      _prefs.remove(_kCsfdCookies),
      _prefs.remove(_kPtSession),
    ]);
  }
}