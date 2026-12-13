import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../widgets/profile_info_block.dart';
import 'contact_us_page.dart';
import 'profile_info_page.dart';

/// The legal destinations used in Settings and at account creation.
class LegalInfoPage extends StatelessWidget {
  const LegalInfoPage.terms({super.key}) : _topic = SupportTopic.terms;
  const LegalInfoPage.privacy({super.key})
    : _topic = SupportTopic.privacyPolicy;

  final SupportTopic _topic;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isTerms = _topic == SupportTopic.terms;
    final title = isTerms ? l10n.termsAndConditions : l10n.privacyPolicy;
    return ProfileInfoPage(
      title: title,
      children: [
        ProfileInfoBlock(
          title: title,
          body: isTerms ? l10n.termsBody : l10n.privacyPolicyBody,
        ),
        TextButton.icon(
          onPressed: () => Get.to(() => ContactUsPage(initialTopic: _topic)),
          icon: const Icon(Icons.mail_outline),
          label: Text(l10n.contactUs),
        ),
      ],
    );
  }
}
