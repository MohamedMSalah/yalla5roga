import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_page_background.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/home/presentation/widgets/cards/featured_outing_card.dart';
import 'package:yalla_5roga/features/home/presentation/widgets/home_header.dart';
import 'package:yalla_5roga/features/home/presentation/widgets/home_hero_banner.dart';
import 'package:yalla_5roga/features/home/presentation/widgets/home_nearby_section.dart';
import 'package:yalla_5roga/features/home/presentation/widgets/home_section_header.dart';
import 'package:yalla_5roga/features/home/presentation/widgets/home_style.dart';
import 'package:yalla_5roga/features/home/presentation/widgets/quick_actions.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/create_outing_page.dart';
import 'package:yalla_5roga/features/home/presentation/widgets/home_offline_notice.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    this.onSeeAllOutings,
    this.onDiscover,
    this.onDiscoverPlace,
  });

  final VoidCallback? onSeeAllOutings;
  final VoidCallback? onDiscover;
  final ValueChanged<SuggestedPlace>? onDiscoverPlace;

  @override
  Widget build(BuildContext context) {
    const inset = EdgeInsets.symmetric(horizontal: HomeStyle.gutter);
    return AppPageBackground(
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
            child: ListView(
              padding: EdgeInsets.only(
                // The extended Scaffold body supplies the measured pill height.
                bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.md,
              ),
              children: [
                const HomeHeader(),
                Padding(
                  padding: inset,
                  child: HomeHeroBanner(
                    onTap: () => Get.to(() => const CreateOutingPage()),
                  ),
                ),
                const Padding(padding: inset, child: HomeOfflineNotice()),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    HomeStyle.gutter,
                    15,
                    HomeStyle.gutter,
                    HomeStyle.sectionGap,
                  ),
                  child: NextUpSection(onSeeAll: onSeeAllOutings),
                ),
                Padding(
                  padding: inset,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      HomeSectionHeader(
                        title: context.l10n.quickActions,
                        icon: Icons.bolt_outlined,
                      ),
                      const SizedBox(height: HomeStyle.headerGap),
                      const QuickActions(),
                    ],
                  ),
                ),
                const SizedBox(height: HomeStyle.sectionGap),
                HomeNearbySection(
                  onSeeAll: onDiscover,
                  onPlaceTap: onDiscoverPlace,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
