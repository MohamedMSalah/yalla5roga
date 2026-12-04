import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class DiscoverFilterSheet extends StatelessWidget {
  const DiscoverFilterSheet({
    super.key,
    required this.title,
    required this.search,
    required this.slivers,
    this.onClear,
    this.onApply,
  });

  static Future<T?> show<T>(BuildContext context, WidgetBuilder builder) {
    FocusScope.of(context).unfocus();
    return showModalBottomSheet<T>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: context.palette.surface,
      constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
      sheetAnimationStyle: AnimationStyle(
        duration: AppMotion.of(context, AppMotion.sheetEnter),
        reverseDuration: AppMotion.of(context, AppMotion.sheetExit),
      ),
      builder: builder,
    );
  }

  final String title;
  final Widget search;
  final List<Widget> slivers;
  final VoidCallback? onClear, onApply;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final l10n = context.l10n;
    return SafeArea(
      top: false,
      minimum: EdgeInsets.only(bottom: keyboard),
      child: LayoutBuilder(
        builder: (context, limits) {
          final height = math.min(560.0, limits.maxHeight * .88);
          final actions = Wrap(
            spacing: 8,
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (onClear != null)
                TextButton(
                  onPressed: onClear,
                  child: Text(l10n.clearSelection),
                ),
              if (onApply != null)
                FilledButton(
                  onPressed: onApply,
                  child: Text(l10n.catalogApplyGeography),
                ),
            ],
          );
          return SizedBox(
            height: height,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: CustomScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          16,
                          0,
                          16,
                          8,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 12,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  title,
                                  style: context.texts.titleLarge,
                                ),
                              ),
                              search,
                              if (height < 240) actions,
                            ],
                          ),
                        ),
                      ),
                      ...slivers,
                    ],
                  ),
                ),
                if (height >= 240 && (onClear != null || onApply != null))
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 8),
                    child: actions,
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class DiscoverFilterSearch extends StatelessWidget {
  const DiscoverFilterSearch({
    super.key,
    required this.label,
    required this.controller,
    required this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: const Icon(Icons.search_rounded),
      suffixIcon: controller.text.isEmpty
          ? null
          : IconButton(
              tooltip: context.l10n.clearGroupSearch,
              icon: const Icon(Icons.close_rounded),
              onPressed: () {
                controller.clear();
                onChanged('');
              },
            ),
    ),
  );
}

class DiscoverFilterOptionsMessage extends StatelessWidget {
  const DiscoverFilterOptionsMessage({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: Padding(
      padding: Responsive.pagePadding(),
      child: Text(message, style: context.texts.bodyMedium),
    ),
  );
}
