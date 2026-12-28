import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import 'profile_info_page.dart';
import 'contact_us_page.dart';
import 'legal_info_page.dart';

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});
  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  late final info = PackageInfo.fromPlatform();
  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return ProfileInfoPage(
      title: l.aboutYalla5roga,
      children: [
        Center(
          child: Image.asset(
            'assets/branding/yalla_5roga_logo.webp',
            height: 84,
            semanticLabel: l.appName,
          ),
        ),
        Text(l.settingsDescription),
        FutureBuilder<PackageInfo>(
          future: info,
          builder: (_, snapshot) {
            final data = snapshot.data;
            if (data == null)
              return snapshot.hasError
                  ? Text(l.settingsUnavailableStatus)
                  : const LinearProgressIndicator();
            return Text(
              l.appName +
                  ' ' +
                  data.version +
                  ' · ' +
                  l.settingsBuild +
                  ' ' +
                  data.buildNumber,
            );
          },
        ),
        for (final item in <(String, Widget)>[
          (l.privacyPolicy, const LegalInfoPage.privacy()),
          (l.termsAndConditions, const LegalInfoPage.terms()),
          (l.settingsSupportEmail, const ContactUsPage()),
        ])
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(item.$1),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => item.$2),
            ),
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l.settingsLicenses),
          onTap: () =>
              showLicensePage(context: context, applicationName: l.appName),
        ),
      ],
    );
  }
}
