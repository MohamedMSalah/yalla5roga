import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_pressable.dart';
import 'package:yalla_5roga/features/groups/presentation/pages/create_group_page.dart';
import 'package:yalla_5roga/features/home/presentation/widgets/home_style.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/create_outing_page.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/special_event_page.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/meetup_entry_selector.dart';

class QuickActions extends StatefulWidget {
  const QuickActions({super.key});

  @override
  State<QuickActions> createState() => _QuickActionsState();
}

class _QuickActionsState extends State<QuickActions> {
  bool _openingMeetup = false;

  Future<void> _openMeetup() async {
    if (_openingMeetup) return;
    _openingMeetup = true;
    try {
      await MeetupEntrySelector.show(context);
    } finally {
      _openingMeetup = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final actions = [
      QuickActionCard(
        icon: Icons.calendar_today_outlined,
        label: l10n.newOuting,
        colors: QuickActionColors.outing,
        onPressed: () => Get.to(() => const CreateOutingPage()),
      ),
      QuickActionCard(
        icon: Icons.groups_outlined,
        label: l10n.newGroup,
        colors: QuickActionColors.group,
        onPressed: () => Get.to(() => const CreateGroupPage()),
      ),
      QuickActionCard(
        icon: Icons.celebration_outlined,
        label: l10n.specialEvent,
        colors: QuickActionColors.event,
        onPressed: () => Get.to(() => const SpecialEventPage()),
      ),
      QuickActionCard(
        icon: Icons.route_outlined,
        label: l10n.smartMeetup,
        colors: QuickActionColors.meetup,
        onPressed: _openMeetup,
      ),
    ];

    const gap = 10.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 260 ||
            MediaQuery.textScalerOf(context).scale(HomeStyle.quickActionLabel) >
                19) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: actions,
          );
        }

        Widget row(Iterable<QuickActionCard> items) => IntrinsicHeight(
          child: Row(
            spacing: gap,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final action in items) Expanded(child: action)],
          ),
        );
        return constraints.maxWidth < 340
            ? Column(
                spacing: gap,
                children: [row(actions.take(2)), row(actions.skip(2))],
              )
            : row(actions);
      },
    );
  }
}

class QuickActionCard extends StatelessWidget {
  const QuickActionCard({
    super.key,
    required this.icon,
    required this.label,
    required this.colors,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final QuickActionColors colors;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final style = HomeStyle(context);
    final gradient = style.dark ? colors.dark : colors.light;
    final foreground = Colors.white;
    return AppPressable(
      onTap: onPressed,
      child: Container(
        constraints: const BoxConstraints(minHeight: 86),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
            colors: gradient,
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: style.dark ? 0.22 : 0.30),
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: gradient.last.withValues(alpha: style.dark ? 0.34 : 0.22),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (colors == QuickActionColors.outing)
              SizedBox.square(
                dimension: HomeStyle.quickActionIcon,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      icon,
                      size: HomeStyle.quickActionIcon,
                      color: foreground,
                    ),
                    const Positioned(
                      bottom: 4,
                      child: Icon(Icons.add, size: 14, color: Colors.white),
                    ),
                  ],
                ),
              )
            else
              Icon(icon, size: HomeStyle.quickActionIcon, color: foreground),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              style: context.texts.labelMedium?.copyWith(
                color: foreground,
                fontSize: HomeStyle.quickActionLabel,
                letterSpacing: 0,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum QuickActionColors {
  outing(
    [Color(0xFF8B5CF6), Color(0xFFEC4899)],
    [Color(0xFF7C3AED), Color(0xFFDB2777)],
    Color(0xFFFFFFFF),
    Color(0xFFFFFFFF),
  ),
  group(
    [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
    [Color(0xFF2563EB), Color(0xFF1E40AF)],
    Color(0xFFFFFFFF),
    Color(0xFFFFFFFF),
  ),
  event(
    [Color(0xFFFF6B35), Color(0xFFEA580C)],
    [Color(0xFFEA580C), Color(0xFFC2410C)],
    Color(0xFFFFFFFF),
    Color(0xFFFFFFFF),
  ),
  meetup(
    [Color(0xFF10B981), Color(0xFF047857)],
    [Color(0xFF059669), Color(0xFF065F46)],
    Color(0xFFFFFFFF),
    Color(0xFFFFFFFF),
  );

  const QuickActionColors(this.dark, this.light, this.darkIcon, this.lightIcon);
  final List<Color> dark, light;
  final Color darkIcon, lightIcon;
}
