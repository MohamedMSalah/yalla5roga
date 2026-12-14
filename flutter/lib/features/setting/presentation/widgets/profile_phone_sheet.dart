import 'package:yalla_5roga/features/auth/presentation/widgets/whatsapp_verification.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/validators.dart';
import 'package:yalla_5roga/core/widgets/app_alert.dart';
import 'package:yalla_5roga/core/widgets/phone_text_field.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/profile_edit_sheet.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/profile_text_sheet.dart';

class ProfilePhoneSheet extends StatefulWidget {
  const ProfilePhoneSheet._({required this.phone, required this.canEdit});

  final String phone;
  final bool canEdit;

  static Future<void> open(
    BuildContext context, {
    required String phone,
    bool canEdit = false,
  }) async {
    final success = await ProfileEditSheet.show<bool>(
      context,
      (_) => ProfilePhoneSheet._(phone: phone, canEdit: canEdit),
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
  late final _phone = TextEditingController(
    text: Validators.localPhoneDigits(widget.phone),
  );
  bool _busy = false;
  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  String get _number =>
      Validators.normalizePhone(widget.canEdit ? _phone.text : widget.phone);

  Future<void> _send() async {
    if (_busy || !(_phoneForm.currentState?.validate() ?? true)) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    final auth = context.read<AuthProvider>();
    final number = _number;
    String? password;
    if (auth.hasPassword) {
      password = await ProfileEditSheet.show<String>(
        context,
        (_) => const ProfileTextSheet.password(),
      );
      if (!mounted) return;
      if (password == null || !await auth.confirmPassword(password)) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      if (!mounted) return;
    }
    final proof = await verifyWhatsApp(
      context,
      number,
      'change',
      password: password,
    );
    if (!mounted) return;
    final success =
        proof != null &&
        await auth.changePhoneNumber(phone: number, phoneProof: proof);
    if (!mounted) return;
    setState(() => _busy = false);
    if (success) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PopScope(
      canPop: !_busy,
      child: ProfileEditSheet(
        title: l10n.verifyPhoneNumber,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.canEdit)
              Form(
                key: _phoneForm,
                child: IgnorePointer(
                  ignoring: _busy,
                  child: PhoneTextField(controller: _phone),
                ),
              )
            else
              Text(l10n.digits(widget.phone), style: context.texts.titleMedium),
            WhatsAppButton(onPressed: _busy ? null : _send),
          ],
        ),
      ),
    );
  }
}
