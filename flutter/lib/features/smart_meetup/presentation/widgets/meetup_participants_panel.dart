import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import 'meetup_surface.dart';

class MeetupParticipantsPanel extends StatelessWidget {
  const MeetupParticipantsPanel({
    super.key,
    required this.count,
    required this.children,
    this.status,
  });
  final int count;
  final List<Widget> children;
  final Widget? status;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: MeetupSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.people_alt_outlined,
                color: context.palette.brandStrong,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.l10n.meetupParticipantsTitle,
                  style: context.texts.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: context.palette.brandSoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  context.l10n.n(count),
                  style: context.texts.labelMedium?.copyWith(
                    color: context.palette.brandStrong,
                  ),
                ),
              ),
            ],
          ),
          if (status != null) ...[const SizedBox(height: 12), status!],
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  for (final child in children)
                    SizedBox(width: 180, child: child),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
