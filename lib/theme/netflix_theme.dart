import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class NetflixTheme {
  static const Color bgBlack = Color(0xFF000000);
  static const Color bgDeep = Color(0xFF0A0A0C);
  static const Color bgSurface = Color(0xFF131317);
  static const Color bgElevated = Color(0xFF16161A);
  static const Color bgCard = Color(0xFF16161A);
  static const Color netflixRed = Color(0xFFE50914);
  static const Color iosGreen = Color(0xFF30D158);
  static const Color iosBlue = Color(0xFF0A84FF);
  static const Color iosAmber = Color(0xFFFFD60A);
  static const Color matchGreen = Color(0xFF30D158);
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFB8B8C4);
  static const Color textMuted = Color(0xFF747482);
  static const Color borderSubtle = Color(0x14FFFFFF);

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      platform: TargetPlatform.iOS,
      scaffoldBackgroundColor: bgBlack,
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      cupertinoOverrideTheme: const CupertinoThemeData(
        brightness: Brightness.dark,
        primaryColor: netflixRed,
        scaffoldBackgroundColor: bgBlack,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        },
      ),
      colorScheme: const ColorScheme.dark(
        primary: netflixRed,
        secondary: Colors.white,
        surface: bgDeep,
        onPrimary: Colors.white,
        onSurface: Colors.white,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: bgDeep,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: borderSubtle,
        thickness: 0.5,
        space: 1,
      ),
      dividerColor: borderSubtle,
    );
  }

  static void showIosToast(
    BuildContext context,
    String message, {
    bool isError = false,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => _IosToastOverlay(
        message: message,
        isError: isError,
        onDone: () {
          if (entry.mounted) entry.remove();
        },
      ),
    );
    overlay.insert(entry);
  }

  static Color badgeBackground(String tag) {
    switch (tag) {
      case 'CZ':
      case 'CZ dabing':
        return const Color(0xE614532D);
      case 'CZ+Tit':
        return const Color(0xE6365314);
      case 'SK':
        return const Color(0xE6164E63);
      case 'SK+Tit':
      case 'EN+Tit':
      case 'CZ titulky':
        return const Color(0xE6713F12);
      case 'VOD':
        return const Color(0xE60D3B26);
      case 'KINORIP':
      case 'PRE_VOD':
        return const Color(0x33E50914);
      default:
        return const Color(0xE626262E);
    }
  }

  static Color badgeTextColor(String tag) {
    switch (tag) {
      case 'CZ':
      case 'CZ dabing':
        return const Color(0xFF86EFAC);
      case 'CZ+Tit':
        return const Color(0xFFD9F99D);
      case 'SK':
        return const Color(0xFFA5F3FC);
      case 'SK+Tit':
      case 'EN+Tit':
      case 'CZ titulky':
        return const Color(0xFFFEF08A);
      case 'VOD':
        return const Color(0xFF6EE7B7);
      case 'KINORIP':
      case 'PRE_VOD':
        return const Color(0xFFFF6B72);
      default:
        return const Color(0xFFE4E4E7);
    }
  }
}

class _IosToastOverlay extends StatefulWidget {
  final String message;
  final bool isError;
  final VoidCallback onDone;

  const _IosToastOverlay({
    required this.message,
    required this.isError,
    required this.onDone,
  });

  @override
  State<_IosToastOverlay> createState() => _IosToastOverlayState();
}

class _IosToastOverlayState extends State<_IosToastOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );

  @override
  void initState() {
    super.initState();
    _ctrl.forward();
    Future.delayed(const Duration(milliseconds: 2300), () async {
      if (!mounted) return;
      await _ctrl.reverse();
      widget.onDone();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    return Positioned(
      top: topPad + 12,
      left: 20,
      right: 20,
      child: IgnorePointer(
        child: FadeTransition(
          opacity: CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic),
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, -0.25),
              end: Offset.zero,
            ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic)),
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                decoration: BoxDecoration(
                  color: widget.isError
                      ? const Color(0xF02B0B10)
                      : const Color(0xF01C1C22),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: widget.isError
                        ? NetflixTheme.netflixRed.withValues(alpha: 0.55)
                        : Colors.white.withValues(alpha: 0.14),
                    width: 0.8,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.5),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.isError
                          ? CupertinoIcons.exclamationmark_circle_fill
                          : CupertinoIcons.checkmark_circle_fill,
                      color: widget.isError
                          ? NetflixTheme.netflixRed
                          : NetflixTheme.iosGreen,
                      size: 18,
                    ),
                    const SizedBox(width: 9),
                    Flexible(
                      child: Text(
                        widget.message,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}