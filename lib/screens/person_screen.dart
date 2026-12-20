import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';
import '../widgets/detail_sheet.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/media_card.dart';

class PersonScreen extends StatefulWidget {
  final int personId;
  final String initialName;

  const PersonScreen({
    super.key,
    required this.personId,
    this.initialName = '',
  });

  @override
  State<PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends State<PersonScreen> {
  PersonProfile? _profile;
  bool _loading = true;
  String? _error;
  int _tab = 0;
  bool _bioExpanded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final appState = AppStateScope.of(context);
    try {
      final p = await appState.tmdb.getPersonProfileAndCredits(
        appState.settings,
        widget.personId,
      );
      if (!mounted) return;
      setState(() {
        _profile = p;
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

  Widget _buildBackButton() {
    return LiquidGlassLensButton(
      icon: CupertinoIcons.chevron_back,
      label: 'Zpět',
      iconSize: 16,
      onTap: () {
        AppHaptics.light();
        Navigator.of(context).pop();
      },
    );
  }

  Widget _buildCloseButton() {
    return LiquidGlassLensButton(
      icon: CupertinoIcons.xmark,
      size: 34,
      iconSize: 15,
      onTap: () {
        AppHaptics.light();
        Navigator.of(context).popUntil((route) => route.isFirst);
      },
    );
  }

  Widget _buildBiography(String bio) {
    const bioStyle = TextStyle(
      color: NetflixTheme.textSecondary,
      fontSize: 13.5,
      height: 1.48,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: bio, style: bioStyle),
          maxLines: 3,
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: constraints.maxWidth);
        final isOverflowing = painter.didExceedMaxLines;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              bio,
              maxLines: _bioExpanded ? null : 3,
              overflow:
                  _bioExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
              style: bioStyle,
            ),
            if (isOverflowing)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  AppHaptics.selection();
                  setState(() => _bioExpanded = !_bioExpanded);
                },
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _bioExpanded ? 'Zobrazit méně' : 'Zobrazit více',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _profile;
    final mq = MediaQuery.of(context);
    final isLandscape = mq.size.width > mq.size.height;
    final bottomPad = mq.padding.bottom;
    final cols = isLandscape ? 5 : 3;
    final items = p == null
        ? const <MediaItem>[]
        : (_tab == 0 ? p.known : (_tab == 1 ? p.movies : p.tv));

    return Scaffold(
      backgroundColor: NetflixTheme.bgDeep,
      body: ColoredBox(
        color: NetflixTheme.bgDeep,
        child: _loading
            ? SafeArea(
                child: Stack(
                  children: [
                    Positioned(
                      top: 10,
                      left: 14,
                      child: _buildBackButton(),
                    ),
                    const Center(child: CupertinoActivityIndicator(radius: 15)),
                  ],
                ),
              )
            : _error != null
                ? SafeArea(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white70),
                            ),
                            const SizedBox(height: 16),
                            _buildBackButton(),
                          ],
                        ),
                      ),
                    ),
                  )
                : CustomScrollView(
                    physics: const BouncingScrollPhysics(),
                    slivers: [
                      SliverAppBar(
                        expandedHeight: 245,
                        pinned: true,
                        automaticallyImplyLeading: false,
                        leadingWidth: 120,
                        backgroundColor: NetflixTheme.bgDeep,
                        leading: Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 12),
                            child: _buildBackButton(),
                          ),
                        ),
                        actions: [
                          Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: Center(child: _buildCloseButton()),
                          ),
                        ],
                        flexibleSpace: FlexibleSpaceBar(
                          background: Stack(
                            fit: StackFit.expand,
                            children: [
                              const ColoredBox(color: NetflixTheme.bgDeep),
                              ShaderMask(
                                shaderCallback: (rect) => const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [Colors.white, Colors.transparent],
                                  stops: [0.35, 1.0],
                                ).createShader(rect),
                                blendMode: BlendMode.dstIn,
                                child: p!.fanart.isNotEmpty
                                    ? CachedNetworkImage(
                                        imageUrl: p.fanart,
                                        memCacheWidth: 900,
                                        fit: BoxFit.cover,
                                        errorWidget: (_, __, ___) =>
                                            Image.asset('assets/fanart.jpg',
                                                fit: BoxFit.cover),
                                      )
                                    : Image.asset('assets/fanart.jpg',
                                        fit: BoxFit.cover),
                              ),
                              Positioned(
                                left: 16,
                                right: 16,
                                bottom: 14,
                                child: Row(
                                  children: [
                                    PersonInitialsAvatar(
                                      name: p.name.isNotEmpty
                                          ? p.name
                                          : widget.initialName,
                                      imageUrl: p.profile,
                                      size: 84,
                                      borderWidth: 2,
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            p.name.isNotEmpty
                                                ? p.name
                                                : widget.initialName,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 22,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: -0.4,
                                            ),
                                          ),
                                          if (p.department.isNotEmpty)
                                            Text(
                                              p.department,
                                              style: const TextStyle(
                                                color:
                                                    NetflixTheme.textSecondary,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 13.5,
                                              ),
                                            ),
                                          if (p.birthday.isNotEmpty)
                                            Text(
                                              'Narození: ${p.birthday}',
                                              style: const TextStyle(
                                                color: NetflixTheme.textMuted,
                                                fontSize: 12.5,
                                              ),
                                            ),
                                          if (p.placeOfBirth.isNotEmpty)
                                            Text(
                                              p.placeOfBirth,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: NetflixTheme.textMuted,
                                                fontSize: 12.5,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (p.biography.isNotEmpty) ...[
                                _buildBiography(p.biography),
                                const SizedBox(height: 18),
                              ],
                              Row(
                                children: [
                                  LiquidGlassPill(
                                    label: 'Nejznámější (${p.known.length})',
                                    active: _tab == 0,
                                    onTap: () => setState(() => _tab = 0),
                                  ),
                                  const SizedBox(width: 8),
                                  LiquidGlassPill(
                                    label: 'Filmy (${p.movies.length})',
                                    active: _tab == 1,
                                    onTap: () => setState(() => _tab = 1),
                                  ),
                                  const SizedBox(width: 8),
                                  LiquidGlassPill(
                                    label: 'Seriály (${p.tv.length})',
                                    active: _tab == 2,
                                    onTap: () => setState(() => _tab = 2),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          0,
                          16,
                          (bottomPad > 0.0 ? bottomPad : 16.0) + 28.0,
                        ),
                        sliver: SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            childAspectRatio: 2.0 / 3.0,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 12,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, idx) {
                              final it = items[idx];
                              final heroTag =
                                  'person_${widget.personId}_${_tab}_${idx}_${it.uniqueKey}';
                              return MediaCard(
                                item: it,
                                portrait: true,
                                heroTag: heroTag,
                                onTap: () => showTitleDetailModal(
                                  context,
                                  it.mediaType,
                                  it.id,
                                  fallback: it,
                                  heroTag: heroTag,
                                ),
                              );
                            },
                            childCount: items.length,
                          ),
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}