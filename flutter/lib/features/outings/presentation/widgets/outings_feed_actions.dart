import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_pressable.dart';
import 'package:yalla_5roga/core/widgets/gradient_action_button.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outings_style.dart';

class OutingsFeedActions extends StatelessWidget {
  const OutingsFeedActions({
    super.key,
    required this.onCreate,
    required this.onHistory,
  });

  final VoidCallback onCreate, onHistory;

  @override
  Widget build(BuildContext context) {
    final style = OutingsStyle(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GradientActionButton(
            label: context.l10n.createOuting,
            icon: Icons.add_rounded,
            onTap: onCreate,
            gradient: OutingsStyle.primaryGradient,
            highlight: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x32E1AFFF), Color(0x00E1AFFF)],
              stops: [0, .24],
            ),
            glow: const BoxShadow(
              color: Color(0x357A3AD2),
              blurRadius: 10,
              spreadRadius: -4,
            ),
            borderColor: const Color(0xFFBD83F4),
            textStyle: style.label(
              context,
              17.5,
              color: Colors.white,
              weight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 11),
          AppPressable(
            onTap: onHistory,
            child: Container(
              decoration: style.panel(radius: 14, raised: true),
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
              child: Row(
                children: [
                  Icon(Icons.history_rounded, size: 23, color: style.muted),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      context.l10n.outingHistory,
                      style: style.label(
                        context,
                        14.5,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(context.chevronForward, size: 18, color: style.muted),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
