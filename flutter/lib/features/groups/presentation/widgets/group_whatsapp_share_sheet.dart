import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:yalla_5roga/core/utils/app_launcher.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/member_display_name.dart';
import 'package:yalla_5roga/core/widgets/app_bottom_sheet.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
import 'package:yalla_5roga/features/groups/domain/entities/create_group_result.dart';
import 'package:yalla_5roga/features/groups/domain/services/group_invite_message_builder.dart';

class GroupWhatsAppShareSheet extends StatelessWidget {
  const GroupWhatsAppShareSheet({
    super.key,
    required this.groupName,
    required this.inviterName,
    required this.invitees,
    this.downloadUrl,
    this.onShareMultiple,
    this.onLaunchWhatsApp,
    this.onCopyMessage,
    this.onDone,
  });

  final String groupName;
  final String inviterName;
  final List<UnregisteredGroupInvitee> invitees;
  final String? downloadUrl;
  final Future<void> Function(String message)? onShareMultiple;
  final Future<bool> Function(Uri uri)? onLaunchWhatsApp;
  final Future<void> Function(String message)? onCopyMessage;
  final VoidCallback? onDone;

  static Future<void> show({
    required BuildContext context,
    required String groupName,
    required String inviterName,
    required List<UnregisteredGroupInvitee> invitees,
    String? downloadUrl,
  }) {
    if (invitees.isEmpty) return Future.value();
    return AppBottomSheet.show<void>(
      context: context,
      builder: (sheetContext) => GroupWhatsAppShareSheet(
        groupName: groupName,
        inviterName: inviterName,
        invitees: invitees,
        downloadUrl: downloadUrl,
        onDone: () => Navigator.of(sheetContext).pop(),
      ),
    );
  }

  Future<void> _copy(BuildContext context, String message) async {
    if (onCopyMessage != null) {
      await onCopyMessage!(message);
      return;
    }
    await Clipboard.setData(ClipboardData(text: message));
    if (context.mounted) AppSnackBar.show(context.l10n.invitationMessageCopied);
  }

  Future<void> _shareMultiple(BuildContext context, String message) async {
    if (onShareMultiple != null) {
      await onShareMultiple!(message);
      return;
    }
    try {
      await SharePlus.instance.share(
        ShareParams(text: message, title: groupName),
      );
    } catch (_) {
      if (context.mounted) {
        await _copy(context, message);
        if (context.mounted) {
          AppSnackBar.show(context.l10n.whatsappNotInstalledFallback);
        }
      }
    }
  }

  Future<void> _inviteOne(
    BuildContext context,
    UnregisteredGroupInvitee invitee,
    String message,
  ) async {
    final uri = GroupInviteMessageBuilder.buildWhatsAppUri(
      phone: invitee.phone,
      message: message,
    );
    if (uri == null) {
      await _copy(context, message);
      if (context.mounted) {
        AppSnackBar.show(context.l10n.whatsappNotInstalledFallback);
      }
      return;
    }
    var opened = false;
    try {
      if (onLaunchWhatsApp != null) {
        opened = await onLaunchWhatsApp!(uri);
      } else {
        await AppLauncher.openWhatsAppUrl(uri.toString());
        opened = true;
      }
    } catch (_) {
      opened = false;
    }
    if (!opened && context.mounted) {
      await _copy(context, message);
      if (context.mounted) {
        AppSnackBar.show(context.l10n.whatsappNotInstalledFallback);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final message = GroupInviteMessageBuilder.buildMessage(
      inviterName: inviterName,
      groupName: groupName,
      isArabic: isArabic,
      downloadUrl: downloadUrl,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.chat_outlined, color: palette.brandStrong),
            8.gapW,
            Expanded(
              child: Text(
                l10n.shareWhatsAppTitle,
                style: context.texts.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        Responsive.spaceXs.gapH,
        Text(
          l10n.shareWhatsAppSubtitle(invitees.length),
          style: TextStyle(color: palette.textSecondary, fontSize: 12.sp),
        ),
        Responsive.spaceMd.gapH,
        AppCard(
          radius: 14,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.shareWithMultipleHint,
                style: TextStyle(color: palette.textMuted, fontSize: 11.sp),
              ),
              Responsive.spaceSm.gapH,
              CustomButton(
                label: l10n.shareWithMultipleFriends,
                icon: Icons.share_outlined,
                size: AppButtonSize.medium,
                onPressed: () => _shareMultiple(context, message),
              ),
              Responsive.spaceXs.gapH,
              TextButton.icon(
                onPressed: () => _copy(context, message),
                icon: const Icon(Icons.copy_outlined, size: 16),
                label: Text(l10n.copyInvitationMessage),
              ),
            ],
          ),
        ),
        Responsive.spaceMd.gapH,
        Text(
          l10n.inviteIndividually,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: Responsive.fontSm,
            color: palette.textSecondary,
          ),
        ),
        Responsive.spaceXs.gapH,
        for (final invitee in invitees) ...[
          AppCard(
            radius: 12,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.digits(
                          invitee.displayName?.isNotEmpty == true
                              ? invitee.displayName!
                              : MemberDisplayName.resolvePhone(invitee.phone),
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        l10n.digits(invitee.phone),
                        style: TextStyle(
                          color: palette.textMuted,
                          fontSize: 11.sp,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _inviteOne(context, invitee, message),
                  icon: const Icon(Icons.send_outlined, size: 16),
                  label: Text(l10n.sendOnWhatsApp),
                ),
              ],
            ),
          ),
          Responsive.spaceXs.gapH,
        ],
        Responsive.spaceXs.gapH,
        Text(
          l10n.invitationsSavedOfflineNote,
          textAlign: TextAlign.center,
          style: TextStyle(color: palette.textMuted, fontSize: 10.sp),
        ),
        Responsive.spaceSm.gapH,
        CustomButton(
          label: l10n.doneGoToGroup,
          icon: Icons.check_circle_outline,
          variant: AppButtonVariant.outlined,
          size: AppButtonSize.medium,
          onPressed: onDone ?? () => Navigator.of(context).maybePop(),
        ),
      ],
    );
  }
}
