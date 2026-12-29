import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';

class NotificationsFilterBar extends StatelessWidget {
  const NotificationsFilterBar({super.key, required this.unreadCount});

  final int unreadCount;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: Responsive.pagePadding(top: 12, bottom: 18),
      child: Selector<NotificationsProvider, int>(
        selector: (_, provider) => provider.filter,
        builder: (context, filter, _) {
          final labels = [l10n.all, '${l10n.unread} (${l10n.n(unreadCount)})'];
          return Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              for (var index = 0; index < labels.length; index++)
                _FilterPill(
                  label: labels[index],
                  selected: filter == index,
                  onTap: () =>
                      context.read<NotificationsProvider>().setFilter(index),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    const shape = StadiumBorder();
    return Semantics(
      selected: selected,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: shape.copyWith(
            side: BorderSide(
              color: selected ? palette.brandSoftBorder : palette.border,
            ),
          ),
          color: selected ? null : palette.surfaceMuted,
          gradient: selected ? AppPalette.actionGradient : null,
          shadows: selected && palette.isDark
              ? [BoxShadow(color: palette.brandSoft, blurRadius: 14)]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 56, minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: context.texts.labelLarge?.copyWith(
                      color: selected
                          ? AppPalette.gradientText
                          : palette.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
