import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_shader/liquid_glass_shader.dart';

import '../models/models.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';
import '../widgets/liquid_glass.dart';
import 'home_screen.dart';
import 'my_netflix_screen.dart';
import 'news_hot_screen.dart';
import 'player_screen.dart';
import 'search_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tabIndex = 0;

  bool _pipControlsVisible = true;
  bool _pipTop = false;
  bool _pipLeft = false;
  Offset? _pipDragOffset;

  static const List<IconData> _idleIcons = [
    CupertinoIcons.house,
    CupertinoIcons.flame,
    CupertinoIcons.search,
    CupertinoIcons.person,
  ];

  static const List<IconData> _activeIcons = [
    CupertinoIcons.house_fill,
    CupertinoIcons.flame_fill,
    CupertinoIcons.search,
    CupertinoIcons.person_fill,
  ];

  static const List<String> _tabLabels = [
    'Domů',
    'Novinky',
    'Hledat',
    'Můj profil',
  ];

  @override
  void initState() {
    super.initState();
    PipController.instance.addListener(_onPipChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      AppStateScope.of(context).loadHome();
    });
  }

  @override
  void dispose() {
    PipController.instance.removeListener(_onPipChanged);
    super.dispose();
  }

  void _onPipChanged() {
    if (mounted) setState(() {});
  }

  void _switchTab(int idx) {
    if (_tabIndex == idx) return;
    AppHaptics.light();
    setState(() => _tabIndex = idx);
  }

  Future<void> _maximizePip() async {
    final session = PipController.instance.detachForMaximize();
    if (session == null || !mounted) return;
    AppHaptics.medium();
    await Navigator.of(context).push(
      CupertinoPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => PlayerScreen(
          ctx: session.ctx,
          stream: session.stream,
          resolved: session.resolved,
          existingPip: session,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final bottomPad = mq.padding.bottom;
    final topPad = mq.padding.top;
    final pipSession = PipController.instance.session;

    const double pipW = 240.0;
    const double pipH = 135.0;
    final double minX = mq.padding.left + 16.0;
    final double maxX =
        (mq.size.width - pipW - mq.padding.right - 16.0).clamp(minX, 4000.0);
    final double minY = topPad + 64.0;
    final double maxY =
        (mq.size.height - pipH - bottomPad - 92.0).clamp(minY, 4000.0);

    final double snapX = _pipLeft ? minX : maxX;
    final double snapY = _pipTop ? minY : maxY;
    final double curX = (_pipDragOffset?.dx ?? snapX).clamp(minX, maxX);
    final double curY = (_pipDragOffset?.dy ?? snapY).clamp(minY, maxY);

    return Scaffold(
      backgroundColor: NetflixTheme.bgBlack,
      extendBody: true,
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          RepaintBoundary(
            child: IndexedStack(
              index: _tabIndex,
              children: [
                ColoredBox(
                  color: NetflixTheme.bgBlack,
                  child: HomeScreen(onOpenSearchTab: () => _switchTab(2)),
                ),
                const ColoredBox(
                  color: NetflixTheme.bgBlack,
                  child: NewsHotScreen(),
                ),
                const ColoredBox(
                  color: NetflixTheme.bgBlack,
                  child: SearchScreen(),
                ),
                const ColoredBox(
                  color: NetflixTheme.bgBlack,
                  child: MyNetflixScreen(),
                ),
              ],
            ),
          ),

          if (pipSession != null)
            AnimatedPositioned(
              duration: _pipDragOffset == null
                  ? const Duration(milliseconds: 280)
                  : Duration.zero,
              curve: Curves.easeOutCubic,
              left: curX,
              top: curY,
              width: pipW,
              height: pipH,
              child: MouseRegion(
                cursor: SystemMouseCursors.move,
                onEnter: (_) {
                  if (!_pipControlsVisible) {
                    setState(() => _pipControlsVisible = true);
                  }
                },
                child: GestureDetector(
                  onTap: () => setState(
                    () => _pipControlsVisible = !_pipControlsVisible,
                  ),
                  onPanStart: (_) {
                    setState(() => _pipDragOffset = Offset(curX, curY));
                  },
                  onPanUpdate: (details) {
                    final prev = _pipDragOffset ?? Offset(curX, curY);
                    setState(() {
                      _pipDragOffset = Offset(
                        (prev.dx + details.delta.dx).clamp(minX, maxX),
                        (prev.dy + details.delta.dy).clamp(minY, maxY),
                      );
                    });
                  },
                  onPanEnd: (_) {
                    final pos = _pipDragOffset ?? Offset(curX, curY);
                    final centerX = pos.dx + pipW / 2;
                    final centerY = pos.dy + pipH / 2;
                    AppHaptics.selection();
                    setState(() {
                      _pipLeft = centerX < mq.size.width / 2;
                      _pipTop = centerY < mq.size.height / 2;
                      _pipDragOffset = null;
                    });
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.8),
                          blurRadius: 26,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (pipSession.ctx.landscape.isNotEmpty ||
                            pipSession.ctx.poster.isNotEmpty)
                          Image.network(
                            pipSession.ctx.landscape.isNotEmpty
                                ? pipSession.ctx.landscape
                                : pipSession.ctx.poster,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                const ColoredBox(color: Colors.black),
                          )
                        else
                          Center(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              child: Text(
                                pipSession.ctx.displayTitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        AnimatedOpacity(
                          opacity: _pipControlsVisible ? 1.0 : 0.0,
                          duration: const Duration(milliseconds: 160),
                          child: IgnorePointer(
                            ignoring: !_pipControlsVisible,
                            child: Container(
                              color: Colors.black.withValues(alpha: 0.42),
                              child: Stack(
                                children: [
                                  Positioned(
                                    top: 5,
                                    left: 5,
                                    child: LiquidGlassIconButton(
                                      icon: CupertinoIcons
                                          .arrow_up_left_arrow_down_right,
                                      size: 28,
                                      iconSize: 13,
                                      onTap: _maximizePip,
                                    ),
                                  ),
                                  Positioned(
                                    top: 5,
                                    right: 5,
                                    child: LiquidGlassIconButton(
                                      icon: CupertinoIcons.xmark,
                                      size: 28,
                                      iconSize: 13,
                                      onTap: () =>
                                          PipController.instance.closePip(),
                                    ),
                                  ),
                                  Center(
                                    child: LiquidGlassIconButton(
                                      icon: PipController.instance.isPlaying
                                          ? CupertinoIcons.pause_fill
                                          : CupertinoIcons.play_fill,
                                      size: 38,
                                      iconSize: 18,
                                      onTap: () => PipController.instance
                                          .togglePlayPause(),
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
                ),
              ),
            ),

          Positioned(
            left: 16,
            right: 16,
            bottom: (bottomPad > 0.0 ? bottomPad : 16.0).toDouble(),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: RepaintBoundary(
                  child: LiquidTabBar(
                    tabCount: 4,
                    selectedIndex: _tabIndex,
                    onSelected: _switchTab,
                    style: GlassStyle.clear,
                    shareBackdrop: false,
                    rim: false,
                    edge: false,
                    shadows: const [
                      BoxShadow(
                        color: Color(0x45000000),
                        blurRadius: 24,
                        offset: Offset(0, 8),
                      ),
                    ],
                    metrics: LiquidTabBarMetrics.stacked.copyWith(
                      thickness: 62,
                      tabExtent: double.infinity,
                    ),
                    lens: const LiquidTabBarLens(
                      tint: Color(0x990A0A0E),
                      specular: 0.0,
                      magnification: 1.15,
                      liftedExtent: 1.15,
                    ),
                    motion: LiquidTabBarMotion.standard,
                    onTick: (_) => AppHaptics.light(),
                    tabBuilder: (context, index, active) {
                      return _TabHoverItem(
                        icon: active ? _activeIcons[index] : _idleIcons[index],
                        label: _tabLabels[index],
                        active: active,
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabHoverItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool active;

  const _TabHoverItem({
    required this.icon,
    required this.label,
    required this.active,
  });

  @override
  State<_TabHoverItem> createState() => _TabHoverItemState();
}

class _TabHoverItemState extends State<_TabHoverItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.active
        ? Colors.white
        : (_hovered ? const Color(0xFFD8D8E0) : const Color(0xFF9A9AA2));
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedScale(
        scale: widget.active ? 1.04 : (_hovered ? 1.02 : 1.0),
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              widget.icon,
              color: color,
              size: 22,
            ),
            const SizedBox(height: 2),
            Text(
              widget.label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                color: color,
                fontSize: 10.5,
                fontWeight:
                    widget.active ? FontWeight.w600 : FontWeight.w500,
                letterSpacing: -0.2,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}