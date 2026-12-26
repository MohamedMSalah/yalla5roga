import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/member_display_name.dart';
import 'package:yalla_5roga/core/widgets/app_badge.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
import 'package:yalla_5roga/core/widgets/phone_text_field.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_invitee_lookup.dart';

class GroupInviteePicker extends StatelessWidget {
  const GroupInviteePicker({
    super.key,
    required this.phoneController,
    required this.phones,
    required this.isCreating,
    required this.onPickContacts,
    required this.onAddPhone,
    required this.onRemovePhone,
    required this.callingCode,
    required this.onCallingCodeChanged,
    this.lookupResults = const {},
    this.isLookingUp = false,
    this.lookupError,
  });

  final TextEditingController phoneController;
  final List<String> phones;
  final bool isCreating;
  final VoidCallback onPickContacts, onAddPhone;
  final ValueChanged<String> onRemovePhone;
  final String callingCode;
  final ValueChanged<String> onCallingCodeChanged;
  final Map<String, GroupInviteeLookupItem> lookupResults;
  final bool isLookingUp;
  final String? lookupError;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final registeredCount = phones
        .where((p) => lookupResults[p]?.registered == true)
        .length;
    final unregisteredCount = phones
        .where((p) => lookupResults[p]?.registered == false)
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.invitePeople,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: Responsive.fontSm,
            color: palette.textSecondary,
          ),
        ),
        Responsive.spaceSm.gapH,
        CustomButton(
          label: l10n.selectFromContacts,
          icon: Icons.contacts_outlined,
          size: AppButtonSize.medium,
          variant: AppButtonVariant.outlined,
          onPressed: isCreating ? null : onPickContacts,
        ),
        Responsive.spaceMd.gapH,
        Text(
          l10n.addByPhone,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: Responsive.fontSm,
            color: palette.textSecondary,
          ),
        ),
        Responsive.spaceSm.gapH,
        PhoneTextField(
          controller: phoneController,
          validate: false,
          allowInternational: true,
          callingCode: callingCode,
          onCallingCodeChanged: onCallingCodeChanged,
        ),
        Responsive.spaceSm.gapH,
        CustomButton(
          label: l10n.addPhone,
          icon: Icons.person_add_alt_1_outlined,
          size: AppButtonSize.medium,
          variant: AppButtonVariant.outlined,
          onPressed: isCreating ? null : onAddPhone,
        ),
        if (phones.isNotEmpty) ...[
          Responsive.spaceMd.gapH,
          AppCard(
            radius: 14,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.group_outlined,
                      size: 18,
                      color: palette.brandStrong,
                    ),
                    8.gapW,
                    Expanded(
                      child: Text(
                        l10n.inviteeSummaryTitle(phones.length),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (isLookingUp)
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
                if (lookupResults.isNotEmpty || !isLookingUp) ...[
                  Responsive.spaceXs.gapH,
                  if (registeredCount > 0)
                    Text(
                      l10n.inviteeSummaryRegistered(registeredCount),
                      style: TextStyle(
                        color: palette.brandStrong,
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  if (unregisteredCount > 0)
                    Text(
                      l10n.inviteeSummaryUnregistered(unregisteredCount),
                      style: TextStyle(
                        color: palette.warning,
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
                if (lookupError != null) ...[
                  Responsive.spaceXs.gapH,
                  Text(
                    l10n.inviteeLookupFailed,
                    style: TextStyle(color: palette.textMuted, fontSize: 10.sp),
                  ),
                ],
              ],
            ),
          ),
          Responsive.spaceSm.gapH,
          for (final phone in phones) ...[
            _InviteeVerificationRow(
              phone: phone,
              status: lookupResults[phone],
              loading: isLookingUp && !lookupResults.containsKey(phone),
              disabled: isCreating,
              onRemove: () => onRemovePhone(phone),
            ),
            Responsive.spaceXs.gapH,
          ],
        ],
        Responsive.spaceXs.gapH,
        Text(
          l10n.groupWhatsAppConsent,
          style: TextStyle(color: palette.textMuted, fontSize: 11.sp),
        ),
      ],
    );
  }
}

class _InviteeVerificationRow extends StatelessWidget {
  const _InviteeVerificationRow({
    required this.phone,
    required this.status,
    required this.loading,
    required this.disabled,
    required this.onRemove,
  });

  final String phone;
  final GroupInviteeLookupItem? status;
  final bool loading;
  final bool disabled;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final resolvedName = MemberDisplayName.resolvePhone(phone);
    final isRegistered = status?.registered;

    return AppCard(
      radius: 12,
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: isRegistered == true
                ? palette.brandSoft
                : palette.surfaceMuted,
            child: Icon(
              isRegistered == true
                  ? Icons.verified_user_outlined
                  : Icons.person_outline,
              size: 18,
              color: isRegistered == true
                  ? palette.brandStrong
                  : palette.textSecondary,
            ),
          ),
          10.gapW,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.digits(resolvedName),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: Responsive.fontSm,
                  ),
                ),
                if (resolvedName != phone)
                  Text(
                    l10n.digits(phone),
                    style: TextStyle(color: palette.textMuted, fontSize: 10.sp),
                  ),
                Responsive.spaceXs.gapH,
                if (loading)
                  AppBadge(
                    label: l10n.checkingRegistration,
                    color: palette.surfaceMuted,
                    textColor: palette.textMuted,
                  )
                else if (isRegistered == true)
                  AppBadge(
                    label: l10n.registeredOnYalla,
                    color: palette.brandSoft,
                    textColor: palette.brandStrong,
                  )
                else if (isRegistered == false)
                  AppBadge(
                    label: l10n.notRegisteredOnYalla,
                    color: palette.warningSoft,
                    textColor: palette.warning,
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: l10n.removeMember,
            onPressed: disabled ? null : onRemove,
            icon: Icon(Icons.close, color: palette.textMuted, size: 18),
          ),
        ],
      ),
    );
  }
}
