import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_page_bar.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/contact_support_form.dart';

export '../widgets/contact_support_form.dart' show SupportTopic;

class ContactUsPage extends StatelessWidget {
  const ContactUsPage({super.key, this.initialTopic = SupportTopic.general});

  final SupportTopic initialTopic;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppPageBar(title: context.l10n.contactUs),
    body: ContactSupportForm(initialTopic: initialTopic),
  );
}
