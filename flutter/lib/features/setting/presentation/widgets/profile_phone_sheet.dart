import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/phone_number_utils.dart';
import 'package:yalla_5roga/core/utils/validators.dart';
import 'package:yalla_5roga/core/widgets/app_alert.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/auth/presentation/widgets/whatsapp_verification.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/profile_edit_sheet.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/profile_text_sheet.dart';

import 'profile_phone_field.dart';

class ProfilePhoneSheet extends StatefulWidget {
  const ProfilePhoneSheet._({required this.phone, required this.canEdit});

  final String phone;
  final bool canEdit;

  static Future<void> open(
    BuildContext context, {
    required String phone,
    bool canEdit = false,
  }) async {
    final p = context.palette;
    final success = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        side: BorderSide(color: p.border, width: 1.25),
      ),
      clipBehavior: Clip.antiAlias,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => ProfilePhoneSheet._(phone: phone, canEdit: canEdit),
    );
    if (success == true && context.mounted) {
      await context.read<GroupsProvider>().refresh(forceRefresh: true);
      if (!context.mounted) return;
      await AppAlert.success(context, message: context.l10n.phoneVerified);
    }
  }

  @override
  State<ProfilePhoneSheet> createState() => _ProfilePhoneSheetState();
}

class _ProfilePhoneSheetState extends State<ProfilePhoneSheet> {
  final _phoneForm = GlobalKey<FormState>();
  late final _phone = TextEditingController(text: _initialPhone);
  String get _initialPhone {
    final digits = Validators.localPhoneDigits(widget.phone);
    if (digits.length != PhoneNumberUtils.egyptNationalLength) return digits;
    return '${digits.substring(0, 3)} ${digits.substring(3, 6)} ${digits.substring(6)}';
  }

  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  String get _number =>
      Validators.normalizePhone(widget.canEdit ? _phone.text : widget.phone);

  Future<void> _send() async {
    if (_busy || !(_phoneForm.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    final auth = context.read<AuthProvider>();
    final owner = auth.user?.id;
    final number = _number;
    final strings = context.l10n;
    if (widget.canEdit &&
        number ==
            PhoneNumberUtils.tryNormalizeEgyptian(
              auth.user?.phone ?? widget.phone,
            )) {
      AppSnackBar.show(strings.profilePhoneUnchanged);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      String? password;
      if (auth.hasPassword) {
        password = await ProfileEditSheet.show<String>(
          context,
          (_) => const ProfileTextSheet.password(),
        );
        if (!mounted || password == null || auth.user?.id != owner) return;
        if (!await auth.confirmPassword(password)) {
          _error = strings.profilePasswordCheckFailed;
          return;
        }
        if (!mounted || auth.user?.id != owner) return;
      }
      final proof = await verifyWhatsApp(
        context,
        number,
        'change',
        changePhone: widget.canEdit ? _phone.clear : null,
        password: password,
      );
      if (!mounted || proof == null || auth.user?.id != owner) return;
      final success = await auth.changePhoneNumber(
        phone: number,
        phoneProof: proof,
      );
      if (!mounted || auth.user?.id != owner) return;
      if (success) {
        Navigator.of(context).pop(true);
      } else {
        _error = strings.profilePhoneSaveFailed;
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return PopScope(
      canPop: !_busy,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.xl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color.alphaBlend(
                        p.brand.withValues(alpha: p.isDark ? 0.14 : 0.10),
                        p.surface,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: SvgPicture.string(
                        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 36" fill="none" stroke="black" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M14 27C8 23 3 14 3 7Q3 3 7 3L10 3Q12 3 13 7L14 10Q14 12 11 14Q12 18 16 21"/><path d="M25 17L33 20V25Q33 30 25 34Q17 30 17 25V20Z"/><path d="m22 25 2 2 4-4"/></svg>',
                        width: 36,
                        height: 36,
                        excludeFromSemantics: true,
                        colorFilter: ColorFilter.mode(
                          p.brandStrong,
                          BlendMode.srcIn,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Semantics(
                  header: true,
                  child: Text(
                    l.verifyPhoneNumber,
                    textAlign: TextAlign.center,
                    style: context.texts.titleLarge?.copyWith(
                      fontSize: AppTypography.heading,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  l.profilePhoneDescription,
                  textAlign: TextAlign.center,
                  style: context.texts.bodyMedium?.copyWith(
                    color: p.textSecondary,
                    height: 1.5,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Form(
                  key: _phoneForm,
                  child: ProfilePhoneField(
                    controller: _phone,
                    readOnly: _busy || !widget.canEdit,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    onSubmit: _send,
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: context.texts.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                WhatsAppButton.profile(
                  label: l.profilePhoneAction,
                  busy: _busy,
                  onPressed: _busy ? null : _send,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
