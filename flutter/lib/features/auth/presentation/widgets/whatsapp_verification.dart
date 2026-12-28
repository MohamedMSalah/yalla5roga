import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/phone_number_utils.dart';

import '../providers/auth_provider.dart';
import '../providers/verification_controller.dart';
import '../providers/verification_state.dart';
import 'verification_view.dart';

export 'package:yalla_5roga/core/security/verification_session.dart'
    show pendingRecoveryToken;

class WhatsAppButton extends StatelessWidget {
  const WhatsAppButton({super.key, this.label, required this.onPressed})
    : busy = false,
      directional = false;
  const WhatsAppButton.profile({
    super.key,
    required this.label,
    required this.onPressed,
    required this.busy,
  }) : directional = true;
  final bool busy;
  final bool directional;
  final String? label;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) {
    final logo = SvgPicture.asset(
      'assets/branding/whatsapp.svg',
      height: directional ? 26 : 24,
      width: directional ? 26 : 24,
      excludeFromSemantics: true,
      colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
    );
    const green = Color(0xff08785a);
    if (directional) {
      final theme = Theme.of(context);
      final largeText = MediaQuery.textScalerOf(context).scale(18) > 24;
      return FilledButton(
        onPressed: busy ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: green,
          foregroundColor: Colors.white,
          disabledBackgroundColor: Color.alphaBlend(
            green.withValues(alpha: .62),
            theme.colorScheme.surface,
          ),
          disabledForegroundColor: theme.colorScheme.onSurface,
          minimumSize: const Size.fromHeight(AppSizes.navItem),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.compact,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: theme.textTheme.titleMedium?.copyWith(
            fontSize: largeText ? AppTypography.title : 18,
            height: 1.4,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: Row(
          children: [
            if (!largeText) const SizedBox(width: AppSizes.icon),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (busy)
                    const SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  else
                    logo,
                  SizedBox(
                    width: largeText ? AppSpacing.xs : AppSpacing.compact,
                  ),
                  Flexible(
                    child: Text(
                      label ?? L10n.of(context).profilePhoneAction,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.arrow_forward_rounded, size: AppSizes.icon),
          ],
        ),
      );
    }
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, AppSizes.navItem),
        backgroundColor: green,
        foregroundColor: Colors.white,
      ),
      onPressed: onPressed,
      icon: logo,
      label: Text(label ?? L10n.of(context).waEntry),
    );
  }
}

const _change = 'change-phone';

final _showing = Expando<bool>();
Future<String?> verifyWhatsApp(
  BuildContext context,
  String phone,
  String purpose, {
  String? currentPhoneProof,
  String? recoveryToken,
  ValueChanged<String>? restoreRecovery,
  VoidCallback? changePhone,
}) async {
  final language = Localizations.localeOf(context).languageCode;
  final navigator = Navigator.of(context);
  if (_showing[navigator] == true) return null;
  _showing[navigator] = true;
  try {
    final auth = context.read<AuthProvider>();
    final normalized = PhoneNumberUtils.canonicalize(phone);
    final result = await navigator.push<String>(
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider(
          create: (routeContext) => VerificationController(
            auth: auth,
            phone: normalized,
            purpose: purpose,
            currentPhoneProof: currentPhoneProof,
            language: language,
            recoveryToken: recoveryToken,
            restoreRecovery: restoreRecovery,
            canChange: changePhone != null,
            finish: (token, change) {
              if (routeContext.mounted &&
                  ModalRoute.of(routeContext)?.isCurrent == true) {
                navigator.pop(change ? _change : token);
              }
            },
          ),
          child: const WhatsAppVerificationPage(),
        ),
      ),
    );
    if (result == _change) {
      if (context.mounted) changePhone?.call();
      return null;
    }
    return result;
  } finally {
    _showing[navigator] = null;
  }
}

class WhatsAppVerificationPage extends StatefulWidget {
  const WhatsAppVerificationPage({super.key});
  @override
  State<WhatsAppVerificationPage> createState() => _VerificationPageState();
}

class _VerificationPageState extends State<WhatsAppVerificationPage>
    with WidgetsBindingObserver {
  late final VerificationController controller;
  @override
  void initState() {
    super.initState();
    controller = context.read<VerificationController>();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) controller.start();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    controller.lifecycle(state == AppLifecycleState.resumed);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<VerificationController>().state;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) controller.act(VerificationAction.cancel);
      },
      child: VerificationView(state: state, onAction: controller.act),
    );
  }
}
