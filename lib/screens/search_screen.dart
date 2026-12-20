import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';

import '../models/models.dart';
import '../services/app_state.dart';
import '../widgets/detail_sheet.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/media_card.dart';
import '../widgets/profile_header_actions.dart';
import 'person_screen.dart';

class _GenreTile {
  final int id;
  final String name;
  final List<Color> colors;
  final IconData icon;
  const _GenreTile(this.id, this.name, this.colors, this.icon);
}

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static final List<_GenreTile> _genreTiles = [
    _GenreTile(
      28,
      'Akční',
      [const Color(0xFF2B0B0E), const Color(0xFF141418)],
      CupertinoIcons.flame_fill,
    ),
    _GenreTile(
      878,
      'Sci-Fi',
      [const Color(0xFF0B1B38), const Color(0xFF141418)],
      CupertinoIcons.sparkles,
    ),
    _GenreTile(
      35,
      'Komedie',
      [const Color(0xFF332008), const Color(0xFF141418)],
      CupertinoIcons.smiley_fill,
    ),
    _GenreTile(
      27,
      'Horory',
      [const Color(0xFF260D33), const Color(0xFF141418)],
      CupertinoIcons.moon_stars_fill,
    ),
    _GenreTile(
      53,
      'Thrillery',
      [const Color(0xFF0A2626), const Color(0xFF141418)],
      CupertinoIcons.eye_fill,
    ),
    _GenreTile(
      16,
      'Animované',
      [const Color(0xFF330D22), const Color(0xFF141418)],
      CupertinoIcons.wand_stars,
    ),
    _GenreTile(
      80,
      'Krimi',
      [const Color(0xFF1E242B), const Color(0xFF141418)],
      CupertinoIcons.shield_lefthalf_fill,
    ),
    _GenreTile(
      12,
      'Dobrodružné',
      [const Color(0xFF0D2916), const Color(0xFF141418)],
      CupertinoIcons.compass_fill,
    ),
    _GenreTile(
      14,
      'Fantasy',
      [const Color(0xFF22113B), const Color(0xFF141418)],
      CupertinoIcons.bolt_fill,
    ),
    _GenreTile(
      10749,
      'Romantické',
      [const Color(0xFF360D1A), const Color(0xFF141418)],
      CupertinoIcons.heart_fill,
    ),
  ];

  final TextEditingController _ctrl = TextEditingController();
  final ScrollController _scroll = ScrollController();
  Timer? _debounce;

  String _mode = 'multi';
  bool _loading = false;
  String? _error;
  List<MediaItem> _mediaResults = [];
  List<PersonSearchItem> _peopleResults = [];
  int _page = 1;
  bool _hasNext = false;
  _GenreTile? _activeGenre;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_loading || !_hasNext || _mode == 'person') return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 500) {
      if (_activeGenre != null) {
        _openGenre(_activeGenre!, append: true);
      } else {
        _runSearch(append: true, recordHistory: false);
      }
    }
  }

  void _onQueryChanged(String val) {
    setState(() {});
    _debounce?.cancel();
    final q = val.trim();
    if (q.isEmpty) {
      setState(() {
        _mediaResults = [];
        _peopleResults = [];
        _error = null;
        _hasNext = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      _runSearch(append: false, recordHistory: false);
    });
  }

  Future<void> _openGenre(_GenreTile tile, {bool append = false}) async {
    final appState = AppStateScope.of(context);
    AppHaptics.selection();
    if (!append) {
      FocusScope.of(context).unfocus();
      setState(() {
        _activeGenre = tile;
        _mode = 'movie';
        _page = 1;
        _mediaResults = [];
        _peopleResults = [];
        _hasNext = false;
        _error = null;
      });
    }
    setState(() => _loading = true);
    try {
      final res = await appState.tmdb.fetchFeed(
        appState.settings,
        mediaType: 'movie',
        feed: 'genre',
        genreId: tile.id.toString(),
        page: _page,
      );
      var items = res.items;
      if (appState.settings.hasWebshareCreds && items.isNotEmpty) {
        items = await appState.webshare
            .enrichLanguagesParallel(appState.settings, items);
      }
      if (!mounted) return;
      setState(() {
        _mediaResults = append ? [..._mediaResults, ...items] : items;
        _page++;
        _hasNext = res.hasNext;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _runSearch({
    bool append = false,
    bool recordHistory = true,
  }) async {
    final q = _ctrl.text.trim();
    if (q.isEmpty) return;
    final appState = AppStateScope.of(context);

    if (!append) {
      if (recordHistory) {
        FocusScope.of(context).unfocus();
        await appState.addSearchHistory(_mode, q);
      }
      if (!mounted) return;
      setState(() {
        _activeGenre = null;
        _page = 1;
        _mediaResults = [];
        _peopleResults = [];
        _hasNext = false;
        _error = null;
      });
    }

    setState(() => _loading = true);
    try {
      if (_mode == 'person') {
        final people = await appState.tmdb.searchPeople(appState.settings, q);
        if (!mounted) return;
        setState(() {
          _peopleResults = people;
          _hasNext = false;
          _loading = false;
        });
      } else {
        final res = await appState.tmdb.searchMedia(
          appState.settings,
          mode: _mode,
          query: q,
          page: _page,
        );
        var items = res.items;
        if (appState.settings.hasWebshareCreds && items.isNotEmpty) {
          items = await appState.webshare
              .enrichLanguagesParallel(appState.settings, items);
        }
        if (!mounted) return;
        setState(() {
          _mediaResults = append ? [..._mediaResults, ...items] : items;
          _page++;
          _hasNext = res.hasNext;
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _deleteHistoryItem(AppState appState, int idx) async {
    AppHaptics.selection();
    appState.searchHistory.removeAt(idx);
    await appState.storage.saveSearchHistory(appState.searchHistory);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final mq = MediaQuery.of(context);
    final isLandscape = mq.size.width > mq.size.height;
    final topPad = mq.padding.top;
    final bottomPad = mq.padding.bottom;
    final headerHeight = topPad + 114.0;
    final posterCols = isLandscape ? 5 : 3;
    final hasResults =
        _mediaResults.isNotEmpty || _peopleResults.isNotEmpty;

    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFF000000),
      child: Stack(
        children: [
          Positioned.fill(
            child: _buildBody(
              appState,
              hasResults,
              posterCols,
              headerHeight,
              bottomPad,
            ),
          ),
          // Plynulý horní přechod pod vyhledávacím polem a stavovým řádkem
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Container(
                height: headerHeight + 16.0,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFF000000),
                      Color(0xE8000000),
                      Color(0x99000000),
                      Color(0x00000000),
                    ],
                    stops: [0.0, 0.54, 0.82, 1.0],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(16, topPad + 12.0, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: CupertinoSearchTextField(
                          controller: _ctrl,
                          placeholder: 'Hledat filmy, seriály, herce...',
                          placeholderStyle: const TextStyle(
                            color: Color(0xFF8E8E93),
                            fontSize: 15,
                          ),
                          style: const TextStyle(
                            color: Color(0xFFFFFFFF),
                            fontSize: 15,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          backgroundColor: const Color(0xE614141A),
                          itemColor: const Color(0xFF8E8E93),
                          onChanged: _onQueryChanged,
                          onSubmitted: (_) {
                            _debounce?.cancel();
                            _runSearch(append: false, recordHistory: true);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      const ProfileHeaderActions(),
                    ],
                  ),
                ),
                if (_activeGenre != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: GestureDetector(
                      onTap: () {
                        AppHaptics.light();
                        setState(() {
                          _activeGenre = null;
                          _mediaResults = [];
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE50914),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              CupertinoIcons.chevron_back,
                              color: Color(0xFFFFFFFF),
                              size: 15,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _activeGenre!.name,
                              style: const TextStyle(
                                color: Color(0xFFFFFFFF),
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  SizedBox(
                    height: 35,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        _modePill('multi', 'Vše'),
                        const SizedBox(width: 8),
                        _modePill('movie', 'Filmy'),
                        const SizedBox(width: 8),
                        _modePill('tv', 'Seriály'),
                        const SizedBox(width: 8),
                        _modePill('person', 'Herci a tvůrci'),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _modePill(String mode, String label) {
    return LiquidGlassPill(
      label: label,
      active: _mode == mode,
      onTap: () {
        setState(() => _mode = mode);
        if (_ctrl.text.trim().isNotEmpty) {
          _runSearch(append: false, recordHistory: false);
        }
      },
    );
  }

  Widget _buildBody(
    AppState appState,
    bool hasResults,
    int posterCols,
    double headerHeight,
    double bottomPad,
  ) {
    final gridBottomPad =
        ((bottomPad > 0.0 ? bottomPad : 12.0) + 92.0).toDouble();

    if (_loading && !hasResults) {
      return GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, headerHeight + 8, 16, gridBottomPad),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: posterCols,
          childAspectRatio: 2.0 / 3.0,
          crossAxisSpacing: 10,
          mainAxisSpacing: 12,
        ),
        itemCount: 12,
        itemBuilder: (_, __) => const ShimmerSkeleton(),
      );
    }

    if (_error != null && !hasResults) {
      return Center(
        child: Padding(
          padding: EdgeInsets.fromLTRB(24, headerHeight, 24, gridBottomPad),
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF8E8E93),
              fontSize: 14.5,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      );
    }

    if (!hasResults && _ctrl.text.trim().isEmpty && _activeGenre == null) {
      return _buildModernDiscoverySections(
        appState,
        headerHeight,
        gridBottomPad,
      );
    }

    if (_mode == 'person') {
      return GridView.builder(
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, headerHeight + 8, 16, gridBottomPad),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: posterCols,
          childAspectRatio: 0.72,
          crossAxisSpacing: 12,
          mainAxisSpacing: 16,
        ),
        itemCount: _peopleResults.length,
        itemBuilder: (context, idx) {
          final p = _peopleResults[idx];
          return GestureDetector(
            onTap: () {
              AppHaptics.selection();
              if (_ctrl.text.trim().isNotEmpty) {
                appState.addSearchHistory(_mode, _ctrl.text.trim());
              }
              Navigator.of(context).push(
                CupertinoPageRoute<void>(
                  fullscreenDialog: true,
                  builder: (_) => PersonScreen(
                    personId: p.id,
                    initialName: p.name,
                  ),
                ),
              );
            },
            child: Column(
              children: [
                LayoutBuilder(
                  builder: (_, c) => PersonInitialsAvatar(
                    name: p.name,
                    imageUrl: p.poster,
                    size: c.maxWidth.clamp(68.0, 112.0).toDouble(),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  p.name,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFFFFFFF),
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    decoration: TextDecoration.none,
                  ),
                ),
                Text(
                  p.department,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF8E8E93),
                    fontSize: 11,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
          );
        },
      );
    }

    return GridView.builder(
      controller: _scroll,
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16, headerHeight + 8, 16, gridBottomPad),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: posterCols,
        childAspectRatio: 2.0 / 3.0,
        crossAxisSpacing: 10,
        mainAxisSpacing: 12,
      ),
      itemCount: _mediaResults.length + (_loading ? 3 : 0),
      itemBuilder: (context, idx) {
        if (idx >= _mediaResults.length) {
          return const ShimmerSkeleton();
        }
        final it = _mediaResults[idx];
        final heroTag =
            'search_${_activeGenre?.id ?? _mode}_${idx}_${it.uniqueKey}';
        return MediaCard(
          item: it,
          portrait: true,
          heroTag: heroTag,
          onTap: () {
            if (_ctrl.text.trim().isNotEmpty) {
              appState.addSearchHistory(_mode, _ctrl.text.trim());
            }
            showTitleDetailModal(
              context,
              it.mediaType,
              it.id,
              fallback: it,
              heroTag: heroTag,
            );
          },
        );
      },
    );
  }

  Widget _buildModernDiscoverySections(
    AppState appState,
    double headerHeight,
    double gridBottomPad,
  ) {
    final trending = appState.trending;

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16, headerHeight + 8, 16, gridBottomPad),
      children: [
        if (appState.searchHistory.isNotEmpty) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Nedávná hledání',
                style: TextStyle(
                  color: Color(0xFFFFFFFF),
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  decoration: TextDecoration.none,
                ),
              ),
              GestureDetector(
                onTap: () {
                  AppHaptics.light();
                  appState.clearSearchHistory();
                },
                child: const Text(
                  'Vymazat',
                  style: TextStyle(
                    color: Color(0xFF8E8E93),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: List.generate(appState.searchHistory.length, (i) {
              final h = appState.searchHistory[i];
              final q = h['query'] ?? '';
              final m = h['mode'] ?? 'multi';
              return GestureDetector(
                onTap: () {
                  AppHaptics.selection();
                  setState(() => _mode = m);
                  _ctrl.text = q;
                  _runSearch(append: false, recordHistory: false);
                },
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF141418),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: const Color(0x14FFFFFF),
                      width: 0.5,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        q,
                        style: const TextStyle(
                          color: Color(0xFFFFFFFF),
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: () => _deleteHistoryItem(appState, i),
                        child: const Icon(
                          CupertinoIcons.xmark_circle_fill,
                          size: 15,
                          color: Color(0xFF8E8E93),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 20),
        ],

        // 1. SEKCE: „Právě nejhledanější“
        if (trending.isNotEmpty) ...[
          const Text(
            'Právě nejhledanější',
            style: TextStyle(
              color: Color(0xFFFFFFFF),
              fontWeight: FontWeight.w800,
              fontSize: 18,
              letterSpacing: -0.3,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 85,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: trending.take(10).length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (ctx, idx) {
                final item = trending[idx];
                final bgUrl = item.bestBackdrop;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    AppHaptics.light();
                    showTitleDetailModal(
                      context,
                      item.mediaType,
                      item.id,
                      fallback: item,
                    );
                  },
                  child: Container(
                    width: 150,
                    height: 85,
                    decoration: BoxDecoration(
                      color: const Color(0xFF141418),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0x14FFFFFF),
                        width: 0.5,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (bgUrl.isNotEmpty)
                          CachedNetworkImage(
                            imageUrl: bgUrl,
                            fit: BoxFit.cover,
                            memCacheWidth: 450,
                            errorWidget: (_, __, ___) => Image.asset(
                              'assets/fanart.jpg',
                              fit: BoxFit.cover,
                            ),
                          )
                        else
                          Image.asset('assets/fanart.jpg', fit: BoxFit.cover),
                        Container(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Color(0x00000000),
                                Color(0xD9000000),
                              ],
                              stops: [0.35, 1.0],
                            ),
                          ),
                        ),
                        Positioned(
                          left: 8,
                          right: 8,
                          bottom: 7,
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFFFFFFFF),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 24),
        ],

        // 2. SEKCE: „Procházet žánry“
        const Text(
          'Procházet žánry',
          style: TextStyle(
            color: Color(0xFFFFFFFF),
            fontWeight: FontWeight.w800,
            fontSize: 18,
            letterSpacing: -0.3,
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            childAspectRatio: 1.85,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: _genreTiles.length,
          itemBuilder: (_, idx) {
            final g = _genreTiles[idx];
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openGenre(g),
              child: Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: g.colors,
                  ),
                  border: Border.all(
                    color: const Color(0x14FFFFFF),
                    width: 0.5,
                  ),
                ),
                child: Stack(
                  children: [
                    Align(
                      alignment: Alignment.topLeft,
                      child: Text(
                        g.name,
                        style: const TextStyle(
                          color: Color(0xFFFFFFFF),
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          letterSpacing: -0.2,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.bottomRight,
                      child: Opacity(
                        opacity: 0.22,
                        child: Icon(
                          g.icon,
                          color: const Color(0xFFFFFFFF),
                          size: 44,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}