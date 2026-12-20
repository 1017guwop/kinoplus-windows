import 'dart:convert';
import 'package:flutter/services.dart';

const String kDefaultDeviceUuid = 'a7b8c9d0-4e5f-4a1b-9c2d-8e7f6a5b4c3d';
const String kDefaultTraktClientId =
    'jDqTydgrO1NtN2py17wi8Ng4kcIEiCEHfwXEP0QBb_Q';
const String kDefaultTmdbApiKey = 'e426c5230d29359f992fd42737103915';

class AppHaptics {
  static bool enabled = true;

  static void light() {
    if (enabled) HapticFeedback.lightImpact();
  }

  static void medium() {
    if (enabled) HapticFeedback.mediumImpact();
  }

  static void selection() {
    if (enabled) HapticFeedback.selectionClick();
  }
}

class VodInfo {
  final bool isOnVod;
  final String vodDate; // YYYY-MM-DD
  final String vodLabel;

  const VodInfo({
    required this.isOnVod,
    this.vodDate = '',
    this.vodLabel = '',
  });

  String get formattedDateFull {
    if (vodDate.isEmpty) return '';
    final parts = vodDate.split('-');
    if (parts.length != 3) return vodDate;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return vodDate;
    return '$d. $m. $y';
  }

  Map<String, dynamic> toJson() => {
        'is_on_vod': isOnVod,
        'vod_date': vodDate,
        'vod_label': vodLabel,
      };

  factory VodInfo.fromJson(Map<String, dynamic> json) => VodInfo(
        isOnVod: json['is_on_vod'] == true,
        vodDate: (json['vod_date'] ?? '').toString(),
        vodLabel: (json['vod_label'] ?? '').toString(),
      );

  static VodInfo? tryParse(dynamic raw) {
    if (raw is Map<String, dynamic>) return VodInfo.fromJson(raw);
    if (raw is Map) {
      return VodInfo.fromJson(
        raw.map((k, v) => MapEntry(k.toString(), v)),
      );
    }
    return null;
  }
}

class UserProfile {
  final String id;
  final String name;
  final int colorIndex;
  final String? avatarPath;
  final String pin;
  final TraktSession? traktSession;
  final List<MediaItem> watchlist;
  final List<MediaItem> favorites;
  final List<MediaItem> history;
  final Set<String> watchedKeys;
  final Set<String> watchedEpisodes;

  const UserProfile({
    required this.id,
    required this.name,
    this.colorIndex = 0,
    this.avatarPath,
    this.pin = '',
    this.traktSession,
    this.watchlist = const [],
    this.favorites = const [],
    this.history = const [],
    this.watchedKeys = const {},
    this.watchedEpisodes = const {},
  });

  bool get hasPin => pin.trim().isNotEmpty;

  UserProfile copyWith({
    String? id,
    String? name,
    int? colorIndex,
    String? avatarPath,
    bool clearAvatar = false,
    String? pin,
    TraktSession? traktSession,
    bool clearTrakt = false,
    List<MediaItem>? watchlist,
    List<MediaItem>? favorites,
    List<MediaItem>? history,
    Set<String>? watchedKeys,
    Set<String>? watchedEpisodes,
  }) {
    return UserProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      colorIndex: colorIndex ?? this.colorIndex,
      avatarPath: clearAvatar ? null : (avatarPath ?? this.avatarPath),
      pin: pin ?? this.pin,
      traktSession: clearTrakt ? null : (traktSession ?? this.traktSession),
      watchlist: watchlist ?? this.watchlist,
      favorites: favorites ?? this.favorites,
      history: history ?? this.history,
      watchedKeys: watchedKeys ?? this.watchedKeys,
      watchedEpisodes: watchedEpisodes ?? this.watchedEpisodes,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'color_index': colorIndex,
        if (avatarPath != null && avatarPath!.isNotEmpty)
          'avatar_path': avatarPath,
        if (pin.isNotEmpty) 'pin': pin,
        if (traktSession != null) 'trakt_session': traktSession!.toJson(),
        'watchlist': watchlist.map((e) => e.toJson()).toList(),
        'favorites': favorites.map((e) => e.toJson()).toList(),
        'history': history.map((e) => e.toJson()).toList(),
        'watched_keys': watchedKeys.toList(),
        'watched_episodes': watchedEpisodes.toList(),
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    List<MediaItem> parseList(dynamic raw) {
      if (raw is List) {
        return raw
            .whereType<Map<String, dynamic>>()
            .map(MediaItem.fromJson)
            .toList();
      }
      return [];
    }

    TraktSession? parseTrakt(dynamic raw) {
      if (raw is Map<String, dynamic> &&
          (raw['access_token'] ?? '').toString().isNotEmpty) {
        return TraktSession.fromJson(raw);
      }
      if (raw is Map && (raw['access_token'] ?? '').toString().isNotEmpty) {
        return TraktSession.fromJson(
          raw.map((k, v) => MapEntry(k.toString(), v)),
        );
      }
      return null;
    }

    return UserProfile(
      id: (json['id'] ?? 'default').toString(),
      name: (json['name'] ?? 'Profil').toString(),
      colorIndex: int.tryParse(json['color_index']?.toString() ?? '0') ?? 0,
      avatarPath: json['avatar_path']?.toString(),
      pin: (json['pin'] ?? '').toString(),
      traktSession: parseTrakt(json['trakt_session']),
      watchlist: parseList(json['watchlist']),
      favorites: parseList(json['favorites']),
      history: parseList(json['history']),
      watchedKeys: List<String>.from((json['watched_keys'] ?? const []) as List)
          .toSet(),
      watchedEpisodes:
          List<String>.from((json['watched_episodes'] ?? const []) as List)
              .toSet(),
    );
  }
}

class TitulkyItem {
  final String id;
  final String title;
  final String releaseName;
  final String downloads;
  final String author;
  final String language;
  final String detailUrl;

  const TitulkyItem({
    required this.id,
    required this.title,
    this.releaseName = '',
    this.downloads = '',
    this.author = '',
    this.language = 'CZ',
    required this.detailUrl,
  });
}

class AppSettings {
  final String tmdbApiKey;
  final bool webshareEnabled;
  final String webshareUsername;
  final String websharePassword;
  final bool prehrajtoEnabled;
  final String prehrajtoEmail;
  final String prehrajtoPassword;
  final String titulkyUsername;
  final String titulkyPassword;
  final int preferredLanguage; // 0 = CZ, 1 = SK, 2 = Orig
  final int dialogueBoost; // 0 = Vypnuto, 1 = 150 %, 2 = 200 %
  final int preferredQuality; // 0 = Auto, 1 = 4K, 2 = 1080p, 3 = 720p
  final bool prioritizePostVod;
  final bool wifiOnlyOrWarnCellular;
  final bool autoPlayBest;
  final bool filterDovi;
  final bool filterHdr;
  final int subtitleMode; // 0 = Auto foreign, 1 = Always, 2 = Off
  final bool autoSubtitlesForeign;
  final int subFontSizePreset; // 0 = Malé, 1 = Střední, 2 = Velké, 3 = Extra
  final int subStylePreset; // 0 = Bílé stín, 1 = Žluté stín, 2 = Bílé černý box
  final int subColorPreset; // 0 = Bílá, 1 = Žlutá (kino), 2 = Světle modrá
  final int subFontPreset; // 0 = Moderní Sans, 1 = Tučné (Bold), 2 = Filmové Serif
  final int subBgPreset; // 0 = Stín bez pozadí, 1 = Poloprůhledný box, 2 = Plný černý box
  final double subBottomOffset; // Výška titulků od spodního okraje (10..140 px)
  final bool preferCzSubs;
  final bool autoBgSubtitles;
  final bool autoPlayNextEpisode;
  final bool autoPipOnBackground;
  final bool enablePinchToZoom;
  final bool hapticsEnabled;
  final String traktClientId;
  final bool traktScrobble;
  final String mdblistApiKey;
  final String mdblistCustomUrl;
  final String deviceUuid;

  const AppSettings({
    this.tmdbApiKey = kDefaultTmdbApiKey,
    this.webshareEnabled = true,
    this.webshareUsername = '',
    this.websharePassword = '',
    this.prehrajtoEnabled = true,
    this.prehrajtoEmail = '',
    this.prehrajtoPassword = '',
    this.titulkyUsername = '',
    this.titulkyPassword = '',
    this.preferredLanguage = 0,
    this.dialogueBoost = 0,
    this.preferredQuality = 0,
    this.prioritizePostVod = true,
    this.wifiOnlyOrWarnCellular = false,
    this.autoPlayBest = false,
    this.filterDovi = true,
    this.filterHdr = false,
    this.subtitleMode = 0,
    this.autoSubtitlesForeign = true,
    this.subFontSizePreset = 1,
    this.subStylePreset = 0,
    this.subColorPreset = 0,
    this.subFontPreset = 0,
    this.subBgPreset = 0,
    this.subBottomOffset = 28.0,
    this.preferCzSubs = true,
    this.autoBgSubtitles = true,
    this.autoPlayNextEpisode = true,
    this.autoPipOnBackground = true,
    this.enablePinchToZoom = true,
    this.hapticsEnabled = true,
    this.traktClientId = '',
    this.traktScrobble = true,
    this.mdblistApiKey = '',
    this.mdblistCustomUrl = '',
    this.deviceUuid = kDefaultDeviceUuid,
  });

  bool get hasWebshareCreds =>
      webshareEnabled &&
      webshareUsername.trim().isNotEmpty &&
      websharePassword.isNotEmpty;

  bool get hasPrehrajtoCreds =>
      prehrajtoEnabled &&
      prehrajtoEmail.trim().isNotEmpty &&
      prehrajtoPassword.isNotEmpty;

  bool get hasTitulkyCreds =>
      titulkyUsername.trim().isNotEmpty && titulkyPassword.isNotEmpty;

  bool get hasTmdbKey => tmdbApiKey.trim().isNotEmpty;

  String get effectiveTraktClientId => traktClientId.trim().isNotEmpty
      ? traktClientId.trim()
      : kDefaultTraktClientId;

  String get effectiveDeviceUuid =>
      deviceUuid.trim().length >= 16 ? deviceUuid.trim() : kDefaultDeviceUuid;

  AppSettings copyWith({
    String? tmdbApiKey,
    bool? webshareEnabled,
    String? webshareUsername,
    String? websharePassword,
    bool? prehrajtoEnabled,
    String? prehrajtoEmail,
    String? prehrajtoPassword,
    String? titulkyUsername,
    String? titulkyPassword,
    int? preferredLanguage,
    int? dialogueBoost,
    int? preferredQuality,
    bool? prioritizePostVod,
    bool? wifiOnlyOrWarnCellular,
    bool? autoPlayBest,
    bool? filterDovi,
    bool? filterHdr,
    int? subtitleMode,
    bool? autoSubtitlesForeign,
    int? subFontSizePreset,
    int? subStylePreset,
    int? subColorPreset,
    int? subFontPreset,
    int? subBgPreset,
    double? subBottomOffset,
    bool? preferCzSubs,
    bool? autoBgSubtitles,
    bool? autoPlayNextEpisode,
    bool? autoPipOnBackground,
    bool? enablePinchToZoom,
    bool? hapticsEnabled,
    String? traktClientId,
    bool? traktScrobble,
    String? mdblistApiKey,
    String? mdblistCustomUrl,
    String? deviceUuid,
  }) {
    return AppSettings(
      tmdbApiKey: tmdbApiKey ?? this.tmdbApiKey,
      webshareEnabled: webshareEnabled ?? this.webshareEnabled,
      webshareUsername: webshareUsername ?? this.webshareUsername,
      websharePassword: websharePassword ?? this.websharePassword,
      prehrajtoEnabled: prehrajtoEnabled ?? this.prehrajtoEnabled,
      prehrajtoEmail: prehrajtoEmail ?? this.prehrajtoEmail,
      prehrajtoPassword: prehrajtoPassword ?? this.prehrajtoPassword,
      titulkyUsername: titulkyUsername ?? this.titulkyUsername,
      titulkyPassword: titulkyPassword ?? this.titulkyPassword,
      preferredLanguage: preferredLanguage ?? this.preferredLanguage,
      dialogueBoost: dialogueBoost ?? this.dialogueBoost,
      preferredQuality: preferredQuality ?? this.preferredQuality,
      prioritizePostVod: prioritizePostVod ?? this.prioritizePostVod,
      wifiOnlyOrWarnCellular:
          wifiOnlyOrWarnCellular ?? this.wifiOnlyOrWarnCellular,
      autoPlayBest: autoPlayBest ?? this.autoPlayBest,
      filterDovi: filterDovi ?? this.filterDovi,
      filterHdr: filterHdr ?? this.filterHdr,
      subtitleMode: subtitleMode ?? this.subtitleMode,
      autoSubtitlesForeign: autoSubtitlesForeign ?? this.autoSubtitlesForeign,
      subFontSizePreset: subFontSizePreset ?? this.subFontSizePreset,
      subStylePreset: subStylePreset ?? this.subStylePreset,
      subColorPreset: subColorPreset ?? this.subColorPreset,
      subFontPreset: subFontPreset ?? this.subFontPreset,
      subBgPreset: subBgPreset ?? this.subBgPreset,
      subBottomOffset: subBottomOffset ?? this.subBottomOffset,
      preferCzSubs: preferCzSubs ?? this.preferCzSubs,
      autoBgSubtitles: autoBgSubtitles ?? this.autoBgSubtitles,
      autoPlayNextEpisode: autoPlayNextEpisode ?? this.autoPlayNextEpisode,
      autoPipOnBackground: autoPipOnBackground ?? this.autoPipOnBackground,
      enablePinchToZoom: enablePinchToZoom ?? this.enablePinchToZoom,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      traktClientId: traktClientId ?? this.traktClientId,
      traktScrobble: traktScrobble ?? this.traktScrobble,
      mdblistApiKey: mdblistApiKey ?? this.mdblistApiKey,
      mdblistCustomUrl: mdblistCustomUrl ?? this.mdblistCustomUrl,
      deviceUuid: deviceUuid ?? this.deviceUuid,
    );
  }

  Map<String, dynamic> toJson() => {
        'tmdb_api_key': tmdbApiKey,
        'webshare_enabled': webshareEnabled,
        'webshare_username': webshareUsername,
        'webshare_password': websharePassword,
        'prehrajto_enabled': prehrajtoEnabled,
        'prehrajto_email': prehrajtoEmail,
        'prehrajto_password': prehrajtoPassword,
        'titulky_username': titulkyUsername,
        'titulky_password': titulkyPassword,
        'preferred_language': preferredLanguage,
        'dialogue_boost': dialogueBoost,
        'preferred_quality': preferredQuality,
        'prioritize_post_vod': prioritizePostVod,
        'wifi_only_warn': wifiOnlyOrWarnCellular,
        'auto_play_best': autoPlayBest,
        'filter_dovi': filterDovi,
        'filter_hdr': filterHdr,
        'subtitle_mode': subtitleMode,
        'auto_subtitles_foreign': autoSubtitlesForeign,
        'sub_font_size_preset': subFontSizePreset,
        'sub_style_preset': subStylePreset,
        'sub_color_preset': subColorPreset,
        'sub_font_preset': subFontPreset,
        'sub_bg_preset': subBgPreset,
        'sub_bottom_offset': subBottomOffset,
        'prefer_cz_subs': preferCzSubs,
        'auto_bg_subtitles': autoBgSubtitles,
        'auto_play_next_episode': autoPlayNextEpisode,
        'auto_pip_background': autoPipOnBackground,
        'enable_pinch_to_zoom': enablePinchToZoom,
        'haptics_enabled': hapticsEnabled,
        'trakt_client_id': traktClientId,
        'trakt_scrobble': traktScrobble,
        'mdblist_api_key': mdblistApiKey,
        'mdblist_custom_url': mdblistCustomUrl,
        'device_uuid': deviceUuid,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    int parseInt(dynamic v, int def) =>
        v is int ? v : int.tryParse(v?.toString() ?? '') ?? def;
    double parseDouble(dynamic v, double def) =>
        v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '') ?? def;
    bool parseBool(dynamic v, bool def) {
      if (v is bool) return v;
      if (v == null) return def;
      final low = v.toString().toLowerCase();
      if (low == 'true' || low == '1') return true;
      if (low == 'false' || low == '0') return false;
      return def;
    }

    final rawTmdb = (json['tmdb_api_key'] ?? '').toString().trim();
    final stylePreset = parseInt(json['sub_style_preset'], 0);
    final defColor = stylePreset == 1 ? 1 : 0;
    final defBg = stylePreset == 2 ? 2 : 0;

    return AppSettings(
      tmdbApiKey: rawTmdb.isNotEmpty ? rawTmdb : kDefaultTmdbApiKey,
      webshareEnabled: parseBool(json['webshare_enabled'], true),
      webshareUsername: (json['webshare_username'] ?? '').toString(),
      websharePassword: (json['webshare_password'] ?? '').toString(),
      prehrajtoEnabled: parseBool(json['prehrajto_enabled'], true),
      prehrajtoEmail: (json['prehrajto_email'] ?? '').toString(),
      prehrajtoPassword: (json['prehrajto_password'] ?? '').toString(),
      titulkyUsername: (json['titulky_username'] ?? '').toString(),
      titulkyPassword: (json['titulky_password'] ?? '').toString(),
      preferredLanguage: parseInt(json['preferred_language'], 0),
      dialogueBoost: parseInt(json['dialogue_boost'], 0),
      preferredQuality: parseInt(json['preferred_quality'], 0),
      prioritizePostVod: parseBool(json['prioritize_post_vod'], true),
      wifiOnlyOrWarnCellular: parseBool(json['wifi_only_warn'], false),
      autoPlayBest: parseBool(json['auto_play_best'], false),
      filterDovi: parseBool(json['filter_dovi'], true),
      filterHdr: parseBool(json['filter_hdr'], false),
      subtitleMode: parseInt(json['subtitle_mode'], 0),
      autoSubtitlesForeign: parseBool(json['auto_subtitles_foreign'], true),
      subFontSizePreset: parseInt(json['sub_font_size_preset'], 1),
      subStylePreset: stylePreset,
      subColorPreset: parseInt(json['sub_color_preset'], defColor),
      subFontPreset: parseInt(json['sub_font_preset'], 0),
      subBgPreset: parseInt(json['sub_bg_preset'], defBg),
      subBottomOffset:
          parseDouble(json['sub_bottom_offset'], 28.0).clamp(10.0, 140.0),
      preferCzSubs: parseBool(json['prefer_cz_subs'], true),
      autoBgSubtitles: parseBool(json['auto_bg_subtitles'], true),
      autoPlayNextEpisode: parseBool(json['auto_play_next_episode'], true),
      autoPipOnBackground: parseBool(json['auto_pip_background'], true),
      enablePinchToZoom: parseBool(json['enable_pinch_to_zoom'], true),
      hapticsEnabled: parseBool(json['haptics_enabled'], true),
      traktClientId: (json['trakt_client_id'] ?? '').toString(),
      traktScrobble: parseBool(json['trakt_scrobble'], true),
      mdblistApiKey: (json['mdblist_api_key'] ?? '').toString(),
      mdblistCustomUrl: (json['mdblist_custom_url'] ?? '').toString(),
      deviceUuid: (json['device_uuid'] ?? kDefaultDeviceUuid).toString(),
    );
  }
}

class MediaItem {
  final int id;
  final String mediaType; // 'movie' | 'tv'
  final String imdbId;
  final String title;
  final String originalTitle;
  final List<String> altTitles;
  final String overview;
  final String year;
  final String releaseDate;
  final String poster;
  final String fanart;
  final String landscape;
  final String clearlogo;
  final int duration;
  final List<String> genres;
  final String tagline;
  final double rating;
  final List<String> langTags;
  final bool hasCzDub;
  final VodInfo? vodInfo;

  // Epizoda / historie přehrávání
  final int? season;
  final int? episode;
  final String episodeTitle;
  final String historyKey;
  final int playedAt;
  final int resumePositionSec;
  final int resumeDurationSec;
  final String roleLine;

  // ČSFD TV tipy dne
  final String csfdStation;
  final String csfdStationLogo;
  final String csfdStart;
  final String csfdEnd;
  final String csfdStatus;
  final int csfdPct;
  final int csfdElapsed;
  final int csfdRemaining;

  const MediaItem({
    required this.id,
    required this.mediaType,
    this.imdbId = '',
    required this.title,
    this.originalTitle = '',
    this.altTitles = const [],
    this.overview = '',
    this.year = '',
    this.releaseDate = '',
    this.poster = '',
    this.fanart = '',
    this.landscape = '',
    this.clearlogo = '',
    this.duration = 0,
    this.genres = const [],
    this.tagline = '',
    this.rating = 0.0,
    this.langTags = const [],
    this.hasCzDub = false,
    this.vodInfo,
    this.season,
    this.episode,
    this.episodeTitle = '',
    this.historyKey = '',
    this.playedAt = 0,
    this.resumePositionSec = 0,
    this.resumeDurationSec = 0,
    this.roleLine = '',
    this.csfdStation = '',
    this.csfdStationLogo = '',
    this.csfdStart = '',
    this.csfdEnd = '',
    this.csfdStatus = '',
    this.csfdPct = 0,
    this.csfdElapsed = 0,
    this.csfdRemaining = 0,
  });

  String get uniqueKey => '$mediaType:$id';

  String get bestBackdrop =>
      landscape.isNotEmpty ? landscape : (fanart.isNotEmpty ? fanart : poster);

  String get bestPoster =>
      poster.isNotEmpty ? poster : (landscape.isNotEmpty ? landscape : fanart);

  bool get showCatalogVodBadge {
    if (mediaType != 'movie' || vodInfo == null || !vodInfo!.isOnVod) {
      return false;
    }
    final y = int.tryParse(year.trim());
    if (y == null) return false;
    final curY = DateTime.now().year;
    return y >= curY - 1;
  }

  MediaItem copyWith({
    int? id,
    String? mediaType,
    String? imdbId,
    String? title,
    String? originalTitle,
    List<String>? altTitles,
    String? overview,
    String? year,
    String? releaseDate,
    String? poster,
    String? fanart,
    String? landscape,
    String? clearlogo,
    int? duration,
    List<String>? genres,
    String? tagline,
    double? rating,
    List<String>? langTags,
    bool? hasCzDub,
    VodInfo? vodInfo,
    int? season,
    int? episode,
    String? episodeTitle,
    String? historyKey,
    int? playedAt,
    int? resumePositionSec,
    int? resumeDurationSec,
    String? roleLine,
    String? csfdStation,
    String? csfdStationLogo,
    String? csfdStart,
    String? csfdEnd,
    String? csfdStatus,
    int? csfdPct,
    int? csfdElapsed,
    int? csfdRemaining,
  }) {
    return MediaItem(
      id: id ?? this.id,
      mediaType: mediaType ?? this.mediaType,
      imdbId: imdbId ?? this.imdbId,
      title: title ?? this.title,
      originalTitle: originalTitle ?? this.originalTitle,
      altTitles: altTitles ?? this.altTitles,
      overview: overview ?? this.overview,
      year: year ?? this.year,
      releaseDate: releaseDate ?? this.releaseDate,
      poster: poster ?? this.poster,
      fanart: fanart ?? this.fanart,
      landscape: landscape ?? this.landscape,
      clearlogo: clearlogo ?? this.clearlogo,
      duration: duration ?? this.duration,
      genres: genres ?? this.genres,
      tagline: tagline ?? this.tagline,
      rating: rating ?? this.rating,
      langTags: langTags ?? this.langTags,
      hasCzDub: hasCzDub ?? this.hasCzDub,
      vodInfo: vodInfo ?? this.vodInfo,
      season: season ?? this.season,
      episode: episode ?? this.episode,
      episodeTitle: episodeTitle ?? this.episodeTitle,
      historyKey: historyKey ?? this.historyKey,
      playedAt: playedAt ?? this.playedAt,
      resumePositionSec: resumePositionSec ?? this.resumePositionSec,
      resumeDurationSec: resumeDurationSec ?? this.resumeDurationSec,
      roleLine: roleLine ?? this.roleLine,
      csfdStation: csfdStation ?? this.csfdStation,
      csfdStationLogo: csfdStationLogo ?? this.csfdStationLogo,
      csfdStart: csfdStart ?? this.csfdStart,
      csfdEnd: csfdEnd ?? this.csfdEnd,
      csfdStatus: csfdStatus ?? this.csfdStatus,
      csfdPct: csfdPct ?? this.csfdPct,
      csfdElapsed: csfdElapsed ?? this.csfdElapsed,
      csfdRemaining: csfdRemaining ?? this.csfdRemaining,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'media_type': mediaType,
        'imdb_id': imdbId,
        'title': title,
        'original_title': originalTitle,
        'alt_titles': altTitles,
        'overview': overview,
        'year': year,
        'release_date': releaseDate,
        'poster': poster,
        'fanart': fanart,
        'landscape': landscape,
        'clearlogo': clearlogo,
        'duration': duration,
        'genres': genres,
        'tagline': tagline,
        'rating': rating,
        'lang_tags': langTags,
        'has_cz_dub': hasCzDub,
        if (vodInfo != null) 'vod_info': vodInfo!.toJson(),
        'season': season,
        'episode': episode,
        'episode_title': episodeTitle,
        'history_key': historyKey,
        'played_at': playedAt,
        'resume_position_sec': resumePositionSec,
        'resume_duration_sec': resumeDurationSec,
        'role_line': roleLine,
        'csfd_station': csfdStation,
        'csfd_station_logo': csfdStationLogo,
        'csfd_start': csfdStart,
        'csfd_end': csfdEnd,
        'csfd_status': csfdStatus,
        'csfd_pct': csfdPct,
        'csfd_elapsed': csfdElapsed,
        'csfd_remaining': csfdRemaining,
      };

  factory MediaItem.fromJson(Map<String, dynamic> json) {
    return MediaItem(
      id: (json['id'] is int)
          ? json['id'] as int
          : int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      mediaType: (json['media_type'] ?? 'movie').toString(),
      imdbId: (json['imdb_id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      originalTitle: (json['original_title'] ?? json['title'] ?? '').toString(),
      altTitles: List<String>.from((json['alt_titles'] ?? const []) as List),
      overview: (json['overview'] ?? '').toString(),
      year: (json['year'] ?? '').toString(),
      releaseDate: (json['release_date'] ?? '').toString(),
      poster: (json['poster'] ?? '').toString(),
      fanart: (json['fanart'] ?? '').toString(),
      landscape: (json['landscape'] ?? '').toString(),
      clearlogo: (json['clearlogo'] ?? '').toString(),
      duration: int.tryParse(json['duration']?.toString() ?? '0') ?? 0,
      genres: List<String>.from((json['genres'] ?? const []) as List),
      tagline: (json['tagline'] ?? '').toString(),
      rating: double.tryParse(json['rating']?.toString() ?? '0') ?? 0.0,
      langTags: List<String>.from((json['lang_tags'] ?? const []) as List),
      hasCzDub: json['has_cz_dub'] == true,
      vodInfo: VodInfo.tryParse(json['vod_info']),
      season: json['season'] != null
          ? int.tryParse(json['season'].toString())
          : null,
      episode: json['episode'] != null
          ? int.tryParse(json['episode'].toString())
          : null,
      episodeTitle: (json['episode_title'] ?? '').toString(),
      historyKey: (json['history_key'] ?? '').toString(),
      playedAt: int.tryParse(json['played_at']?.toString() ?? '0') ?? 0,
      resumePositionSec:
          int.tryParse(json['resume_position_sec']?.toString() ?? '0') ?? 0,
      resumeDurationSec:
          int.tryParse(json['resume_duration_sec']?.toString() ?? '0') ?? 0,
      roleLine: (json['role_line'] ?? '').toString(),
      csfdStation: (json['csfd_station'] ?? '').toString(),
      csfdStationLogo: (json['csfd_station_logo'] ?? '').toString(),
      csfdStart: (json['csfd_start'] ?? '').toString(),
      csfdEnd: (json['csfd_end'] ?? '').toString(),
      csfdStatus: (json['csfd_status'] ?? '').toString(),
      csfdPct: int.tryParse(json['csfd_pct']?.toString() ?? '0') ?? 0,
      csfdElapsed: int.tryParse(json['csfd_elapsed']?.toString() ?? '0') ?? 0,
      csfdRemaining:
          int.tryParse(json['csfd_remaining']?.toString() ?? '0') ?? 0,
    );
  }
}

class TvSeason {
  final int seasonNumber;
  final String name;
  final int episodeCount;
  final String poster;
  final String airDate;

  const TvSeason({
    required this.seasonNumber,
    required this.name,
    required this.episodeCount,
    this.poster = '',
    this.airDate = '',
  });
}

class TvEpisode {
  final int season;
  final int episode;
  final String name;
  final String overview;
  final String airDate;
  final int duration;
  final int runtimeMin;
  final double rating;
  final String still;

  const TvEpisode({
    required this.season,
    required this.episode,
    required this.name,
    this.overview = '',
    this.airDate = '',
    this.duration = 0,
    this.runtimeMin = 0,
    this.rating = 0.0,
    this.still = '',
  });

  String get code =>
      'S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}';
}

class PersonCredit {
  final int id;
  final String name;
  final String role;
  final String profile;

  const PersonCredit({
    required this.id,
    required this.name,
    this.role = '',
    this.profile = '',
  });
}

class PersonSearchItem {
  final int id;
  final String name;
  final String poster;
  final String fanart;
  final String department;
  final String plot;

  const PersonSearchItem({
    required this.id,
    required this.name,
    this.poster = '',
    this.fanart = '',
    this.department = '',
    this.plot = '',
  });
}

class PersonProfile {
  final int id;
  final String name;
  final String department;
  final String birthday;
  final String placeOfBirth;
  final String biography;
  final String profile;
  final String fanart;
  final List<MediaItem> known;
  final List<MediaItem> movies;
  final List<MediaItem> tv;

  const PersonProfile({
    required this.id,
    required this.name,
    this.department = '',
    this.birthday = '',
    this.placeOfBirth = '',
    this.biography = '',
    this.profile = '',
    this.fanart = '',
    this.known = const [],
    this.movies = const [],
    this.tv = const [],
  });
}

class MediaDetail {
  final MediaItem item;
  final List<TvSeason> seasons;
  final List<PersonCredit> cast;
  final List<PersonCredit> crew;
  final String trailerKey;
  final List<MediaItem> similar;

  const MediaDetail({
    required this.item,
    this.seasons = const [],
    this.cast = const [],
    this.crew = const [],
    this.trailerKey = '',
    this.similar = const [],
  });
}

class RawFileEntry {
  final String ident;
  final String name;
  final int size;
  final String password;
  final int positiveVotes;
  final int negativeVotes;
  final String type;
  final String source; // 'webshare' | 'prehrajto'
  final String ptPath;
  final DateTime? uploadedAt;

  const RawFileEntry({
    required this.ident,
    required this.name,
    this.size = 0,
    this.password = '0',
    this.positiveVotes = 0,
    this.negativeVotes = 0,
    this.type = '',
    this.source = 'webshare',
    this.ptPath = '',
    this.uploadedAt,
  });
}

class StreamItem {
  final String ident;
  final String name;
  final String cleanName;
  final int sizeBytes;
  final String sizeFormatted;
  final double bitrateMbps;
  final String resolution;
  final String language;
  final String audioShort;
  final String codecShort;
  final String hdrLabel;
  final bool isDovi;
  final bool isHdr;
  final bool isKinorip;
  final String sourceShort;
  final bool isDolby;
  final int langRank;
  final int resRank;
  final int prefQualityMatch;
  final int score;
  final String source;
  final String ptPath;
  final bool isSampleFallback;
  final DateTime? uploadedAt;
  final bool isPreVodSuspect;
  final bool isPostVodVerified;

  const StreamItem({
    required this.ident,
    required this.name,
    required this.cleanName,
    required this.sizeBytes,
    required this.sizeFormatted,
    required this.bitrateMbps,
    required this.resolution,
    required this.language,
    required this.audioShort,
    required this.codecShort,
    required this.hdrLabel,
    required this.isDovi,
    required this.isHdr,
    required this.isKinorip,
    required this.sourceShort,
    required this.isDolby,
    required this.langRank,
    required this.resRank,
    required this.prefQualityMatch,
    required this.score,
    this.source = 'webshare',
    this.ptPath = '',
    this.isSampleFallback = false,
    this.uploadedAt,
    this.isPreVodSuspect = false,
    this.isPostVodVerified = false,
  });

  StreamItem copyWith({
    bool? isSampleFallback,
    bool? isPreVodSuspect,
    bool? isPostVodVerified,
    DateTime? uploadedAt,
  }) {
    return StreamItem(
      ident: ident,
      name: name,
      cleanName: cleanName,
      sizeBytes: sizeBytes,
      sizeFormatted: sizeFormatted,
      bitrateMbps: bitrateMbps,
      resolution: resolution,
      language: language,
      audioShort: audioShort,
      codecShort: codecShort,
      hdrLabel: hdrLabel,
      isDovi: isDovi,
      isHdr: isHdr,
      isKinorip: isKinorip,
      sourceShort: sourceShort,
      isDolby: isDolby,
      langRank: langRank,
      resRank: resRank,
      prefQualityMatch: prefQualityMatch,
      score: score,
      source: source,
      ptPath: ptPath,
      isSampleFallback: isSampleFallback ?? this.isSampleFallback,
      uploadedAt: uploadedAt ?? this.uploadedAt,
      isPreVodSuspect: isPreVodSuspect ?? this.isPreVodSuspect,
      isPostVodVerified: isPostVodVerified ?? this.isPostVodVerified,
    );
  }
}

class ResolvedStream {
  final String url;
  final String prehrajtoSubUrl;
  final Map<String, String> headers;
  final String source;
  final String name;

  const ResolvedStream({
    required this.url,
    this.prehrajtoSubUrl = '',
    this.headers = const {},
    this.source = 'webshare',
    this.name = '',
  });
}

class PlayContext {
  final String mediaType;
  final int tmdbId;
  final String imdbId;
  final String titleCs;
  final String titleOrig;
  final String year;
  final int? season;
  final int? episode;
  final String episodeTitle;
  final String poster;
  final String fanart;
  final String landscape;
  final String clearlogo;
  final int duration;
  final double rating;
  final String overview;
  final List<String> altTitles;
  final List<TvEpisode> seasonEpisodes;
  final VodInfo? vodInfo;

  const PlayContext({
    required this.mediaType,
    this.tmdbId = 0,
    this.imdbId = '',
    required this.titleCs,
    this.titleOrig = '',
    this.year = '',
    this.season,
    this.episode,
    this.episodeTitle = '',
    this.poster = '',
    this.fanart = '',
    this.landscape = '',
    this.clearlogo = '',
    this.duration = 0,
    this.rating = 0.0,
    this.overview = '',
    this.altTitles = const [],
    this.seasonEpisodes = const [],
    this.vodInfo,
  });

  factory PlayContext.fromMediaItem(
    MediaItem item, {
    int? season,
    int? episode,
    String episodeTitle = '',
    int? durationOverride,
    String? stillOverride,
    List<TvEpisode> seasonEpisodes = const [],
  }) {
    return PlayContext(
      mediaType: item.mediaType,
      tmdbId: item.id,
      imdbId: item.imdbId,
      titleCs: item.title,
      titleOrig:
          item.originalTitle.isNotEmpty ? item.originalTitle : item.title,
      year: item.year,
      season: season ?? item.season,
      episode: episode ?? item.episode,
      episodeTitle: episodeTitle.isNotEmpty ? episodeTitle : item.episodeTitle,
      poster: item.poster,
      fanart: item.fanart,
      landscape: (stillOverride != null && stillOverride.isNotEmpty)
          ? stillOverride
          : item.landscape,
      clearlogo: item.clearlogo,
      duration: durationOverride ?? item.duration,
      rating: item.rating,
      overview: item.overview,
      altTitles: item.altTitles,
      seasonEpisodes: seasonEpisodes,
      vodInfo: item.vodInfo,
    );
  }

  String get historyKey =>
      (mediaType == 'tv' && season != null && episode != null)
          ? 'tv:$tmdbId:S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}'
          : 'movie:$tmdbId';

  String get displayTitle {
    if (mediaType == 'tv' && season != null && episode != null) {
      final code =
          'S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}';
      return episodeTitle.isNotEmpty
          ? '$titleCs • $code – $episodeTitle'
          : '$titleCs • $code';
    }
    return titleCs;
  }
}

class CsfdTip {
  final String title;
  final String year;
  final String start;
  final String end;
  final String station;
  final String stationLogoUrl;
  final bool isSeries;

  const CsfdTip({
    required this.title,
    this.year = '',
    required this.start,
    this.end = '',
    required this.station,
    this.stationLogoUrl = '',
    this.isSeries = false,
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'year': year,
        'start': start,
        'end': end,
        'station': station,
        'station_logo_url': stationLogoUrl,
        'is_series': isSeries,
      };

  factory CsfdTip.fromJson(Map<String, dynamic> json) => CsfdTip(
        title: (json['title'] ?? '').toString(),
        year: (json['year'] ?? '').toString(),
        start: (json['start'] ?? '').toString(),
        end: (json['end'] ?? '').toString(),
        station: (json['station'] ?? 'TV').toString(),
        stationLogoUrl: (json['station_logo_url'] ?? '').toString(),
        isSeries: json['is_series'] == true,
      );
}

class TraktSession {
  final String accessToken;
  final String refreshToken;
  final int expiresAt;
  final String username;

  const TraktSession({
    required this.accessToken,
    this.refreshToken = '',
    this.expiresAt = 0,
    this.username = '',
  });

  Map<String, dynamic> toJson() => {
        'access_token': accessToken,
        'refresh_token': refreshToken,
        'expires_at': expiresAt,
        'username': username,
      };

  factory TraktSession.fromJson(Map<String, dynamic> json) => TraktSession(
        accessToken: (json['access_token'] ?? '').toString(),
        refreshToken: (json['refresh_token'] ?? '').toString(),
        expiresAt: int.tryParse(json['expires_at']?.toString() ?? '0') ?? 0,
        username: (json['username'] ?? '').toString(),
      );

  static TraktSession? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> &&
          (decoded['access_token'] ?? '').toString().isNotEmpty) {
        return TraktSession.fromJson(decoded);
      }
    } catch (_) {}
    return null;
  }
}

class GenreOption {
  final int id;
  final String name;
  const GenreOption({required this.id, required this.name});
}

class FeedPageResult {
  final List<MediaItem> items;
  final int page;
  final int totalPages;
  final int? nextTmdbPage;
  final bool hasNext;

  const FeedPageResult({
    required this.items,
    required this.page,
    this.totalPages = 1,
    this.nextTmdbPage,
    this.hasNext = false,
  });
}