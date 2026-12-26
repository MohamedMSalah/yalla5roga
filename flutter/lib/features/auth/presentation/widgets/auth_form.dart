import 'package:yalla_5roga/features/auth/presentation/widgets/whatsapp_verification.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/media/media_upload_service.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/validators.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
import 'package:yalla_5roga/core/widgets/image_source_sheet.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/location_onboarding_gate.dart';

import '../pages/password_recovery_page.dart';
import '../providers/auth_provider.dart';
import 'auth_credentials_fields.dart';
import 'auth_terms_consent.dart';
import 'signup_photo_picker.dart';

class AuthForm extends StatefulWidget {
  const AuthForm({super.key});

  @override
  State<AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends State<AuthForm> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phoneController = TextEditingController();
  final _confirmationController = TextEditingController();
  bool _submitting = false;
  String? _photoPath;

  Future<void> _pickPhoto() async {
    final path = await ImageSourceSheet.pick(
      title: context.l10n.changeProfileImage,
    );
    if (mounted && path != null) setState(() => _photoPath = path);
  }

  @override
  void dispose() {
    _confirmationController.dispose();
    _nameController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  String _authError(AuthProvider auth) {
    final l10n = context.l10n;
    return l10n.authError(
      auth.errorCode,
      fallback:
          auth.errorMessage ??
          (auth.isLogin ? l10n.loginFailed : l10n.registerFailed),
    );
  }

  Future<void> _submitLogin() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    FocusScope.of(context).unfocus();
    final ok = await auth.login(
      phone: Validators.normalizePhone(_phoneController.text),
      password: _passwordController.text,
    );
    if (!mounted) return;
    if (!ok) {
      AppSnackBar.showError(_authError(auth));
      return;
    }
    Get.offAll(() => const LocationOnboardingGate());
  }

  Future<void> _submitRegister() async {
    final auth = context.read<AuthProvider>();
    if (auth.isLoading || _submitting) return;
    if (!_formKey.currentState!.validate()) return;
    final l10n = context.l10n;
    if (!auth.agreeTerms) {
      AppSnackBar.showError(l10n.termsRequired);
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);
    final proof = await verifyWhatsApp(
      context,
      Validators.normalizePhone(_phoneController.text),
      'signup',
      changePhone: _phoneController.clear,
    );
    if (!mounted) return;
    if (proof == null) {
      setState(() => _submitting = false);
      return;
    }
    final ok = await auth.register(
      name: _nameController.text.trim(),
      password: _passwordController.text,
      phone: Validators.normalizePhone(_phoneController.text),
      phoneProof: proof,
    );

    if (!mounted) return;
    if (!ok) {
      setState(() => _submitting = false);
      AppSnackBar.showError(_authError(auth));
      return;
    }
    if (_photoPath != null) {
      final saved = await auth.saveSignupPhoto(
        context.read<MediaUploadService>(),
        _photoPath!,
      );
      if (!mounted) return;
      if (!saved) AppSnackBar.showError(context.l10n.imageUploadFailed);
    }
    Get.offAll(() => const LocationOnboardingGate(newAccount: true));
  }

  void _openRecovery() {
    FocusScope.of(context).unfocus();
    _passwordController.clear();
    Get.to(() => const PasswordRecoveryPage());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final auth = context.watch<AuthProvider>();
    final isLogin = auth.isLogin;
    final busy = auth.isLoading || _submitting;

    return Form(
      key: _formKey,
      child: FocusScope(
        descendantsAreFocusable: !busy,
        child: AbsorbPointer(
          absorbing: busy,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthCredentialsFields(
                isLogin: isLogin,
                name: _nameController,
                phone: _phoneController,
                password: _passwordController,
                confirmation: _confirmationController,
              ),
              if (isLogin)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, AppSizes.touchTarget),
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      foregroundColor: palette.brandStrong,
                      textStyle: context.texts.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: busy ? null : _openRecovery,
                    child: Text(l10n.forgotPassword),
                  ),
                )
              else ...[
                AuthTermsConsent(
                  checked: auth.agreeTerms,
                  onChanged: busy
                      ? null
                      : (value) => auth.setAgreeTerms(value ?? false),
                ),
                SignupPhotoPicker(
                  path: _photoPath,
                  onPick: busy ? null : _pickPhoto,
                ),
              ],
              SizedBox(height: isLogin ? AppSpacing.xxl : AppSpacing.xs),
              if (!isLogin)
                WhatsAppButton(onPressed: busy ? null : _submitRegister)
              else
                CustomButton(
                  label: isLogin ? l10n.authSignIn : l10n.authCreateAccount,
                  icon: Icons.arrow_forward_rounded,
                  iconAtEnd: true,
                  minimumHeight: 55,
                  gradientShadowColor: palette.brandStrong.withValues(
                    alpha: .19,
                  ),
                  isLoading: busy,
                  onPressed: busy ? null : _submitLogin,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
