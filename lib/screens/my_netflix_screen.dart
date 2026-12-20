import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';
import '../widgets/detail_sheet.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/media_card.dart';
import '../widgets/profile_header_actions.dart';
import '../widgets/stream_sheet.dart';

class MyNetflixScreen extends StatelessWidget {
  const MyNetflixScreen({super.key});

  Future<void> _openSelectiveDeleteSheet(
    BuildContext context, {
    required String title,
    required List<MediaItem> items,
    required bool isHistory,
    required Future<void> Function(Set<String> keys) onConfirmDelete,
  }) async {
    if (items.isEmpty) return;
    AppHaptics.light();

    String keyOf(MediaItem it) =>
        isHistory ? it.historyKey : it.uniqueKey;

    final selected = <String>{};

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0B0B18),
      barrierColor: Colors.black.withValues(alpha: 0.65),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final allKeys = items.map(keyOf).toSet();
          final allSelected =
              allKeys.isNotEmpty && selected.length == allKeys.length;
          final bottomPad = MediaQuery.of(ctx).padding.bottom;

          return SafeArea(
            top: false,
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.72,
              child: Column(
                children: [
                  Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(top: 10, bottom: 12),
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 14, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Vymazat z: $title',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                selected.isEmpty
                                    ? 'Vyberte položky ke smazání'
                                    : 'Vybráno: ${selected.length} z ${items.length}',
                                style: const TextStyle(
                                  color: Color(0xFF8E8E9E),
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        LiquidGlassIconButton(
                          icon: CupertinoIcons.xmark,
                          size: 32,
                          iconSize: 15,
                          onTap: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    child: Row(
                      children: [
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            AppHaptics.selection();
                            setModalState(() {
                              if (allSelected) {
                                selected.clear();
                              } else {
                                selected
                                  ..clear()
                                  ..addAll(allKeys);
                              }
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF171728),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: allSelected
                                    ? Colors.white38
                                    : const Color(0x1FFFFFFF),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  allSelected
                                      ? CupertinoIcons.checkmark_circle_fill
                                      : CupertinoIcons.circle,
                                  size: 16,
                                  color: allSelected
                                      ? const Color(0xFFFFD60A)
                                      : Colors.white70,
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  allSelected ? 'Zrušit výběr' : 'Vybrat vše',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0x18FFFFFF)),
                  Expanded(
                    child: ListView.separated(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) {
                        final it = items[idx];
                        final key = keyOf(it);
                        final isSelected = selected.contains(key);
                        final thumbUrl =
                            isHistory ? it.bestBackdrop : it.bestPoster;
                        final subInfo = <String>[
                          if (it.mediaType == 'tv' &&
                              it.season != null &&
                              it.episode != null)
                            'S${it.season.toString().padLeft(2, '0')}E${it.episode.toString().padLeft(2, '0')}',
                          if (it.year.isNotEmpty) it.year,
                          if (isHistory && it.resumeDurationSec > 0)
                            '${((it.resumePositionSec / it.resumeDurationSec) * 100).clamp(0, 100).round()} % zhlédnuto',
                        ].join(' • ');

                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            AppHaptics.selection();
                            setModalState(() {
                              if (isSelected) {
                                selected.remove(key);
                              } else {
                                selected.add(key);
                              }
                            });
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFF232338)
                                  : const Color(0xFF141422),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFFFFD60A)
                                        .withValues(alpha: 0.75)
                                    : const Color(0x16FFFFFF),
                                width: isSelected ? 1.1 : 0.7,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? CupertinoIcons.checkmark_circle_fill
                                      : CupertinoIcons.circle,
                                  color: isSelected
                                      ? const Color(0xFFFFD60A)
                                      : const Color(0xFF6B6B7D),
                                  size: 22,
                                ),
                                const SizedBox(width: 12),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: SizedBox(
                                    width: isHistory ? 78 : 44,
                                    height: isHistory ? 44 : 62,
                                    child: thumbUrl.isNotEmpty
                                        ? CachedNetworkImage(
                                            imageUrl: thumbUrl,
                                            fit: BoxFit.cover,
                                            memCacheWidth: 200,
                                            errorWidget: (_, __, ___) =>
                                                Image.asset(
                                              'assets/fanart.jpg',
                                              fit: BoxFit.cover,
                                            ),
                                          )
                                        : Image.asset(
                                            'assets/fanart.jpg',
                                            fit: BoxFit.cover,
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        it.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (subInfo.isNotEmpty) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          subInfo,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Color(0xFF8E8E9E),
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      10,
                      16,
                      bottomPad > 0 ? 10 : 16,
                    ),
                    decoration: const BoxDecoration(
                      color: Color(0xFF0E0E1D),
                      border: Border(
                        top: BorderSide(color: Color(0x18FFFFFF), width: 0.6),
                      ),
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: CupertinoButton(
                        padding: EdgeInsets.zero,
                        borderRadius: BorderRadius.circular(14),
                        color: selected.isEmpty
                            ? const Color(0xFF1E1E2E)
                            : const Color(0xFFFF453A),
                        onPressed: selected.isEmpty
                            ? null
                            : () async {
                                AppHaptics.medium();
                                final toDelete = Set<String>.from(selected);
                                Navigator.of(ctx).pop();
                                await onConfirmDelete(toDelete);
                                if (context.mounted) {
                                  NetflixTheme.showIosToast(
                                    context,
                                    'Smazáno ${toDelete.length} položek',
                                  );
                                }
                              },
                        child: Text(
                          selected.isEmpty
                              ? 'Vyberte položky'
                              : 'Smazat vybrané (${selected.length})',
                          style: TextStyle(
                            color: selected.isEmpty
                                ? Colors.white38
                                : Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final activeProf = appState.activeProfile;
    final mq = MediaQuery.of(context);
    final topPad = mq.padding.top;
    final bottomPad = mq.padding.bottom;
    final headerHeight = topPad + 64.0;

    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFF000000),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: SizedBox(height: headerHeight + 8),
                ),

                // 1. Rozkoukané (16:9 karty s červeným progress barem + výběrové mazání)
                SliverToBoxAdapter(
                  child: _sectionBlock(
                    context,
                    scopeKey: 'mn_hist_${activeProf.id}',
                    title: 'Rozkoukané (${appState.history.length})',
                    items: appState.history,
                    emptyText:
                        'Tento profil zatím nemá žádné rozkoukané tituly.',
                    portrait: false,
                    showProgress: true,
                    trailingAction: appState.history.isNotEmpty
                        ? GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _openSelectiveDeleteSheet(
                              context,
                              title: 'Rozkoukané',
                              items: appState.history,
                              isHistory: true,
                              onConfirmDelete: appState.removeHistoryKeys,
                            ),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                'Vymazat',
                                style: TextStyle(
                                  color: Color(0xFF8E8E9E),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ),
                          )
                        : null,
                    onCardTap: (it, _) => showStreamPickerSheet(
                      context,
                      PlayContext.fromMediaItem(it),
                    ),
                  ),
                ),

                // 2. Můj seznam / Chci vidět (2:3 plakáty + výběrové mazání)
                SliverToBoxAdapter(
                  child: _sectionBlock(
                    context,
                    scopeKey: 'mn_wl_${activeProf.id}',
                    title:
                        'Můj seznam / Chci vidět (${appState.watchlist.length})',
                    items: appState.watchlist,
                    emptyText:
                        'Seznam Chci vidět je prázdný. Přidejte titul tlačítkem + Můj seznam.',
                    trailingAction: appState.watchlist.isNotEmpty
                        ? GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _openSelectiveDeleteSheet(
                              context,
                              title: 'Můj seznam / Chci vidět',
                              items: appState.watchlist,
                              isHistory: false,
                              onConfirmDelete: appState.removeWatchlistKeys,
                            ),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                'Vymazat',
                                style: TextStyle(
                                  color: Color(0xFF8E8E9E),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ),
                          )
                        : null,
                    onCardTap: (it, heroTag) => showTitleDetailModal(
                      context,
                      it.mediaType,
                      it.id,
                      fallback: it,
                      heroTag: heroTag,
                    ),
                  ),
                ),

                SliverToBoxAdapter(
                  child: SizedBox(
                    height:
                        ((bottomPad > 0.0 ? bottomPad : 12.0) + 92.0).toDouble(),
                  ),
                ),
              ],
            ),
          ),
          // Horní fade pod hlavičkou
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Container(
                height: headerHeight + 14.0,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFF000000),
                      Color(0xEE000000),
                      Color(0x00000000),
                    ],
                    stops: [0.0, 0.62, 1.0],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, topPad + 12.0, 16, 10),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Můj profil',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      color: Color(0xFFFFFFFF),
                      decoration: TextDecoration.none,
                    ),
                  ),
                  ProfileHeaderActions(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionBlock(
    BuildContext context, {
    required String scopeKey,
    required String title,
    required List<MediaItem> items,
    required String emptyText,
    required void Function(MediaItem item, String heroTag) onCardTap,
    bool portrait = true,
    bool showProgress = false,
    Widget? trailingAction,
  }) {
    final cardWidth = portrait ? 114.0 : 216.0;
    final listHeight = portrait ? 171.0 : 122.0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: Color(0xFFFFFFFF),
                    decoration: TextDecoration.none,
                  ),
                ),
                if (trailingAction != null) trailingAction,
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF141418),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0x14FFFFFF),
                    width: 0.5,
                  ),
                ),
                child: Text(
                  emptyText,
                  style: const TextStyle(
                    color: Color(0xFF8E8E93),
                    fontSize: 13.5,
                    height: 1.4,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            )
          else
            SizedBox(
              height: listHeight,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, idx) {
                  final it = items[idx];
                  final heroTag = '${scopeKey}_${idx}_${it.uniqueKey}';
                  return MediaCard(
                    item: it,
                    width: cardWidth,
                    portrait: portrait,
                    showProgress: showProgress,
                    heroTag: heroTag,
                    onTap: () => onCardTap(it, heroTag),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}