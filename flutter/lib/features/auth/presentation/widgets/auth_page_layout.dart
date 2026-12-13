import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import 'auth_background.dart';
import 'auth_header.dart';

class AuthPageLayout extends StatefulWidget {
  const AuthPageLayout({
    super.key,
    required this.isLogin,
    required this.title,
    required this.subtitle,
    required this.form,
    required this.footer,
  });

  final bool isLogin;
  final String title;
  final String subtitle;
  final Widget form;
  final Widget footer;

  @override
  State<AuthPageLayout> createState() => _AuthPageLayoutState();
}

class _AuthPageLayoutState extends State<AuthPageLayout>
    with SingleTickerProviderStateMixin {
  final _scroll = ScrollController();
  late final _entrance = AnimationController(
    vsync: this,
    duration: AppMotion.emphasis,
  );
  late final _fade = _entrance.drive(CurveTween(curve: AppMotion.enter));
  bool? _reducedMotion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = AppMotion.reduce(context);
    if (_reducedMotion == reduced) return;
    final firstBuild = _reducedMotion == null;
    _reducedMotion = reduced;
    if (reduced) {
      _entrance.value = 1;
    } else if (firstBuild) {
      _entrance.forward();
    }
  }

  @override
  void didUpdateWidget(AuthPageLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isLogin == oldWidget.isLogin) return;
    if (_reducedMotion == false) _entrance.forward(from: 0);
    if (!_scroll.hasClients || _scroll.offset == 0) return;
    if (_reducedMotion == true) {
      _scroll.jumpTo(0);
    } else {
      _scroll.animateTo(
        0,
        duration: AppMotion.standard,
        curve: AppMotion.enter,
      );
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarDividerColor: Colors.transparent,
            systemNavigationBarContrastEnforced: false,
            systemNavigationBarIconBrightness: isDark
                ? Brightness.light
                : Brightness.dark,
          ),
      child: Scaffold(
        backgroundColor: palette.background,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final padding = MediaQuery.paddingOf(context);
            final windowHeight = constraints.maxHeight + keyboardInset;
            final availableWidth = constraints.maxWidth - padding.horizontal;
            final designHeight = math.min(windowHeight, availableWidth * 2.25);
            final logoWidth = (availableWidth * .49).clamp(
              widget.isLogin ? 170.0 : 150.0,
              widget.isLogin ? 200.0 : 180.0,
            );
            final headerHeight = math.max(
              padding.top + (widget.isLogin ? 118 : 105),
              (designHeight * (widget.isLogin ? .285 : .249)).clamp(
                0.0,
                widget.isLogin ? 256.0 : 223.0,
              ),
            );
            final waveHeight = (availableWidth * .14).clamp(42.0, 60.0);
            final spaceAboveBottomInset = math.max(
              0.0,
              waveHeight - padding.bottom,
            );

            return SingleChildScrollView(
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: AuthBackground(
                        headerHeight: headerHeight,
                        waveHeight: waveHeight,
                      ),
                    ),
                    Column(
                      children: [
                        SizedBox(
                          width: double.infinity,
                          height: headerHeight,
                          child: SafeArea(
                            bottom: false,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                FadeTransition(
                                  opacity: _fade,
                                  child: AuthLogo(width: logoWidth),
                                ),
                                if (ModalRoute.of(context)?.canPop ?? false)
                                  const PositionedDirectional(
                                    top: 0,
                                    start: AppSpacing.sm,
                                    child: BackButton(),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        SafeArea(
                          top: false,
                          child: Padding(
                            padding: EdgeInsetsDirectional.fromSTEB(
                              AppSpacing.xl,
                              0,
                              AppSpacing.xl,
                              spaceAboveBottomInset,
                            ),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 460,
                                ),
                                child: AnimatedBuilder(
                                  animation: _fade,
                                  builder: (context, child) =>
                                      Transform.translate(
                                        offset: Offset(
                                          0,
                                          AppMotion.revealOffset *
                                              (1 - _fade.value),
                                        ),
                                        child: child,
                                      ),
                                  child: FadeTransition(
                                    opacity: _fade,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        AuthHeader(
                                          title: widget.title,
                                          subtitle: widget.subtitle,
                                        ),
                                        SizedBox(
                                          height: widget.isLogin
                                              ? (designHeight * .035).clamp(
                                                  20.0,
                                                  32.0,
                                                )
                                              : AppSpacing.sm,
                                        ),
                                        widget.form,
                                        SizedBox(
                                          height: widget.isLogin
                                              ? AppSpacing.compact
                                              : 0,
                                        ),
                                        widget.footer,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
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
