import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../screens/person_screen.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';
import 'liquid_glass.dart';
import 'media_card.dart';
import 'stream_sheet.dart';
import 'trailer_player_sheet.dart';

Future<void> showTitleDetailModal(
  BuildContext context,
  String mediaType,
  int tmdbId, {
  MediaItem? fallback,
  String? heroTag,
}) {
  if (tmdbId <= 0 && fallback != null) {
    return showStreamPickerSheet(context, PlayContext.fromMediaItem(fallback));
  }
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => _TitleDetailModalRoute(
        mediaType: mediaType,
        tmdbId: tmdbId,
        fallback: fallback,
        heroTag: heroTag,
      ),
      transitionsBuilder: (_, animation, __, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              child: FadeTransition(
                opacity: curved,
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.55),
                ),
              ),
            ),
            SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 1.0),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          ],
        );
      },
    ),
  );
}

class _TitleDetailModalRoute extends StatefulWidget {
  final String mediaType;
  final int tmdbId;
  final MediaItem? fallback;
  final String? heroTag;

  const _TitleDetailModalRoute({
    required this.mediaType,
    required this.tmdbId,
    this.fallback,
    this.heroTag,
  });

  @override
  State<_TitleDetailModalRoute> createState() => _TitleDetailModalRouteState();
}

class _TitleDetailModalRouteState extends State<_TitleDetailModalRoute> {
  double _dragOffsetY = 0.0;
  bool _isDragging = false;
  bool _dismissing = false;

  void _dismissOnce({bool haptic = true}) {
    if (_dismissing || !mounted) return;
    _dismissing = true;
    if (haptic) AppHaptics.light();
    Navigator.of(context).maybePop();
  }

  void _closeAllToRoot() {
    if (_dismissing || !mounted) return;
    _dismissing = true;
    AppHaptics.light();
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _resetDrag() {
    if (_dismissing || !mounted) return;
    if (_dragOffsetY != 0.0 || _isDragging) {
      setState(() {
        _dragOffsetY = 0.0;
        _isDragging = false;
      });
    }
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    if (_dismissing) return;
    final dy = details.primaryDelta ?? 0.0;
    if (dy == 0.0) return;
    if (dy > 0 || _dragOffsetY > 0) {
      setState(() {
        _isDragging = true;
        _dragOffsetY = (_dragOffsetY + dy).clamp(0.0, 500.0);
      });
    }
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    if (_dismissing) return;
    final velocity = details.primaryVelocity ?? 0.0;
    if (_dragOffsetY > 110.0 || velocity > 600.0) {
      _dismissOnce();
    } else {
      _resetDrag();
    }
  }

  void _onVerticalDragCancel() {
    _resetDrag();
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (_dismissing) return false;
    if (notification is ScrollUpdateNotification) {
      if (notification.dragDetails != null) {
        if (notification.metrics.pixels < 0) {
          final nextOffset =
              (-notification.metrics.pixels * 1.15).clamp(0.0, 500.0);
          setState(() {
            _isDragging = true;
            _dragOffsetY = nextOffset;
          });
        } else if (_dragOffsetY > 0) {
          setState(() {
            _dragOffsetY = 0.0;
          });
        }
      }
    } else if (notification is OverscrollNotification) {
      if (notification.dragDetails != null && notification.overscroll < 0) {
        setState(() {
          _isDragging = true;
          _dragOffsetY =
              (_dragOffsetY - notification.overscroll * 0.7).clamp(0.0, 500.0);
        });
      }
    } else if (notification is ScrollEndNotification) {
      if (_dragOffsetY > 110.0) {
        _dismissOnce();
      } else {
        _resetDrag();
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final isLandscape = mq.size.width > mq.size.height;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _dismissOnce(haptic: false),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () {},
          child: AnimatedContainer(
            duration: _isDragging
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(0.0, _dragOffsetY, 0.0),
            width: isLandscape ? 740 : double.infinity,
            height: mq.size.height * (isLandscape ? 0.94 : 0.92),
            decoration: const BoxDecoration(
              color: Color(0xFF0A0A0C),
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Material(
              type: MaterialType.transparency,
              child: NotificationListener<ScrollNotification>(
                onNotification: _handleScrollNotification,
                child: _TitleDetailSheetBody(
                  mediaType: widget.mediaType,
                  tmdbId: widget.tmdbId,
                  fallback: widget.fallback,
                  heroTag: widget.heroTag,
                  onHeaderDragUpdate: _onVerticalDragUpdate,
                  onHeaderDragEnd: _onVerticalDragEnd,
                  onHeaderDragCancel: _onVerticalDragCancel,
                  onBackTap: () => _dismissOnce(),
                  onCloseAllTap: _closeAllToRoot,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TitleDetailSheetBody extends StatefulWidget {
  final String mediaType;
  final int tmdbId;
  final MediaItem? fallback;
  final String? heroTag;
  final GestureDragUpdateCallback onHeaderDragUpdate;
  final GestureDragEndCallback onHeaderDragEnd;
  final VoidCallback onHeaderDragCancel;
  final VoidCallback onBackTap;
  final VoidCallback onCloseAllTap;

  const _TitleDetailSheetBody({
    required this.mediaType,
    required this.tmdbId,
    this.fallback,
    this.heroTag,
    required this.onHeaderDragUpdate,
    required this.onHeaderDragEnd,
    required this.onHeaderDragCancel,
    required this.onBackTap,
    required this.onCloseAllTap,
  });

  @override
  State<_TitleDetailSheetBody> createState() => _TitleDetailSheetBodyState();
}

class _TitleDetailSheetBodyState extends State<_TitleDetailSheetBody> {
  MediaDetail? _detail;
  bool _loading = true;
  String? _error;

  int _selectedSeason = 1;
  List<TvEpisode> _episodes = [];
  bool _loadingEpisodes = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadDetail());
  }

  Future<void> _loadDetail() async {
    final appState = AppStateScope.of(context);
    try {
      final det = await appState.tmdb.getFullMediaDetail(
        appState.settings,
        widget.mediaType,
        widget.tmdbId,
      );
      if (!mounted) return;
      setState(() {
        _detail = det;
        _loading = false;
        if (det.seasons.isNotEmpty) {
          _selectedSeason = det.seasons.first.seasonNumber;
        }
      });
      if (widget.mediaType == 'tv' && det.seasons.isNotEmpty) {
        await _loadEpisodes(_selectedSeason);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _loadEpisodes(int seasonNum) async {
    final appState = AppStateScope.of(context);
    setState(() {
      _selectedSeason = seasonNum;
      _loadingEpisodes = true;
    });
    try {
      final eps = await appState.tmdb.getTvSeasonEpisodes(
        appState.settings,
        widget.tmdbId,
        seasonNum,
      );
      if (!mounted) return;
      setState(() {
        _episodes = eps;
        _loadingEpisodes = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingEpisodes = false);
    }
  }

  void _openStreamsMain() {
    final item = _detail?.item ?? widget.fallback;
    if (item == null) return;
    AppHaptics.light();
    if (item.mediaType == 'tv') {
      if (_episodes.isNotEmpty) {
        _playEpisode(_episodes.first);
      } else {
        showStreamPickerSheet(
          context,
          PlayContext.fromMediaItem(item, season: _selectedSeason, episode: 1),
        );
      }
    } else {
      showStreamPickerSheet(context, PlayContext.fromMediaItem(item));
    }
  }

  void _playEpisode(TvEpisode ep) {
    final item = _detail?.item ?? widget.fallback;
    if (item == null) return;
    AppHaptics.light();
    showStreamPickerSheet(
      context,
      PlayContext.fromMediaItem(
        item,
        season: ep.season,
        episode: ep.episode,
        episodeTitle: ep.name,
        durationOverride: ep.duration > 0 ? ep.duration : item.duration,
        stillOverride: ep.still,
        seasonEpisodes: _episodes,
      ),
    );
  }

  Widget _buildFallbackTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        color: Color(0xFFFFFFFF),
        decoration: TextDecoration.none,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final item = _detail?.item ?? widget.fallback;
    final bgUrl = item?.bestBackdrop ?? '';
    final mq = MediaQuery.of(context);
    final isLandscape = mq.size.width > mq.size.height;
    final vod = item?.vodInfo;
    final canGoBack = Navigator.of(context).canPop();

    Widget headerImg = bgUrl.isNotEmpty
        ? CachedNetworkImage(
            imageUrl: bgUrl,
            fit: BoxFit.cover,
            memCacheWidth: 960,
            fadeInDuration: const Duration(milliseconds: 220),
            errorWidget: (_, __, ___) =>
                Image.asset('assets/fanart.jpg', fit: BoxFit.cover),
          )
        : Image.asset('assets/fanart.jpg', fit: BoxFit.cover);

    if (widget.heroTag != null) {
      headerImg = Hero(
        tag: widget.heroTag!,
        child: headerImg,
      );
    }

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: widget.onHeaderDragUpdate,
            onVerticalDragEnd: widget.onHeaderDragEnd,
            onVerticalDragCancel: widget.onHeaderDragCancel,
            child: Stack(
              children: [
                SizedBox(
                  height: isLandscape ? 195 : 240,
                  width: double.infinity,
                  child: ShaderMask(
                    shaderCallback: (rect) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.white, Colors.white, Colors.transparent],
                      stops: [0.0, 0.45, 1.0],
                    ).createShader(rect),
                    blendMode: BlendMode.dstIn,
                    child: headerImg,
                  ),
                ),
                Positioned(
                  top: 10,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      width: 40,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.38),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                ),
                if (canGoBack)
                  Positioned(
                    top: 12,
                    left: 12,
                    child: LiquidGlassLensButton(
                      icon: CupertinoIcons.chevron_back,
                      label: 'Zpět',
                      iconSize: 16,
                      onTap: widget.onBackTap,
                    ),
                  ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: LiquidGlassLensButton(
                    icon: CupertinoIcons.xmark,
                    size: 34,
                    iconSize: 15,
                    onTap: widget.onCloseAllTap,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_loading && item == null)
          const SliverFillRemaining(
            child: Center(child: CupertinoActivityIndicator(radius: 15)),
          )
        else if (_error != null && item == null)
          SliverFillRemaining(
            child: Center(
              child: Text(
                _error!,
                style: const TextStyle(color: Color(0xFF8E8E93)),
              ),
            ),
          )
        else if (item != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                18,
                0,
                18,
                (mq.padding.bottom > 0.0 ? mq.padding.bottom : 18.0) + 24.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (item.clearlogo.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ConstrainedBox(
                        constraints:
                            const BoxConstraints(maxWidth: 240, maxHeight: 60),
                        child: CachedNetworkImage(
                          imageUrl: item.clearlogo,
                          fit: BoxFit.contain,
                          alignment: Alignment.centerLeft,
                          memCacheWidth: 480,
                          fadeInDuration: const Duration(milliseconds: 220),
                          errorWidget: (_, __, ___) =>
                              _buildFallbackTitle(item.title),
                        ),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _buildFallbackTitle(item.title),
                    ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (item.rating > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0x2622C55E),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'TMDB ${(item.rating * 10).round()} %',
                            style: const TextStyle(
                              color: Color(0xFF4ADE80),
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      if (item.year.isNotEmpty)
                        Text(
                          item.year,
                          style: const TextStyle(
                            color: Color(0xFF8E8E93),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      if (item.duration > 0)
                        Text(
                          '${(item.duration / 60).round()} min',
                          style: const TextStyle(
                            color: Color(0xFF8E8E93),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      if (vod != null && vod.vodLabel.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: vod.isOnVod
                                ? NetflixTheme.badgeBackground('VOD')
                                : const Color(0x2AFFD60A),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            vod.vodLabel,
                            style: TextStyle(
                              color: vod.isOnVod
                                  ? NetflixTheme.badgeTextColor('VOD')
                                  : const Color(0xFFFFD60A),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ...item.langTags.map(
                        (tag) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: NetflixTheme.badgeBackground(tag),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            tag,
                            style: TextStyle(
                              color: NetflixTheme.badgeTextColor(tag),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // 1. Hlavní bílé tlačítko ▶ Přehrát
                  LiquidGlassPressable(
                    pressedScale: 0.96,
                    onTap: _openStreamsMain,
                    haptic: false,
                    child: Container(
                      width: double.infinity,
                      height: 48,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFFFF),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            CupertinoIcons.play_fill,
                            color: Color(0xFF000000),
                            size: 19,
                          ),
                          SizedBox(width: 7),
                          Text(
                            'Přehrát',
                            style: TextStyle(
                              color: Color(0xFF000000),
                              fontWeight: FontWeight.w800,
                              fontSize: 15.5,
                              letterSpacing: -0.2,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 2. Liquid Glass tlačítka (Můj seznam, Trailer, Zdroje)
                  SizedBox(
                    height: 44,
                    child: Row(
                      children: [
                        Expanded(
                          child: LiquidGlassPressable(
                            pressedScale: 0.95,
                            onTap: () {
                              AppHaptics.light();
                              appState.toggleWatchlist(item);
                            },
                            haptic: false,
                            child: LiquidGlassContainer(
                              borderRadius: 12,
                              activeHighlight: appState.isInWatchlist(
                                item.mediaType,
                                item.id,
                              ),
                              shadows: const [],
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    appState.isInWatchlist(
                                      item.mediaType,
                                      item.id,
                                    )
                                        ? CupertinoIcons.checkmark_alt
                                        : CupertinoIcons.plus,
                                    color: const Color(0xFFFFFFFF),
                                    size: 17,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    appState.isInWatchlist(
                                      item.mediaType,
                                      item.id,
                                    )
                                        ? 'V seznamu'
                                        : 'Můj seznam',
                                    style: const TextStyle(
                                      color: Color(0xFFFFFFFF),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.2,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if ((_detail?.trailerKey ?? '').isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: LiquidGlassPressable(
                              pressedScale: 0.95,
                              onTap: () {
                                AppHaptics.light();
                                showTrailerPlayerModal(
                                  context,
                                  trailerKey: _detail!.trailerKey,
                                  title: item.title,
                                );
                              },
                              haptic: false,
                              child: LiquidGlassContainer(
                                borderRadius: 12,
                                shadows: const [],
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      CupertinoIcons.film,
                                      color: Color(0xFFFFFFFF),
                                      size: 17,
                                    ),
                                    SizedBox(width: 5),
                                    Text(
                                      'Trailer',
                                      style: TextStyle(
                                        color: Color(0xFFFFFFFF),
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.2,
                                        decoration: TextDecoration.none,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(width: 10),
                        Expanded(
                          child: LiquidGlassPressable(
                            pressedScale: 0.95,
                            onTap: _openStreamsMain,
                            haptic: false,
                            child: LiquidGlassContainer(
                              borderRadius: 12,
                              shadows: const [],
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    CupertinoIcons.layers,
                                    color: Color(0xFFFFFFFF),
                                    size: 17,
                                  ),
                                  SizedBox(width: 5),
                                  Text(
                                    'Zdroje',
                                    style: TextStyle(
                                      color: Color(0xFFFFFFFF),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.2,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (item.overview.isNotEmpty)
                    Text(
                      item.overview,
                      style: const TextStyle(
                        color: Color(0xFFFFFFFF),
                        fontSize: 14,
                        height: 1.48,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  if (item.genres.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      item.genres.take(4).join(' • '),
                      style: const TextStyle(
                        color: Color(0xFF8E8E93),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                  if (item.mediaType == 'tv' &&
                      (_detail?.seasons.isNotEmpty ?? false)) ...[
                    const SizedBox(height: 20),
                    const Text(
                      'Epizody',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFFFFFFF),
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        itemCount: _detail!.seasons.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) {
                          final s = _detail!.seasons[idx];
                          final active = s.seasonNumber == _selectedSeason;
                          return LiquidGlassPill(
                            label: '${s.name} (${s.episodeCount})',
                            active: active,
                            onTap: () => _loadEpisodes(s.seasonNumber),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: _loadingEpisodes
                          ? const Column(
                              key: ValueKey('ep_loading'),
                              children: [
                                ShimmerSkeleton(aspectRatio: 16 / 4.5),
                                SizedBox(height: 10),
                                ShimmerSkeleton(aspectRatio: 16 / 4.5),
                              ],
                            )
                          : Column(
                              key: ValueKey('ep_list_$_selectedSeason'),
                              children: _episodes.map((ep) {
                                final watched = appState.isEpisodeWatched(
                                  item.id,
                                  ep.season,
                                  ep.episode,
                                );
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => _playEpisode(ep),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(9),
                                          child: SizedBox(
                                            width: 136,
                                            height: 76,
                                            child: Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                if (ep.still.isNotEmpty)
                                                  CachedNetworkImage(
                                                    imageUrl: ep.still,
                                                    memCacheWidth: 340,
                                                    fit: BoxFit.cover,
                                                    fadeInDuration:
                                                        const Duration(
                                                      milliseconds: 200,
                                                    ),
                                                    errorWidget: (_, __, ___) =>
                                                        Image.asset(
                                                      'assets/fanart.jpg',
                                                      fit: BoxFit.cover,
                                                    ),
                                                  )
                                                else
                                                  Image.asset(
                                                    'assets/fanart.jpg',
                                                    fit: BoxFit.cover,
                                                  ),
                                                Center(
                                                  child: Container(
                                                    padding:
                                                        const EdgeInsets.all(7),
                                                    decoration: BoxDecoration(
                                                      color: Colors.black
                                                          .withValues(
                                                        alpha: 0.65,
                                                      ),
                                                      shape: BoxShape.circle,
                                                      border: Border.all(
                                                        color: Colors.white70,
                                                      ),
                                                    ),
                                                    child: const Icon(
                                                      CupertinoIcons.play_fill,
                                                      color: Colors.white,
                                                      size: 16,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      '${ep.episode}. ${ep.name}',
                                                      maxLines: 2,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        color:
                                                            Color(0xFFFFFFFF),
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 14,
                                                        decoration:
                                                            TextDecoration.none,
                                                      ),
                                                    ),
                                                  ),
                                                  if (watched)
                                                    const Padding(
                                                      padding: EdgeInsets.only(
                                                          left: 6),
                                                      child: Icon(
                                                        CupertinoIcons
                                                            .checkmark_alt_circle_fill,
                                                        size: 16,
                                                        color:
                                                            Color(0xFF30D158),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                              if (ep.runtimeMin > 0)
                                                Text(
                                                  '${ep.runtimeMin} min',
                                                  style: const TextStyle(
                                                    color: Color(0xFF8E8E93),
                                                    fontSize: 12,
                                                    decoration:
                                                        TextDecoration.none,
                                                  ),
                                                ),
                                              if (ep.overview.isNotEmpty)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          top: 4),
                                                  child: Text(
                                                    ep.overview,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: Color(0xFF8E8E93),
                                                      fontSize: 12.5,
                                                      height: 1.35,
                                                      decoration:
                                                          TextDecoration.none,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                    ),
                  ],

                  if (_detail != null &&
                      (_detail!.cast.isNotEmpty ||
                          _detail!.crew.isNotEmpty)) ...[
                    const SizedBox(height: 22),
                    const Text(
                      'Obsazení a tvůrci',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFFFFFFF),
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 175,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        itemCount:
                            _detail!.crew.length + _detail!.cast.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (context, idx) {
                          final all = [..._detail!.crew, ..._detail!.cast];
                          final person = all[idx];
                          return _CastMemberCard(person: person);
                        },
                      ),
                    ),
                  ],

                  if (_detail != null && _detail!.similar.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    const Text(
                      'Podobné tituly',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFFFFFFF),
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 12),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: isLandscape ? 5 : 3,
                        childAspectRatio: 2.0 / 3.0,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 12,
                      ),
                      itemCount: _detail!.similar.take(9).length,
                      itemBuilder: (context, idx) {
                        final sim = _detail!.similar[idx];
                        final simTag =
                            'detail_sim_${widget.tmdbId}_${idx}_${sim.uniqueKey}';
                        return MediaCard(
                          item: sim,
                          portrait: true,
                          heroTag: simTag,
                          onTap: () {
                            showTitleDetailModal(
                              context,
                              sim.mediaType,
                              sim.id,
                              fallback: sim,
                              heroTag: simTag,
                            );
                          },
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _CastMemberCard extends StatelessWidget {
  final PersonCredit person;

  const _CastMemberCard({required this.person});

  static String _extractInitials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}'
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final initials = _extractInitials(person.name);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        AppHaptics.selection();
        Navigator.of(context).push(
          CupertinoPageRoute<void>(
            builder: (_) => PersonScreen(
              personId: person.id,
              initialName: person.name,
            ),
          ),
        );
      },
      child: SizedBox(
        width: 104,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 104,
              height: 132,
              decoration: BoxDecoration(
                color: const Color(0xFF141418),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(0x14FFFFFF),
                  width: 0.5,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (person.profile.isNotEmpty)
                    CachedNetworkImage(
                      imageUrl: person.profile,
                      fit: BoxFit.cover,
                      memCacheWidth: 320,
                      errorWidget: (_, __, ___) => _buildFallback(initials),
                    )
                  else
                    _buildFallback(initials),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              person.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFFFFFFFF),
                fontSize: 12,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              person.role,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFF8E8E93),
                fontSize: 11,
                fontWeight: FontWeight.w400,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFallback(String initials) {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment.center,
          radius: 0.8,
          colors: [Color(0xFF1F1F26), Color(0xFF121216)],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Center(
            child: Icon(
              CupertinoIcons.person_fill,
              color: Color(0xFF5A5A66),
              size: 34,
            ),
          ),
          Positioned(
            right: 6,
            bottom: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
              decoration: BoxDecoration(
                color: const Color(0xFF1C1C22),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: const Color(0x14FFFFFF),
                  width: 0.5,
                ),
              ),
              child: Text(
                initials,
                style: const TextStyle(
                  color: Color(0xFFFFFFFF),
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}