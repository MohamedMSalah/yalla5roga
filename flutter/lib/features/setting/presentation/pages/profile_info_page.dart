import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_page_bar.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/profile_info_sections.dart';

class ProfileInfoPage extends StatelessWidget {
  const ProfileInfoPage({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // AppPageBar — help / about / privacy / terms
      appBar: AppPageBar(title: title),
      body: ListView(
        padding: Responsive.pagePadding(),
        children: [ProfileInfoSections(children: children)],
      ),
    );
  }
}
