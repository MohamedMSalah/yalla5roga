import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_avatar_stack.dart';
import 'package:yalla_5roga/core/widgets/app_hero.dart';
import 'package:yalla_5roga/core/widgets/app_network_image.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';

class GroupHeroCard extends StatelessWidget {
  const GroupHeroCard({
    super.key,
    required this.group,
    this.memberCount,
    this.outingCount,
    this.role,
    this.roleIcon = Icons.person_outline_rounded,
    this.compact = false,
    this.members = const [],
  });

  final Group group;
  final int? memberCount, outingCount;
  final String? role;
  final IconData roleIcon;
  final bool compact;
  final List<GroupMember> members;

  @override
  Widget build(BuildContext context) {
    final avatar = GroupAvatar(group: group, compact: compact);
    final memberUrls = members.isNotEmpty
        ? members.take(4).map((m) => m.avatar).toList(growable: false)
        : group.acceptedRoster
              .take(4)
              .map((m) => m.avatar)
              .toList(growable: false);
    return GroupCoverBackground(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md.w,
          compact ? AppSpacing.compact : AppSpacing.lg.w,
          AppSpacing.md.w,
          compact ? AppSpacing.compact : AppSpacing.md.w,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (compact)
              Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: AppHero(
                      tag: HeroTags.groupCover(group.id),
                      url: group.image,
                      radius: AppRadii.control,
                      child: AppNetworkImage(
                        url: group.coverUrl,
                        width: double.infinity,
                        height: 118,
                        fade: false,
                        radius: AppRadii.control,
                        placeholder: const SizedBox(
                          width: double.infinity,
                          height: 118,
                          child: CustomPaint(painter: _GroupArtwork()),
                        ),
                      ),
                    ),
                  ),
                  avatar,
                ],
              )
            else
              Stack(
                alignment: Alignment.bottomCenter,
                clipBehavior: Clip.none,
                children: [
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: memberUrls.isEmpty ? 0 : 12,
                    ),
                    child: avatar,
                  ),
                  if (memberUrls.isNotEmpty)
                    AppAvatarStack(
                      urls: memberUrls,
                      size: 28,
                      maxVisible: 4,
                      borderColor: Colors.white,
                      borderWidth: 1.8,
                    ),
                ],
              ),
            SizedBox(height: compact ? AppSpacing.sm : AppSpacing.md.w),
            GroupNameAndRole(name: group.name, role: role, roleIcon: roleIcon),
            SizedBox(height: AppSpacing.xs.w),
            GroupStatistics(memberCount: memberCount, outingCount: outingCount),
          ],
        ),
      ),
    );
  }
}

class GroupCoverBackground extends StatelessWidget {
  const GroupCoverBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(AppRadii.sheet.r),
    child: CustomPaint(
      painter: const _GroupArtwork(),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

class GroupAvatar extends StatelessWidget {
  const GroupAvatar({super.key, required this.group, this.compact = false});

  final Group group;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 60.0 : 90.w;
    final emblem = CustomPaint(
      size: Size.square(size),
      painter: const _GroupEmblem(),
    );
    final avatar = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: AppPalette.selectionHighlight.withValues(alpha: .5),
        ),
      ),
      child: ClipOval(
        child: compact
            ? emblem
            : AppNetworkImage(
                url: group.image.trim(),
                width: size,
                height: size,
                fade: false,
                placeholder: emblem,
              ),
      ),
    );
    return compact
        ? avatar
        : AppHero(
            tag: HeroTags.groupCover(group.id),
            url: group.image,
            radius: size / 2,
            child: avatar,
          );
  }
}

class GroupNameAndRole extends StatelessWidget {
  const GroupNameAndRole({
    super.key,
    required this.name,
    required this.role,
    required this.roleIcon,
  });

  final String name;
  final String? role;
  final IconData roleIcon;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: AppSpacing.compact.w,
    runSpacing: AppSpacing.xs,
    children: [
      Text(
        name,
        textAlign: TextAlign.center,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        semanticsLabel: name,
        style: context.texts.headlineSmall?.copyWith(
          color: AppPalette.gradientText,
          fontWeight: FontWeight.w800,
        ),
      ),
      if (role case final label?)
        DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xCC251A44),
            borderRadius: const BorderRadius.all(
              Radius.circular(AppRadii.pill),
            ),
            border: Border.all(color: AppColors.warmGold, width: 1.2),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: AppSpacing.sm.w,
              vertical: 4,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.xs,
              children: [
                Icon(roleIcon, size: 14, color: AppColors.warmGold),
                Flexible(
                  child: Text(
                    label,
                    style: context.texts.labelSmall?.copyWith(
                      color: AppColors.warmGold,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

class GroupStatistics extends StatelessWidget {
  const GroupStatistics({super.key, this.memberCount, this.outingCount});

  final int? memberCount;
  final int? outingCount;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final labels = [
      if (memberCount case final count?) l10n.groupMemberCount(count),
      if (outingCount case final count?) l10n.groupOutingCount(count),
    ];
    if (labels.isEmpty) return const SizedBox.shrink();
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: AppSpacing.sm.w,
      children: [
        const Icon(Icons.groups_outlined, color: AppColors.brand200),
        Flexible(
          child: Text(
            labels.join(' · '),
            textAlign: TextAlign.center,
            style: context.texts.bodyMedium?.copyWith(
              color: AppColors.brand200,
            ),
          ),
        ),
      ],
    );
  }
}

class _GroupArtwork extends CustomPainter {
  const _GroupArtwork();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final paint = Paint();
    canvas.drawRect(
      bounds,
      paint
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF7C3AED),
            Color(0xFFD946EF),
            Color(0xFFEC4899),
            Color(0xFFEA580C),
          ],
          stops: [0, .42, .74, 1],
        ).createShader(bounds),
    );

    final w = size.width;
    final h = size.height;
    canvas.drawPath(
      Path()
        ..moveTo(w, h * .10)
        ..cubicTo(w * .83, h * .07, w * .83, h * .51, w * .61, h * .64)
        ..lineTo(w, h)
        ..close(),
      paint
        ..shader = null
        ..color = const Color(0x66190D38),
    );

    final streak = Path()
      ..moveTo(w * .63, h * .29)
      ..lineTo(w * .80, 0)
      ..lineTo(w * .79, 0)
      ..close();
    canvas.drawPath(
      streak,
      paint
        ..shader = const LinearGradient(
          colors: [Colors.transparent, Color(0x668F40ED), Colors.transparent],
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
        ).createShader(streak.getBounds()),
    );

    final unit = (w / 360).clamp(.74, 1.22);
    void silhouette(double x, double y, double radius, Color color) {
      final center = Offset(w * x, h * y);
      final r = radius * unit;
      canvas.drawCircle(
        center,
        r,
        paint
          ..shader = null
          ..color = color.withValues(alpha: .82),
      );
      final top = center.dy + r * 1.2;
      final bottom = h * .86;
      final span = r * 2.65;
      final shoulders = Rect.fromLTRB(
        center.dx - span,
        top,
        center.dx + span,
        bottom,
      );
      canvas.drawPath(
        Path()
          ..moveTo(shoulders.left, bottom)
          ..cubicTo(shoulders.left, top + r, center.dx - r, top, center.dx, top)
          ..cubicTo(
            center.dx + r,
            top,
            shoulders.right,
            top + r,
            shoulders.right,
            bottom,
          )
          ..close(),
        paint
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: .8), color.withValues(alpha: 0)],
          ).createShader(shoulders),
      );
    }

    silhouette(.28, .40, 9, const Color(0xFF522987));
    silhouette(.11, .36, 10, const Color(0xFF622EA3));
    silhouette(.20, .34, 12, const Color(0xFF7136BA));
    silhouette(.79, .40, 10, const Color(0xFF592D94));
    silhouette(.95, .40, 9, const Color(0xFF512886));
    silhouette(.89, .36, 12, const Color(0xFF6A34AF));

    canvas.drawPath(
      Path()
        ..moveTo(0, h * .82)
        ..cubicTo(w * .27, h * .49, w * .65, h * .46, w, h * .77)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      paint
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF201339), Color(0xFF191225)],
        ).createShader(Rect.fromLTRB(0, h * .50, w, h)),
    );
  }

  @override
  bool shouldRepaint(_GroupArtwork oldDelegate) => false;
}

class _GroupEmblem extends CustomPainter {
  const _GroupEmblem();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    final bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      paint
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF7631C5), Color(0xFF482099), Color(0xFF33206D)],
        ).createShader(bounds),
    );

    canvas.save();
    canvas.scale(size.width / 96, size.height / 96);
    paint
      ..shader = null
      ..color = const Color(0xFFFAF7FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.7
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(const Offset(48, 36), 8.5, paint);
    canvas.drawCircle(const Offset(27, 43), 6, paint);
    canvas.drawCircle(const Offset(69, 43), 6, paint);
    canvas.drawPath(
      Path()
        ..moveTo(15, 70)
        ..lineTo(15, 64)
        ..cubicTo(15, 52, 26, 49, 35, 54)
        ..moveTo(81, 70)
        ..lineTo(81, 64)
        ..cubicTo(81, 52, 70, 49, 61, 54)
        ..moveTo(31, 70)
        ..lineTo(31, 62)
        ..cubicTo(31, 44, 65, 44, 65, 62)
        ..lineTo(65, 70),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GroupEmblem oldDelegate) => false;
}
