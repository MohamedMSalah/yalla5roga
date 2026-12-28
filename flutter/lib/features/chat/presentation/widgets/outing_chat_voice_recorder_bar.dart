import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

/// Active voice recording bar replacing the text input inside OutingChatComposer.
class OutingChatVoiceRecorderBar extends StatelessWidget {
  const OutingChatVoiceRecorderBar({
    super.key,
    required this.elapsed,
    required this.levels,
    required this.onCancel,
    required this.onSend,
    this.busy = false,
  });

  final Duration elapsed;
  final List<int> levels;
  final VoidCallback onCancel;
  final VoidCallback onSend;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final bars = levels.isEmpty
        ? const [18, 28, 42, 26, 56, 36, 22, 48, 34, 62, 30, 20]
        : levels.length > 24
        ? levels.sublist(levels.length - 24)
        : levels;

    return Row(
      key: const ValueKey('voice_recorder_bar'),
      children: [
        IconButton(
          key: const ValueKey('voice_cancel_button'),
          tooltip: l10n.cancelVoiceRecording,
          style: IconButton.styleFrom(
            minimumSize: const Size.square(AppSizes.touchTarget),
            backgroundColor: palette.dangerSoft,
            foregroundColor: palette.danger,
            shape: const CircleBorder(),
          ),
          onPressed: busy ? null : onCancel,
          icon: const Icon(Icons.delete_outline_rounded, size: 22),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: palette.inputFill,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: AppColors.sunsetCoral.withValues(alpha: 0.72),
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                const _PulsingRecordDot(),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  l10n.formatAudioDuration(elapsed),
                  style: context.texts.labelLarge?.copyWith(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: AppSpacing.compact),
                Expanded(
                  child: SizedBox(
                    height: 24,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        for (final level in bars)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 1.5,
                            ),
                            child: SizedBox(
                              width: 3,
                              height: (24 * (level / 100)).clamp(4.0, 24.0),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: AppColors.sunsetCoral,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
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
        const SizedBox(width: AppSpacing.sm),
        DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: AppPalette.actionGradient,
            boxShadow: AppShadows.glow(AppColors.vividMagenta, alpha: 0.35),
          ),
          child: IconButton(
            key: const ValueKey('voice_send_button'),
            tooltip: l10n.stopAndSendVoice,
            style: IconButton.styleFrom(
              minimumSize: const Size.square(AppSizes.touchTarget),
              foregroundColor: Colors.white,
              backgroundColor: Colors.transparent,
              shape: const CircleBorder(),
            ),
            onPressed: busy ? null : onSend,
            icon: busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Icon(
                    Icons.send_rounded,
                    textDirection: Directionality.of(context),
                  ),
          ),
        ),
      ],
    );
  }
}

class _PulsingRecordDot extends StatelessWidget {
  const _PulsingRecordDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.sunsetCoral,
        boxShadow: AppShadows.glow(AppColors.sunsetCoral, alpha: 0.65),
      ),
    );
  }
}
