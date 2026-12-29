import 'package:flutter/widgets.dart';

/// Sizing modes supported by the unified [AppMap] widget.
enum MapLayoutMode { fullScreen, fullWidth, fixedSize, expandable, custom }

/// Declarative layout and sizing configuration for [AppMap].
///
/// The widget never imposes unnecessary screen dimensions on its parent;
/// screens choose the exact sizing mode, clipping, spacing, and scroll
/// embedding behavior they need.
class MapLayout {
  const MapLayout._({
    required this.mode,
    this.width,
    this.height,
    this.minHeight,
    this.maxHeight,
    this.aspectRatio,
    this.constraints,
    this.collapsedHeight = 200,
    this.expandedHeight = 420,
    this.initiallyExpanded = false,
    this.showExpandButton = true,
    this.borderRadius,
    this.clipBehavior = Clip.none,
    this.margin,
    this.padding,
    this.edgeToEdge = false,
    this.embeddedInScrollable = false,
  });

  /// Occupies the space provided by its parent (e.g., full-screen map tabs).
  const MapLayout.fullScreen({
    this.borderRadius,
    this.clipBehavior = Clip.none,
    this.margin,
    this.padding,
    this.edgeToEdge = true,
    this.embeddedInScrollable = false,
  }) : mode = MapLayoutMode.fullScreen,
       width = null,
       height = null,
       minHeight = null,
       maxHeight = null,
       aspectRatio = null,
       constraints = null,
       collapsedHeight = 200,
       expandedHeight = 420,
       initiallyExpanded = false,
       showExpandButton = false;

  /// Occupies full available width with a configurable height.
  const MapLayout.fullWidth({
    required double this.height,
    this.minHeight,
    this.maxHeight,
    this.borderRadius,
    this.clipBehavior = Clip.antiAlias,
    this.margin,
    this.padding,
    this.embeddedInScrollable = false,
  }) : mode = MapLayoutMode.fullWidth,
       width = double.infinity,
       aspectRatio = null,
       constraints = null,
       collapsedHeight = 200,
       expandedHeight = 420,
       initiallyExpanded = false,
       showExpandButton = false,
       edgeToEdge = false;

  /// Uses explicitly defined width and height.
  const MapLayout.fixedSize({
    required double this.width,
    required double this.height,
    this.borderRadius,
    this.clipBehavior = Clip.antiAlias,
    this.margin,
    this.padding,
    this.embeddedInScrollable = false,
  }) : mode = MapLayoutMode.fixedSize,
       minHeight = null,
       maxHeight = null,
       aspectRatio = null,
       constraints = null,
       collapsedHeight = 200,
       expandedHeight = 420,
       initiallyExpanded = false,
       showExpandButton = false,
       edgeToEdge = false;

  /// Smoothly expands and collapses between [collapsedHeight] and [expandedHeight].
  const MapLayout.expandable({
    this.collapsedHeight = 200,
    this.expandedHeight = 420,
    this.initiallyExpanded = false,
    this.showExpandButton = true,
    this.borderRadius,
    this.clipBehavior = Clip.antiAlias,
    this.margin,
    this.padding,
    this.embeddedInScrollable = true,
  }) : mode = MapLayoutMode.expandable,
       width = double.infinity,
       height = null,
       minHeight = null,
       maxHeight = null,
       aspectRatio = null,
       constraints = null,
       edgeToEdge = false;

  /// Accepts custom box constraints, dimensions, and/or aspect ratio.
  const MapLayout.custom({
    this.constraints,
    this.width,
    this.height,
    this.aspectRatio,
    this.minHeight,
    this.maxHeight,
    this.borderRadius,
    this.clipBehavior = Clip.antiAlias,
    this.margin,
    this.padding,
    this.edgeToEdge = false,
    this.embeddedInScrollable = false,
  }) : mode = MapLayoutMode.custom,
       collapsedHeight = 200,
       expandedHeight = 420,
       initiallyExpanded = false,
       showExpandButton = false;

  final MapLayoutMode mode;
  final double? width;
  final double? height;
  final double? minHeight;
  final double? maxHeight;
  final double? aspectRatio;
  final BoxConstraints? constraints;
  final double collapsedHeight;
  final double expandedHeight;
  final bool initiallyExpanded;
  final bool showExpandButton;
  final BorderRadius? borderRadius;
  final Clip clipBehavior;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry? padding;
  final bool edgeToEdge;
  final bool embeddedInScrollable;

  MapLayout copyWith({
    MapLayoutMode? mode,
    double? width,
    double? height,
    double? minHeight,
    double? maxHeight,
    double? aspectRatio,
    BoxConstraints? constraints,
    double? collapsedHeight,
    double? expandedHeight,
    bool? initiallyExpanded,
    bool? showExpandButton,
    BorderRadius? borderRadius,
    Clip? clipBehavior,
    EdgeInsetsGeometry? margin,
    EdgeInsetsGeometry? padding,
    bool? edgeToEdge,
    bool? embeddedInScrollable,
  }) => MapLayout._(
    mode: mode ?? this.mode,
    width: width ?? this.width,
    height: height ?? this.height,
    minHeight: minHeight ?? this.minHeight,
    maxHeight: maxHeight ?? this.maxHeight,
    aspectRatio: aspectRatio ?? this.aspectRatio,
    constraints: constraints ?? this.constraints,
    collapsedHeight: collapsedHeight ?? this.collapsedHeight,
    expandedHeight: expandedHeight ?? this.expandedHeight,
    initiallyExpanded: initiallyExpanded ?? this.initiallyExpanded,
    showExpandButton: showExpandButton ?? this.showExpandButton,
    borderRadius: borderRadius ?? this.borderRadius,
    clipBehavior: clipBehavior ?? this.clipBehavior,
    margin: margin ?? this.margin,
    padding: padding ?? this.padding,
    edgeToEdge: edgeToEdge ?? this.edgeToEdge,
    embeddedInScrollable: embeddedInScrollable ?? this.embeddedInScrollable,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MapLayout &&
          mode == other.mode &&
          width == other.width &&
          height == other.height &&
          minHeight == other.minHeight &&
          maxHeight == other.maxHeight &&
          aspectRatio == other.aspectRatio &&
          constraints == other.constraints &&
          collapsedHeight == other.collapsedHeight &&
          expandedHeight == other.expandedHeight &&
          initiallyExpanded == other.initiallyExpanded &&
          showExpandButton == other.showExpandButton &&
          borderRadius == other.borderRadius &&
          clipBehavior == other.clipBehavior &&
          margin == other.margin &&
          padding == other.padding &&
          edgeToEdge == other.edgeToEdge &&
          embeddedInScrollable == other.embeddedInScrollable;

  @override
  int get hashCode => Object.hash(
    mode,
    width,
    height,
    minHeight,
    maxHeight,
    aspectRatio,
    constraints,
    collapsedHeight,
    expandedHeight,
    initiallyExpanded,
    showExpandButton,
    borderRadius,
    clipBehavior,
    margin,
    padding,
    edgeToEdge,
    embeddedInScrollable,
  );
}
