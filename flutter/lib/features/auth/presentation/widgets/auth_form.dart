import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/media/media_upload_service.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/validators.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
import 'package:yalla_5roga/core/widgets/image_source_sheet.dart';
import 'package:yalla_5roga/core/widgets/otp_input.dart';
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
  final _otpController = TextEditingController();
  final _confirmationController = TextEditingController();
  final _otpSectionKey = GlobalKey();
  bool _submitting = false;
  String? _photoPath;

  Future<void> _pickPhoto() async {
    final path = await ImageSourceSheet.pick(
      title: context.l10n.changeProfileImage,
    );
    if (mounted && path != null) setState(() => _photoPath = path);
  }

  @override
  void initState() {
    super.initState();
    _phoneController.addListener(_onPhoneChanged);
  }

  @override
  void dispose() {
    _phoneController.removeListener(_onPhoneChanged);
    _confirmationController.dispose();
    _nameController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  void _onPhoneChanged() {
    final auth = context.read<AuthProvider>();
    if (!auth.otpSent) return;
    if (Validators.isValidEgyptianPhone(_phoneController.text)) return;
    _otpController.clear();
    auth.resetOtp();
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

  Future<void> _resendOtp() async {
    final auth = context.read<AuthProvider>();
    final phone = Validators.normalizePhone(_phoneController.text);
    final ok = await auth.resendOtp(phone);
    if (!mounted) return;
    if (!ok) {
      AppSnackBar.showError(_authError(auth));
      return;
    }
    AppSnackBar.show(context.l10n.otpSent(context.l10n.digits(phone)));
  }

  Future<void> _sendOtp() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    if (!auth.agreeTerms) {
      AppSnackBar.showError(context.l10n.termsRequired);
      return;
    }
    final phone = Validators.normalizePhone(_phoneController.text);
    _otpController.clear();
    FocusScope.of(context).unfocus();
    final ok = await auth.sendOtp(phone);
    if (!mounted) return;
    if (!ok) {
      AppSnackBar.showError(_authError(auth));
      return;
    }
    AppSnackBar.show(context.l10n.otpSent(context.l10n.digits(phone)));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final otpContext = _otpSectionKey.currentContext;
      if (otpContext == null || !otpContext.mounted) return;
      Scrollable.ensureVisible(
        otpContext,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: AppMotion.of(otpContext, AppMotion.standard),
        curve: AppMotion.enter,
      );
    });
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
    if (!auth.otpSent) {
      AppSnackBar.showError(l10n.verifyPhoneFirst);
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);
    final ok = await auth.register(
      name: _nameController.text.trim(),
      password: _passwordController.text,
      phone: Validators.normalizePhone(_phoneController.text),
      smsCode: Validators.normalizeOtp(_otpController.text),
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

  void _onOtpCompleted(String code) {
    if (code.length != Validators.otpLength) return;
    final auth = context.read<AuthProvider>();
    if (auth.isLoading || !auth.otpSent) return;
    _submitRegister();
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
    final otpSent = auth.otpSent;
    final busy = auth.isLoading || _submitting;

    if (!otpSent && _otpController.text.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _otpController.clear();
      });
    }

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
                AnimatedSize(
                  duration: AppMotion.of(context, AppMotion.standard),
                  curve: AppMotion.enter,
                  alignment: Alignment.topCenter,
                  child: otpSent
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SignupPhotoPicker(
                              path: _photoPath,
                              onPick: busy ? null : _pickPhoto,
                            ),
                            const SizedBox(height: AppSpacing.compact),
                            OtpInput(
                              key: _otpSectionKey,
                              controller: _otpController,
                              label: l10n.otp,
                              length: Validators.otpLength,
                              validator: (value) => Validators.otp(value, l10n),
                              onCompleted: _onOtpCompleted,
                              action: TextButton(
                                onPressed: busy ? null : _resendOtp,
                                style: TextButton.styleFrom(
                                  foregroundColor: palette.brandStrong,
                                  minimumSize: const Size(
                                    AppSizes.touchTarget,
                                    AppSizes.touchTarget,
                                  ),
                                ),
                                child: Text(l10n.resendOtp),
                              ),
                            ),
                          ],
                        )
                      : const SizedBox.shrink(),
                ),
              ],
              SizedBox(height: isLogin ? AppSpacing.xxl : AppSpacing.xs),
              CustomButton(
                label: isLogin ? l10n.authSignIn : l10n.authCreateAccount,
                icon: Icons.arrow_forward_rounded,
                iconAtEnd: true,
                minimumHeight: 55,
                gradientShadowColor: palette.brandStrong.withValues(alpha: .19),
                isLoading: busy,
                onPressed: busy
                    ? null
                    : isLogin
                    ? _submitLogin
                    : otpSent
                    ? _submitRegister
                    : _sendOtp,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
