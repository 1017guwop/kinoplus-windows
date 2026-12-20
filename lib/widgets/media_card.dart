import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';

class ShimmerSkeleton extends StatefulWidget {
  final double aspectRatio;
  final double borderRadius;

  const ShimmerSkeleton({
    super.key,
    this.aspectRatio = 2 / 3,
    this.borderRadius = 12,
  });

  @override
  State<ShimmerSkeleton> createState() => _ShimmerSkeletonState();
}

class _ShimmerSkeletonState extends State<ShimmerSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  )..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AspectRatio(
        aspectRatio: widget.aspectRatio,
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (_, __) {
            final v = _ctrl.value * 2 - 1;
            return Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(widget.borderRadius),
                gradient: LinearGradient(
                  begin: Alignment(v - 1, -0.2),
                  end: Alignment(v + 1, 0.2),
                  colors: const [
                    Color(0xFF141418),
                    Color(0xFF22222A),
                    Color(0xFF141418),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class PersonInitialsAvatar extends StatelessWidget {
  final String name;
  final String imageUrl;
  final double size;
  final double borderWidth;

  const PersonInitialsAvatar({
    super.key,
    required this.name,
    required this.imageUrl,
    this.size = 76,
    this.borderWidth = 1.0,
  });

  static String _extractInitials(String rawName) {
    final parts = rawName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    final first = parts.first.substring(0, 1).toUpperCase();
    final last = parts.last.substring(0, 1).toUpperCase();
    return '$first$last';
  }

  Widget _initialsFallback() {
    return Container(
      color: const Color(0xFF1A1A20),
      alignment: Alignment.center,
      child: Text(
        _extractInitials(name),
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.86),
          fontSize: (size * 0.34).clamp(13.0, 32.0),
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF1A1A20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.14),
          width: borderWidth,
        ),
      ),
      child: ClipOval(
        child: imageUrl.isNotEmpty
            ? CachedNetworkImage(
                imageUrl: imageUrl,
                memCacheWidth: (size * 3).round(),
                fit: BoxFit.cover,
                fadeInDuration: const Duration(milliseconds: 200),
                placeholder: (_, __) => _initialsFallback(),
                errorWidget: (_, __, ___) => _initialsFallback(),
              )
            : _initialsFallback(),
      ),
    );
  }
}

class MediaCard extends StatefulWidget {
  final MediaItem item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final double width;
  final bool portrait;
  final bool showProgress;
  final int? rankNumber;
  final String? heroTag;

  const MediaCard({
    super.key,
    required this.item,
    required this.onTap,
    this.onLongPress,
    this.width = 122,
    this.portrait = true,
    this.showProgress = false,
    this.rankNumber,
    this.heroTag,
  });

  @override
  State<MediaCard> createState() => _MediaCardState();
}

class _MediaCardState extends State<MediaCard> {
  bool _pressed = false;
  bool _hovered = false;

  String _remainingText(MediaItem item) {
    if (item.resumeDurationSec <= 0) return '';
    final remMin =
        ((item.resumeDurationSec - item.resumePositionSec) / 60).round();
    if (remMin <= 0) return '';
    return 'zbývá $remMin min';
  }

  Widget _buildFallbackPoster() {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset('assets/fanart.jpg', fit: BoxFit.cover),
        Container(
          color: Colors.black.withValues(alpha: 0.35),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final item = widget.item;
    final watched = item.id > 0 && appState.isWatched(item.mediaType, item.id);
    final imgUrl = widget.portrait ? item.bestPoster : item.bestBackdrop;
    final isCsfd = item.csfdStation.isNotEmpty;
    final isLive = item.csfdStatus == 'live';
    final aspect = widget.portrait ? (2 / 3) : (16 / 9);
    final hasRank = widget.rankNumber != null;
    final showVodBadge = item.showCatalogVodBadge && !isCsfd;

    Widget imageWidget = imgUrl.isNotEmpty
        ? CachedNetworkImage(
            imageUrl: imgUrl,
            fit: BoxFit.cover,
            fadeInDuration: const Duration(milliseconds: 220),
            memCacheWidth: widget.portrait ? 340 : 560,
            placeholder: (_, __) => Container(color: NetflixTheme.bgCard),
            errorWidget: (_, __, ___) => _buildFallbackPoster(),
          )
        : _buildFallbackPoster();

    if (widget.heroTag != null) {
      imageWidget = Hero(
        tag: widget.heroTag!,
        child: imageWidget,
      );
    }

    final double progressRatio = item.resumeDurationSec > 0
        ? (item.resumePositionSec / item.resumeDurationSec).clamp(0.03, 1.0)
        : 0.05;

    final double scale = _pressed ? 0.96 : (_hovered ? 1.03 : 1.0);

    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapCancel: () => setState(() => _pressed = false),
          onTapUp: (_) => setState(() => _pressed = false),
          onTap: () {
            AppHaptics.light();
            widget.onTap();
          },
          onLongPress: widget.onLongPress == null
              ? null
              : () {
                  AppHaptics.medium();
                  widget.onLongPress!();
                },
          child: AnimatedScale(
            scale: scale,
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOutCubic,
            child: SizedBox(
              width: hasRank ? widget.width + 24 : widget.width,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: hasRank ? 24 : 0,
                    right: 0,
                    top: 0,
                    bottom: hasRank ? 12 : 0,
                    child: AspectRatio(
                      aspectRatio: aspect,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: _hovered
                                ? Colors.white.withValues(alpha: 0.36)
                                : Colors.transparent,
                            width: 1.0,
                          ),
                          boxShadow: _hovered
                              ? [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.55),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ]
                              : null,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            color: NetflixTheme.bgCard,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                imageWidget,
                                if (!widget.portrait ||
                                    imgUrl.isEmpty ||
                                    isCsfd ||
                                    widget.showProgress)
                                  Positioned.fill(
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Colors.transparent,
                                            Colors.black
                                                .withValues(alpha: 0.90),
                                          ],
                                          stops: const [0.38, 1.0],
                                        ),
                                      ),
                                    ),
                                  ),
                                if (item.langTags.isNotEmpty || showVodBadge)
                                  Positioned(
                                    top: 6,
                                    left: 6,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (item.langTags.isNotEmpty)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color:
                                                  NetflixTheme.badgeBackground(
                                                item.langTags.first,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(5),
                                            ),
                                            child: Text(
                                              item.langTags.first,
                                              style: TextStyle(
                                                color:
                                                    NetflixTheme.badgeTextColor(
                                                  item.langTags.first,
                                                ),
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        if (showVodBadge) ...[
                                          if (item.langTags.isNotEmpty)
                                            const SizedBox(width: 4),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 5.5,
                                              vertical: 2.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color:
                                                  NetflixTheme.badgeBackground(
                                                'VOD',
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(5),
                                            ),
                                            child: Text(
                                              'VOD',
                                              style: TextStyle(
                                                color:
                                                    NetflixTheme.badgeTextColor(
                                                  'VOD',
                                                ),
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                if (watched && !isCsfd)
                                  Positioned(
                                    top: 6,
                                    right: 6,
                                    child: Container(
                                      width: 19,
                                      height: 19,
                                      decoration: BoxDecoration(
                                        color: NetflixTheme.iosGreen
                                            .withValues(alpha: 0.95),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        CupertinoIcons.checkmark_alt,
                                        color: Colors.black,
                                        size: 12.5,
                                      ),
                                    ),
                                  ),
                                if (widget.showProgress && !isCsfd)
                                  Center(
                                    child: Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(
                                          alpha: _hovered ? 0.78 : 0.62,
                                        ),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white70,
                                          width: 1.2,
                                        ),
                                      ),
                                      child: const Icon(
                                        CupertinoIcons.play_fill,
                                        color: Colors.white,
                                        size: 19,
                                      ),
                                    ),
                                  ),
                                if (isCsfd)
                                  Positioned(
                                    top: 6,
                                    right: 6,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            Colors.black.withValues(alpha: 0.78),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (item
                                              .csfdStationLogo.isNotEmpty) ...[
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(2),
                                              child: Container(
                                                color: Colors.white,
                                                padding:
                                                    const EdgeInsets.all(1),
                                                child: CachedNetworkImage(
                                                  imageUrl:
                                                      item.csfdStationLogo,
                                                  height: 11,
                                                  memCacheWidth: 80,
                                                  fit: BoxFit.contain,
                                                  errorWidget: (_, __, ___) =>
                                                      const SizedBox.shrink(),
                                                ),
                                              ),
                                            ),
                                            if (item.csfdStart.isNotEmpty)
                                              const SizedBox(width: 4),
                                          ],
                                          if (item.csfdStart.isNotEmpty)
                                            Text(
                                              item.csfdStart,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                if (!widget.portrait ||
                                    imgUrl.isEmpty ||
                                    isCsfd ||
                                    widget.showProgress)
                                  Positioned(
                                    left: 8,
                                    right: 8,
                                    bottom: 8,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (isLive)
                                          Container(
                                            margin: const EdgeInsets.only(
                                              bottom: 3,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: NetflixTheme.netflixRed,
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: const Text(
                                              'PRÁVĚ BĚŽÍ',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 9,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                          ),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                item.title +
                                                    ((item.mediaType == 'tv' &&
                                                            item.season !=
                                                                null &&
                                                            item.episode !=
                                                                null)
                                                        ? ' • S${item.season.toString().padLeft(2, '0')}E${item.episode.toString().padLeft(2, '0')}'
                                                        : ''),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: -0.2,
                                                ),
                                              ),
                                            ),
                                            if (widget.showProgress &&
                                                _remainingText(item).isNotEmpty)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                  left: 6,
                                                ),
                                                child: Text(
                                                  _remainingText(item),
                                                  style: const TextStyle(
                                                    color: NetflixTheme
                                                        .textSecondary,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        if (isLive) ...[
                                          const SizedBox(height: 5),
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            child: LinearProgressIndicator(
                                              value: (item.csfdPct / 100.0)
                                                  .clamp(0.0, 1.0),
                                              minHeight: 3,
                                              backgroundColor: Colors.white24,
                                              valueColor:
                                                  const AlwaysStoppedAnimation<
                                                      Color>(
                                                NetflixTheme.netflixRed,
                                              ),
                                            ),
                                          ),
                                        ] else if (widget.showProgress) ...[
                                          const SizedBox(height: 5),
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            child: LinearProgressIndicator(
                                              value: progressRatio,
                                              minHeight: 3.5,
                                              backgroundColor: Colors.white24,
                                              valueColor:
                                                  const AlwaysStoppedAnimation<
                                                      Color>(
                                                NetflixTheme.netflixRed,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (hasRank)
                    Positioned(
                      left: 0,
                      bottom: 2,
                      child: IgnorePointer(
                        child: Stack(
                          children: [
                            Text(
                              '${widget.rankNumber}',
                              style: TextStyle(
                                fontSize: 64,
                                height: 0.9,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -4,
                                foreground: Paint()
                                  ..style = PaintingStyle.stroke
                                  ..strokeWidth = 3
                                  ..color = Colors.white.withValues(alpha: 0.65),
                              ),
                            ),
                            Text(
                              '${widget.rankNumber}',
                              style: const TextStyle(
                                fontSize: 64,
                                height: 0.9,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -4,
                                color: Color(0xFF0A0A0C),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}