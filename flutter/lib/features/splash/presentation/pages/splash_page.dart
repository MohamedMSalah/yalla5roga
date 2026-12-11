import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/onboarding_provider.dart';

import 'package:yalla_5roga/features/splash/presentation/widgets/onboarding_flow.dart';

class SplashPage extends StatelessWidget {
  const SplashPage({super.key});
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => OnboardingProvider(context.read<SharedPreferences>()),
    child: const OnboardingFlow(),
  );
}
