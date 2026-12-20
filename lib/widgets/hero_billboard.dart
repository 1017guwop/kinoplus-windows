import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';
import 'liquid_glass.dart';

class HeroBillboard extends StatefulWidget {
  final List<MediaItem> items;
  final void Function(MediaItem item, String heroTag) onPlay;
  final void Function(MediaItem item, String heroTag) onInfo;

  const HeroBillboard({
    super.key,
    required this.items,
    required this.onPlay,
    required this.onInfo,
  });

  @override
  State<HeroBillboard> createState() => _HeroBillboardState();
}

class _HeroBillboardState extends State<HeroBillboard> {
  late final PageController _pageCtrl = PageController(viewportFraction: 1.0);
  int _activeIndex = 0;
  double _pageOffset = 0.0;

  @override
  void initState() {
    super.initState();
    _pageCtrl.addListener(() {
      if (!mounted) return;
      setState(() => _pageOffset = _pageCtrl.page ?? 0.0);
    });
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final appState = AppStateScope.of(context);
    final mq = MediaQuery.of(context);
    final topPad = mq.padding.top;
    final isLandscape = mq.size.width > mq.size.height;
    final double heroHeight = topPad + (isLandscape ? 320.0 : 490.0);

    return RepaintBoundary(
      child: ColoredBox(
        color: NetflixTheme.bgBlack,
        child: Column(
          children: [
            SizedBox(
              height: heroHeight,
              width: double.infinity,
              child: PageView.builder(
                controller: _pageCtrl,
                physics: const BouncingScrollPhysics(),
                itemCount: widget.items.length,
                onPageChanged: (idx) {
                  AppHaptics.selection();
                  setState(() => _activeIndex = idx);
                },
                itemBuilder: (context, idx) {
                  final item = widget.items[idx];
                  final heroTag = 'hero_${idx}_${item.uniqueKey}';
                  final delta =
                      (idx - _pageOffset).clamp(-1.0, 1.0).toDouble();
                  final inWl = appState.isInWatchlist(item.mediaType, item.id);
                  final imgUrl = isLandscape
                      ? item.bestBackdrop
                      : (item.poster.isNotEmpty
                          ? item.poster
                          : item.bestBackdrop);

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      AppHaptics.light();
                      widget.onInfo(item, heroTag);
                    },
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Positioned.fill(
                          child: ClipRect(
                            child: Transform.translate(
                              offset: Offset(delta * 20.0, 0),
                              child: Transform.scale(
                                scale: 1.04,
                                alignment: Alignment.center,
                                child: Hero(
                                  tag: heroTag,
                                  child: SizedBox.expand(
                                    child: imgUrl.isNotEmpty
                                        ? CachedNetworkImage(
                                            imageUrl: imgUrl,
                                            fit: BoxFit.cover,
                                            alignment: isLandscape
                                                ? Alignment.center
                                                : Alignment.topCenter,
                                            memCacheWidth:
                                                isLandscape ? 1100 : 780,
                                            fadeInDuration: const Duration(
                                              milliseconds: 240,
                                            ),
                                            errorWidget: (_, __, ___) =>
                                                Image.asset(
                                              'assets/fanart.jpg',
                                              fit: BoxFit.cover,
                                              alignment: Alignment.center,
                                            ),
                                          )
                                        : Image.asset(
                                            'assets/fanart.jpg',
                                            fit: BoxFit.cover,
                                            alignment: Alignment.center,
                                          ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Plynulý horní a spodní fade přechod do čistě černé (#000000) ve stylu Oneplay
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.black.withValues(alpha: 0.72),
                                  Colors.black.withValues(alpha: 0.32),
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: 0.20),
                                  Colors.black.withValues(alpha: 0.70),
                                  Colors.black.withValues(alpha: 0.94),
                                  NetflixTheme.bgBlack,
                                ],
                                stops: const [
                                  0.0,
                                  0.13,
                                  0.26,
                                  0.50,
                                  0.72,
                                  0.89,
                                  1.0,
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 20,
                          right: 20,
                          bottom: 14,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Transform.translate(
                                offset: Offset(-delta * 12.0, 0),
                                child: item.clearlogo.isNotEmpty
                                    ? ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 265,
                                          maxHeight: 78,
                                        ),
                                        child: CachedNetworkImage(
                                          imageUrl: item.clearlogo,
                                          fit: BoxFit.contain,
                                          memCacheWidth: 520,
                                          fadeInDuration: const Duration(
                                            milliseconds: 220,
                                          ),
                                          errorWidget: (_, __, ___) =>
                                              _HeroTextFallback(item.title),
                                        ),
                                      )
                                    : _HeroTextFallback(item.title),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (item.langTags.isNotEmpty) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: NetflixTheme.badgeBackground(
                                          item.langTags.first,
                                        ),
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: Text(
                                        item.langTags.first,
                                        style: TextStyle(
                                          color: NetflixTheme.badgeTextColor(
                                            item.langTags.first,
                                          ),
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          decoration: TextDecoration.none,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  Flexible(
                                    child: Text(
                                      [
                                        if (item.year.isNotEmpty) item.year,
                                        ...item.genres.take(2),
                                        if (item.rating > 0)
                                          '${(item.rating * 10).round()} % shoda',
                                      ].join(' • '),
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        decoration: TextDecoration.none,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Expanded(
                                    child: LiquidGlassPressable(
                                      pressedScale: 0.95,
                                      onTap: () {
                                        AppHaptics.medium();
                                        widget.onPlay(item, heroTag);
                                      },
                                      haptic: false,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(13),
                                        ),
                                        child: const Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              CupertinoIcons.play_fill,
                                              color: Colors.black,
                                              size: 19,
                                            ),
                                            SizedBox(width: 6),
                                            Text(
                                              'Přehrát',
                                              style: TextStyle(
                                                color: Colors.black,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 15,
                                                letterSpacing: -0.2,
                                                decoration: TextDecoration.none,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: LiquidGlassPressable(
                                      pressedScale: 0.95,
                                      onTap: () {
                                        AppHaptics.light();
                                        appState.toggleWatchlist(item);
                                      },
                                      haptic: false,
                                      child: LiquidGlassContainer(
                                        borderRadius: 13,
                                        activeHighlight: inWl,
                                        shadows: const [],
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              inWl
                                                  ? CupertinoIcons.checkmark_alt
                                                  : CupertinoIcons.plus,
                                              color: Colors.white,
                                              size: 18,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              inWl
                                                  ? 'V seznamu'
                                                  : 'Můj seznam',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14.5,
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
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            if (widget.items.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(widget.items.length, (i) {
                    final active = i == _activeIndex;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: active ? 20 : 6,
                      height: 5.5,
                      decoration: BoxDecoration(
                        color: active ? Colors.white : Colors.white24,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    );
                  }),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HeroTextFallback extends StatelessWidget {
  final String title;
  const _HeroTextFallback(this.title);

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w900,
        letterSpacing: -0.6,
        color: Colors.white,
        decoration: TextDecoration.none,
        shadows: [
          Shadow(color: Colors.black54, blurRadius: 16),
        ],
      ),
    );
  }
}