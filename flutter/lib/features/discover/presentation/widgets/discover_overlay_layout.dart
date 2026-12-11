import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_map_controls.dart';

enum DiscoverOverlay {
  header,
  controls,
  mapToolbar,
  cards,
  status,
  locationMessage,
}

/// The map fills the screen independently of the measured floating controls.
/// Reserve space above the cards before giving the carousel its height budget.
class DiscoverOverlayLayout extends MultiChildLayoutDelegate {
  DiscoverOverlayLayout({
    required this.direction,
    required this.safeBottom,
    required this.onInsets,
  });

  static const mapControlMargin = AppSpacing.compact;

  final TextDirection direction;
  final double safeBottom;
  final void Function(double header, double bottom) onInsets;

  @override
  void performLayout(Size size) {
    const gap = 6.0;
    final width = math.min(size.width, Responsive.contentMaxWidth);
    final start = (size.width - width) / 2;
    final split =
        size.width >= 620 &&
        size.height < 390 &&
        hasChild(DiscoverOverlay.cards) &&
        hasChild(DiscoverOverlay.controls);
    final panelWidth = split ? (width - 16) / 2 : width;
    final rtl = direction == TextDirection.rtl;
    double leftOf(DiscoverOverlay slot) {
      final cards = slot == DiscoverOverlay.cards;
      return split && cards != rtl ? start + width - panelWidth : start;
    }

    Size measure(DiscoverOverlay slot, double height) => hasChild(slot)
        ? layoutChild(
            slot,
            BoxConstraints(
              maxHeight: height,
              minWidth: panelWidth,
              maxWidth: panelWidth,
            ),
          )
        : Size.zero;
    void position(DiscoverOverlay slot, double top) {
      if (hasChild(slot)) positionChild(slot, Offset(leftOf(slot), top));
    }

    final header = measure(DiscoverOverlay.header, size.height);
    position(DiscoverOverlay.header, 0);

    final available = math.max(0.0, size.height - header.height - gap);
    final controls = measure(DiscoverOverlay.controls, available);
    final controlsGap = controls.height > 0 ? gap : 0.0;
    const toolbarExtent = DiscoverMapControls.extent;
    final toolbarRoom = math.max(
      0.0,
      available - controls.height - controlsGap - gap,
    );
    // Tight windows keep both actions in one menu next to the location button.
    final toolbarByLocation =
        toolbarRoom < toolbarExtent &&
        controls.height >= toolbarExtent &&
        panelWidth >= 2 * (toolbarExtent + mapControlMargin) + AppSpacing.sm;
    final toolbar = hasChild(DiscoverOverlay.mapToolbar)
        ? layoutChild(
            DiscoverOverlay.mapToolbar,
            BoxConstraints(
              maxWidth: toolbarExtent,
              maxHeight: toolbarByLocation ? toolbarExtent : toolbarRoom,
            ),
          )
        : Size.zero;
    final toolbarSpace = toolbar.height > 0 && !toolbarByLocation
        ? toolbar.height + gap
        : 0.0;
    final spaceBelowToolbar = available - toolbarSpace - controls.height;
    final status = measure(
      DiscoverOverlay.status,
      math.max(
        0.0,
        spaceBelowToolbar - (toolbarSpace > 0 ? 2 * gap + controlsGap : 0),
      ),
    );
    final statusGap = status.height > 0 ? gap : 0.0;
    final cardBudget = math.max(
      0.0,
      spaceBelowToolbar - controlsGap - status.height - statusGap - gap,
    );
    final cards = measure(
      DiscoverOverlay.cards,
      split ? math.max(0.0, size.height - 2 * gap) : cardBudget,
    );
    final cardsTop = size.height - cards.height - (cards.height > 0 ? gap : 0);
    final statusTop =
        (split ? size.height - gap : cardsTop) - status.height - statusGap;
    final controlsTop = statusTop - controls.height - controlsGap;
    position(DiscoverOverlay.cards, cardsTop);
    position(DiscoverOverlay.status, statusTop);
    position(DiscoverOverlay.controls, controlsTop);

    if (hasChild(DiscoverOverlay.mapToolbar)) {
      final endInset =
          mapControlMargin +
          (toolbarByLocation ? toolbarExtent + AppSpacing.sm : 0);
      final left =
          leftOf(DiscoverOverlay.controls) +
          (rtl ? endInset : panelWidth - endInset - toolbar.width);
      final top = toolbarByLocation
          ? controlsTop + (controls.height - toolbar.height) / 2
          : header.height + gap;
      positionChild(DiscoverOverlay.mapToolbar, Offset(left, top));
    }

    if (hasChild(DiscoverOverlay.locationMessage)) {
      final messageTop = header.height + 36;
      final messageWidth = math.min(
        panelWidth - 24 - (toolbarSpace > 0 ? toolbar.width + gap : 0),
        380.0,
      );
      layoutChild(
        DiscoverOverlay.locationMessage,
        BoxConstraints(
          maxWidth: math.max(0.0, messageWidth),
          maxHeight: math.max(0.0, controlsTop - messageTop - gap),
        ),
      );
      final left =
          leftOf(DiscoverOverlay.header) +
          (rtl ? panelWidth - 12 - messageWidth : 12);
      positionChild(DiscoverOverlay.locationMessage, Offset(left, messageTop));
    }
    onInsets(
      split ? 0 : header.height,
      safeBottom +
          size.height -
          (split ? math.max(cardsTop, statusTop) : statusTop),
    );
  }

  @override
  bool shouldRelayout(DiscoverOverlayLayout oldDelegate) =>
      direction != oldDelegate.direction ||
      safeBottom != oldDelegate.safeBottom;
}
