import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/media/media_upload_service.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/chat/data/services/chat_voice_player.dart';
import 'package:yalla_5roga/features/chat/domain/entities/chat_message.dart';

/// Playable WhatsApp-style voice note bubble with interactive waveform seeking.
class OutingChatVoiceBubble extends StatelessWidget {
  const OutingChatVoiceBubble({
    super.key,
    required this.message,
    required this.mine,
    required this.foreground,
    this.player,
    this.uploadProgress,
  });

  final ChatMessage message;
  final bool mine;
  final Color foreground;
  final ChatVoicePlayer? player;
  final MediaUploadProgress? uploadProgress;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final listenable = player?.state;
    if (listenable == null) {
      return _buildContent(context, l10n, const VoicePlaybackState());
    }
    return ValueListenableBuilder<VoicePlaybackState>(
      valueListenable: listenable,
      builder: (context, playback, _) => _buildContent(context, l10n, playback),
    );
  }

  Widget _buildContent(
    BuildContext context,
    dynamic l10n,
    VoicePlaybackState playback,
  ) {
    final active = playback.isActiveFor(message.id);
    final hasError = playback.hasErrorFor(message.id);
    final isPlaying = active && playback.isPlaying;
    final isLoading = active && playback.isLoading;
    final upload = uploadProgress;
    final totalMs = active && playback.duration.inMilliseconds > 0
        ? playback.duration.inMilliseconds
        : (message.audioDurationMs ?? 0);
    final posMs = active ? playback.position.inMilliseconds : 0;
    final progress = totalMs > 0 ? (posMs / totalMs).clamp(0.0, 1.0) : 0.0;
    final bars = message.audioWaveform.isNotEmpty
        ? message.audioWaveform.take(32).toList()
        : const <int>[];
    final displayDuration = Duration(
      milliseconds: active && posMs > 0 ? posMs : totalMs,
    );
    final palette = context.palette;
    final activeBarColor = mine ? Colors.white : AppColors.vividViolet;
    final inactiveBarColor = mine
        ? Colors.white.withValues(alpha: 0.36)
        : palette.textMuted.withValues(alpha: 0.45);
    final playBg = mine
        ? Colors.white.withValues(alpha: 0.22)
        : palette.brandSoft;
    final statusLabel = upload != null
        ? (upload.stage == MediaUploadStage.verifying
              ? l10n.voiceVerifyingStatus as String
              : upload.fraction != null
              ? '${l10n.voiceUploadingStatus as String} ${(upload.fraction! * 100).round()}%'
              : l10n.voiceUploadingStatus as String)
        : hasError
        ? (playback.error == VoicePlaybackError.unavailable
              ? l10n.voiceAudioUnavailable as String
              : l10n.voicePlaybackFailed as String)
        : null;

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 210, maxWidth: 270),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            label: isPlaying
                ? l10n.pauseVoiceMessage as String
                : l10n.playVoiceMessage as String,
            child: InkWell(
              key: ValueKey('voice_play_${message.id}'),
              borderRadius: BorderRadius.circular(AppRadii.pill),
              onTap: player == null
                  ? null
                  : () => player!.toggle(
                      messageId: message.id,
                      audioUrl: message.audioUrl,
                      localPath: message.localAudioPath,
                      fallbackDurationMs: message.audioDurationMs,
                    ),
              child: Container(
                width: AppSizes.touchTarget,
                height: AppSizes.touchTarget,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: playBg,
                  border: Border.all(
                    color: mine
                        ? Colors.white.withValues(alpha: 0.28)
                        : palette.brandSoftBorder,
                  ),
                ),
                child: isLoading || upload != null
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          value: upload?.stage == MediaUploadStage.uploading
                              ? upload?.fraction
                              : null,
                          color: foreground,
                        ),
                      )
                    : Icon(
                        hasError
                            ? Icons.refresh_rounded
                            : isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 28,
                        color: mine ? Colors.white : palette.brandStrong,
                      ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (details) {
                      if (player == null || totalMs <= 0) return;
                      final width = constraints.maxWidth;
                      if (width <= 0) return;
                      final rtl =
                          Directionality.of(context) == TextDirection.rtl;
                      final rawRatio = details.localPosition.dx / width;
                      final ratio = (rtl ? 1 - rawRatio : rawRatio).clamp(
                        0.0,
                        1.0,
                      );
                      player!.seek(
                        message.id,
                        Duration(milliseconds: (totalMs * ratio).round()),
                      );
                    },
                    child: SizedBox(
                      height: 30,
                      child: bars.isEmpty
                          ? Center(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  minHeight: 4,
                                  value: progress,
                                  backgroundColor: inactiveBarColor,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    activeBarColor,
                                  ),
                                ),
                              ),
                            )
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                for (var i = 0; i < bars.length; i++)
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 1,
                                      ),
                                      child: FractionallySizedBox(
                                        heightFactor: (bars[i] / 100).clamp(
                                          0.18,
                                          1.0,
                                        ),
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            color:
                                                progress > 0 &&
                                                    (i / bars.length) <=
                                                        progress
                                                ? activeBarColor
                                                : inactiveBarColor,
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(
                      Icons.mic_rounded,
                      size: 13,
                      color: mine
                          ? Colors.white.withValues(alpha: 0.85)
                          : palette.brandStrong,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      l10n.formatAudioDuration(displayDuration) as String,
                      style: context.texts.labelSmall?.copyWith(
                        color: mine
                            ? Colors.white.withValues(alpha: 0.90)
                            : palette.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (statusLabel != null) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          statusLabel,
                          key: ValueKey('voice_status_${message.id}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.texts.labelSmall?.copyWith(
                            color: hasError
                                ? (mine ? Colors.white : palette.danger)
                                : (mine
                                      ? Colors.white.withValues(alpha: 0.90)
                                      : palette.brandStrong),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
