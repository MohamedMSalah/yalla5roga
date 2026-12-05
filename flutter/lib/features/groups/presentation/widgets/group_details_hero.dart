import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_network_image.dart';

import '../../domain/entities/group.dart';

class GroupDetailsHero extends StatelessWidget {
  const GroupDetailsHero({
    super.key,
    required this.group,
    this.memberCount,
    this.outingCount,
    this.activeVotes,
    this.role,
  });
  final Group group;
  final int? memberCount, outingCount, activeVotes;
  final String? role;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final stats = <(IconData, String)>[
      if (memberCount case final count?)
        (Icons.people_alt_outlined, l10n.groupMemberCount(count)),
      if (outingCount case final count?)
        (Icons.calendar_month_rounded, l10n.groupOutingCount(count)),
      if (activeVotes case final count?)
        (Icons.how_to_vote_outlined, '${l10n.n(count)} ${l10n.activeVotes}'),
    ];
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: palette.shadow,
            blurRadius: 20,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Stack(
          children: [
            Positioned.fill(
              child: AppNetworkImage(
                url: group.image,
                fit: BoxFit.cover,
                placeholder: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: AppPalette.actionGradient,
                  ),
                  child: Align(
                    alignment: const AlignmentDirectional(.75, -.5),
                    child: Icon(
                      Icons.groups_rounded,
                      size: 150,
                      color: Colors.white.withValues(alpha: .13),
                    ),
                  ),
                ),
              ),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Color(0x490D081B),
                      Color(0xF20D081B),
                    ],
                    stops: [0, .35, 1],
                  ),
                ),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: 230,
                minWidth: double.infinity,
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 100),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          group.name,
                          style: context.texts.headlineSmall?.copyWith(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (role case final label?)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .14),
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: palette.brandSoftBorder.withValues(
                                  alpha: .7,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (group.isOwner)
                                  const CustomPaint(
                                    size: Size.square(16),
                                    painter: _OwnerCrown(),
                                  )
                                else
                                  const Icon(
                                    Icons.person_outline_rounded,
                                    size: 15,
                                    color: Colors.white,
                                  ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    label,
                                    style: context.texts.labelSmall?.copyWith(
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (index, stat) in stats.indexed) ...[
                          if (index > 0)
                            Container(
                              width: 1,
                              height: 24,
                              margin: const EdgeInsets.symmetric(horizontal: 8),
                              color: Colors.white24,
                            ),
                          Expanded(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  stat.$1,
                                  size: 16,
                                  color: Colors.white.withValues(alpha: .85),
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    stat.$2,
                                    style: context.texts.labelSmall?.copyWith(
                                      color: Colors.white.withValues(alpha: .9),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OwnerCrown extends CustomPainter {
  const _OwnerCrown();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 16, size.height / 16);
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 1.4
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    canvas.drawPath(
      Path()
        ..moveTo(2, 5)
        ..lineTo(5, 8)
        ..lineTo(8, 3)
        ..lineTo(11, 8)
        ..lineTo(14, 5)
        ..lineTo(12.5, 12)
        ..lineTo(3.5, 12)
        ..close(),
      paint,
    );
    canvas.drawLine(const Offset(4, 14), const Offset(12, 14), paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OwnerCrown oldDelegate) => false;
}
