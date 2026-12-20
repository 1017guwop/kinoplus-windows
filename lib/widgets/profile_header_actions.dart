import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../screens/settings_screen.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';
import 'liquid_glass.dart';

/// Znovupoužitelný widget pro pravý horní roh na všech 4 hlavních záložkách
/// + moderní černý přepínač profilů sladěný s logem KINO+.
class ProfileHeaderActions extends StatelessWidget {
  const ProfileHeaderActions({super.key});

  static const List<List<Color>> _avatarGradients = [
    [Color(0xFFFF7A00), Color(0xFFFF2D78)],
    [Color(0xFF0A84FF), Color(0xFF003B99)],
    [Color(0xFF1D976C), Color(0xFF0D4D37)],
    [Color(0xFFFF9F0A), Color(0xFFE50914)],
    [Color(0xFF8E2DE2), Color(0xFFFF2D78)],
    [Color(0xFF1A2A6C), Color(0xFF0A0F2C)],
  ];

  static List<Color> gradientForIndex(int idx) =>
      _avatarGradients[idx.abs() % _avatarGradients.length];

  static String extractInitials(String rawName) {
    final parts = rawName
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

  static Widget buildAvatarWidget({
    required UserProfile profile,
    double size = 38,
    double fontSize = 14,
    double borderRadius = 16,
    bool showActiveBorder = false,
  }) {
    final hasPhoto = profile.avatarPath != null &&
        profile.avatarPath!.isNotEmpty &&
        File(profile.avatarPath!).existsSync();

    final colors = gradientForIndex(profile.colorIndex);
    final initials = extractInitials(profile.name);

    final Widget inner = hasPhoto
        ? Image.file(
            File(profile.avatarPath!),
            width: size,
            height: size,
            fit: BoxFit.cover,
          )
        : Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(borderRadius),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              initials,
              style: TextStyle(
                color: Colors.white,
                fontSize: fontSize,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                decoration: TextDecoration.none,
              ),
            ),
          );

    if (showActiveBorder) {
      return Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(2.2),
        decoration: BoxDecoration(
          gradient: KinoLogoStyle.diagonalGradient,
          borderRadius: BorderRadius.circular(borderRadius),
          boxShadow: [
            BoxShadow(
              color: KinoLogoStyle.coral.withValues(alpha: 0.32),
              blurRadius: 14,
              spreadRadius: 0.5,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(
            (borderRadius - 2.2).clamp(4.0, 999.0),
          ),
          child: inner,
        ),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: const Color(0x22FFFFFF),
          width: 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: inner,
    );
  }

  static Future<void> promptPinAndSwitch(
    BuildContext context,
    AppState appState,
    UserProfile profile,
  ) async {
    if (!profile.hasPin) {
      AppHaptics.selection();
      await appState.switchProfile(profile.id);
      return;
    }
    final pinCtrl = TextEditingController();
    await showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text('PIN pro ${profile.name}'),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: CupertinoTextField(
            controller: pinCtrl,
            autofocus: true,
            obscureText: true,
            maxLength: 6,
            keyboardType: TextInputType.number,
            placeholder: 'Zadejte PIN',
            placeholderStyle: const TextStyle(color: Color(0xFF8E8E93)),
            style: const TextStyle(color: Colors.white, letterSpacing: 4),
            textAlign: TextAlign.center,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1A20),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Zrušit'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () async {
              final entered = pinCtrl.text.trim();
              Navigator.of(ctx).pop();
              if (entered == profile.pin) {
                AppHaptics.selection();
                await appState.switchProfile(profile.id);
              } else if (context.mounted) {
                AppHaptics.medium();
                NetflixTheme.showIosToast(
                  context,
                  'Nesprávný PIN profilu',
                  isError: true,
                );
              }
            },
            child: const Text('Potvrdit'),
          ),
        ],
      ),
    );
    pinCtrl.dispose();
  }

  static void showSwitchProfilesSheet(BuildContext context) {
    AppHaptics.light();
    final appState = AppStateScope.of(context);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0A0A0D),
      barrierColor: Colors.black.withValues(alpha: 0.70),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const Text(
                'Kdo se dívá?',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Každý profil má vlastní Rozkoukané, seznam i Trakt.tv.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFF8E8E93),
                  fontSize: 12.5,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(height: 22),
              Wrap(
                spacing: 16,
                runSpacing: 16,
                alignment: WrapAlignment.center,
                children: [
                  for (final p in appState.profiles)
                    LiquidGlassPressable(
                      pressedScale: 0.94,
                      onTap: () {
                        Navigator.of(ctx).pop();
                        if (p.id != appState.activeProfile.id) {
                          promptPinAndSwitch(context, appState, p);
                        }
                      },
                      haptic: false,
                      child: SizedBox(
                        width: 78,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                buildAvatarWidget(
                                  profile: p,
                                  size: 72,
                                  fontSize: 24,
                                  borderRadius: 16,
                                  showActiveBorder:
                                      p.id == appState.activeProfile.id,
                                ),
                                if (p.hasPin)
                                  Positioned(
                                    right: -3,
                                    bottom: -3,
                                    child: Container(
                                      width: 22,
                                      height: 22,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF1A1A20),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: const Color(0x33FFFFFF),
                                          width: 0.8,
                                        ),
                                      ),
                                      child: const Icon(
                                        CupertinoIcons.lock,
                                        color: Colors.white,
                                        size: 11,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: p.id == appState.activeProfile.id
                                    ? Colors.white
                                    : const Color(0xFF8E8E93),
                                fontSize: 13,
                                fontWeight: p.id == appState.activeProfile.id
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  LiquidGlassPressable(
                    pressedScale: 0.94,
                    onTap: () {
                      Navigator.of(ctx).pop();
                      Navigator.of(context).push(
                        CupertinoPageRoute<void>(
                          builder: (_) => const NewProfileScreen(),
                        ),
                      );
                    },
                    haptic: false,
                    child: SizedBox(
                      width: 78,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              color: const Color(0xFF15151A),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0x1FFFFFFF),
                                width: 0.8,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              CupertinoIcons.plus,
                              color: Color(0xFFB5B5BD),
                              size: 26,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Přidat profil',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFF8E8E93),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              LiquidGlassPressable(
                pressedScale: 0.97,
                onTap: () {
                  Navigator.of(ctx).pop();
                  Navigator.of(context).push(
                    CupertinoPageRoute<void>(
                      builder: (_) =>
                          const SettingsScreen(initialManageMode: true),
                    ),
                  );
                },
                haptic: false,
                child: Container(
                  height: 50,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    gradient: KinoLogoStyle.gradient,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'Spravovat profily',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Future<void> showManageProfilesModal(BuildContext context) async {
    AppHaptics.light();
    await Navigator.of(context).push(
      CupertinoPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const SettingsScreen(initialManageMode: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        LiquidGlassIconButton(
          icon: CupertinoIcons.person_fill,
          size: 38,
          iconSize: 18,
          onTap: () => showSwitchProfilesSheet(context),
        ),
        const SizedBox(width: 10),
        LiquidGlassIconButton(
          icon: CupertinoIcons.gear_alt_fill,
          size: 38,
          iconSize: 18,
          onTap: () {
            Navigator.of(context).push(
              CupertinoPageRoute<void>(
                builder: (_) => const SettingsScreen(),
              ),
            );
          },
        ),
      ],
    );
  }
}