import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/constants/asset_constants.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/core/widgets/app_step_progress.dart';
import 'package:yalla_5roga/core/widgets/language_choice.dart';
import 'package:yalla_5roga/features/auth/presentation/pages/auth_page.dart';

import '../providers/onboarding_provider.dart';
import 'onboarding_content.dart';

class OnboardingFlow extends StatefulWidget {
  const OnboardingFlow({super.key});

  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> {
  final _pages = PageController();

  Future<void> _complete({required bool login}) async {
    final onboarding = context.read<OnboardingProvider>();
    if (onboarding.busy) return;
    final ok = await onboarding.complete();
    if (!mounted) return;
    if (ok) {
      Get.offAll(() => AuthPage(initialLogin: login));
    } else {
      AppSnackBar.showError(context.l10n.unexpectedError);
    }
  }

  void _next(int step) {
    if (!_pages.hasClients) return;
    final duration = AppMotion.of(context, AppMotion.emphasis);
    if (duration == Duration.zero) {
      _pages.jumpToPage(step + 1);
    } else {
      unawaited(
        _pages.animateToPage(
          step + 1,
          duration: duration,
          curve: AppMotion.enter,
        ),
      );
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final onboarding = context.watch<OnboardingProvider>();
    final current = onboarding.step;
    final last = current == OnboardingSlide.values.length - 1;
    final direction = Directionality.of(context);
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.85, -0.85),
            radius: 1.25,
            colors: [context.palette.brandSoft, context.palette.background],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 10, 24, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppStepProgress(
                      step: current,
                      total: OnboardingSlide.values.length,
                      label:
                          '${l.n(current + 1)} / ${l.n(OnboardingSlide.values.length)}',
                      showLabel: false,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(13),
                          child: Image.asset(
                            AssetConstants.logo,
                            width: 42,
                            height: 42,
                            excludeFromSemantics: true,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            l.appName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const LanguageChoice(),
                      ],
                    ),
                    Expanded(
                      child: PageView.builder(
                        controller: _pages,
                        onPageChanged: onboarding.select,
                        itemCount: OnboardingSlide.values.length,
                        itemBuilder: (context, index) => OnboardingContent(
                          slide: OnboardingSlide.values[index],
                          active: index == current && !onboarding.busy,
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 108,
                      child: last
                          ? Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                FilledButton(
                                  onPressed: onboarding.busy
                                      ? null
                                      : () => _complete(login: false),
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(48, 50),
                                  ),
                                  child: Text(l.onboardingCreateAccount),
                                ),
                                TextButton(
                                  onPressed: onboarding.busy
                                      ? null
                                      : () => _complete(login: true),
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                  ),
                                  child: Text(l.onboardingSignIn),
                                ),
                              ],
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                TextButton(
                                  onPressed: onboarding.busy
                                      ? null
                                      : () => _complete(login: true),
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                  ),
                                  child: Text(l.onboardingSkip),
                                ),
                                FilledButton(
                                  onPressed: onboarding.busy
                                      ? null
                                      : () => _next(current),
                                  style: FilledButton.styleFrom(
                                    shape: const CircleBorder(),
                                    minimumSize: const Size.square(60),
                                    padding: EdgeInsets.zero,
                                  ),
                                  child: Tooltip(
                                    message: l.onboardingNext,
                                    child: Icon(
                                      direction == TextDirection.rtl
                                          ? Icons.arrow_back_rounded
                                          : Icons.arrow_forward_rounded,
                                    ),
                                  ),
                                ),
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
    );
  }
}
