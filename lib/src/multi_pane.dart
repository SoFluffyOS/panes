import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:panes/src/pane_controller.dart';
import 'package:panes/src/pane_size.dart';
import 'package:panes/src/pane_theme.dart';
import 'package:panes/src/resizer.dart';

/// Builder function for creating the widget content of a pane.
typedef PaneBuilder = Widget Function(
  BuildContext context,
  String paneId,
  double animationProgress,
);

/// A widget that displays multiple resizable panes in a row or column.
///
/// It listens to a [PaneController] for changes in pane sizes and visibility.
class MultiPane extends StatefulWidget {
  /// The direction of the layout (horizontal or vertical).
  final Axis direction;

  /// The controller that manages the state of the panes.
  final PaneController controller;

  /// The builder used to create the widget for each pane.
  final PaneBuilder paneBuilder;

  /// The duration of the animation when panes are resized or toggled.
  ///
  /// Panes change size at once when [MediaQueryData.disableAnimations] is
  /// set, as it is when the platform asks to reduce motion.
  final Duration animationDuration;

  /// The curve of the animation when panes are resized or toggled.
  final Curve animationCurve;

  /// Creates a [MultiPane].
  const MultiPane({
    super.key,
    required this.direction,
    required this.controller,
    required this.paneBuilder,
    this.animationDuration = const Duration(milliseconds: 250),
    this.animationCurve = Curves.easeInOut,
  });

  @override
  State<MultiPane> createState() => _MultiPaneState();
}

class _MultiPaneState extends State<MultiPane> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_rebuild);
  }

  @override
  void didUpdateWidget(MultiPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_rebuild);
      widget.controller.addListener(_rebuild);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() {
    setState(() {});
  }

  Size _containerSize = Size.zero;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _containerSize = constraints.biggest;

        // Iterate ALL entries to enable animation even for hidden ones
        final entries = widget.controller.entries;

        // Check for Maximized Pane
        if (widget.controller.maximizedPaneId case final maxId?) {
          final childWidget = widget.paneBuilder(context, maxId, 1.0);
          return SizedBox(
            width: _containerSize.width,
            height: _containerSize.height,
            child: childWidget,
          );
        }

        if (entries.isEmpty) return const SizedBox.shrink();

        final children = <Widget>[];

        // Get resizer thicknesses from theme
        final theme = PaneTheme.of(context);
        final resizerHitTestSize = theme.resizerHitTestThickness;
        final resizerLayoutSize = theme.resizerThickness;

        // Use controller's isResizing state
        final isResizing = widget.controller.isResizing;
        final reducesMotion =
            MediaQuery.maybeDisableAnimationsOf(context) ?? false;
        final duration = isResizing || reducesMotion
            ? Duration.zero
            : widget.animationDuration;

        for (int i = 0; i < entries.length; i++) {
          final entry = entries[i];
          final isVisible = widget.controller.isVisible(entry.id);

          // Determine effective size (visual)
          double? pixelSize = widget.controller.getVisualPixelSize(entry.id);
          double? fractionalSize = widget.controller.getFractionalSize(
            entry.id,
          );

          PaneSize effectiveSize;
          if (pixelSize != null) {
            effectiveSize = PaneSize.pixel(pixelSize);
          } else if (fractionalSize != null) {
            effectiveSize = PaneSize.fraction(fractionalSize);
          } else {
            effectiveSize = entry.initialSize;
          }

          Widget wrappedChild = switch (effectiveSize) {
            PaneSizePixel(:final pixels) => TweenAnimationBuilder<double>(
                tween: Tween<double>(end: isVisible ? pixels : 0.0),
                duration: duration,
                curve: widget.animationCurve,
                builder: (context, currentSize, child) {
                  final progress = pixels > 0 ? (currentSize / pixels) : 0.0;
                  final childWidget =
                      widget.paneBuilder(context, entry.id, progress);

                  return SizedBox(
                    width: widget.direction == Axis.horizontal
                        ? currentSize
                        : null,
                    height:
                        widget.direction == Axis.vertical ? currentSize : null,
                    child: SingleChildScrollView(
                      scrollDirection: widget.direction,
                      physics: const NeverScrollableScrollPhysics(),
                      child: SizedBox(
                        width:
                            widget.direction == Axis.horizontal ? pixels : null,
                        height:
                            widget.direction == Axis.vertical ? pixels : null,
                        child: childWidget,
                      ),
                    ),
                  );
                },
              ),
            PaneSizeFraction(:final fraction) => isVisible
                ? Expanded(
                    flex:
                        ((fraction.isNaN || fraction.isInfinite || fraction < 0
                                    ? 0
                                    : fraction) *
                                100)
                            .toInt(),
                    child: widget.paneBuilder(context, entry.id, 1.0),
                  )
                : const SizedBox.shrink(),
          };

          children.add(wrappedChild);

          // Add resizer if not last
          if (i < entries.length - 1) {
            final nextEntry = entries[i + 1];
            final nextVisible = widget.controller.isVisible(nextEntry.id);

            // Resizer is visible if:
            // 1. Both adjacent panes are visible, OR
            // 2. We're actively resizing (to support drag-to-reveal), OR
            // 3. One pane is hidden with autoHide (edge drag to reveal)
            final bool edgeDragReveal = (entry.autoHide && !isVisible) ||
                (nextEntry.autoHide && !nextVisible);

            bool resizerVisible =
                (isVisible && nextVisible) || isResizing || edgeDragReveal;

            children.add(
              TweenAnimationBuilder<double>(
                duration: duration,
                curve: widget.animationCurve,
                tween:
                    Tween<double>(end: resizerVisible ? resizerLayoutSize : 0),
                builder: (context, currentLayoutSize, child) {
                  return ResizerWrapper(
                    direction: widget.direction,
                    layoutSize: currentLayoutSize,
                    hitTestSize: resizerVisible ? resizerHitTestSize : 0.0,
                    child: Resizer(
                      direction: widget.direction,
                      onResize: (delta) {
                        _handleResize(
                          entry.id,
                          nextEntry.id,
                          delta,
                          resizerLayoutSize, // Pass target size for calculating space
                        );
                      },
                      onResizeStart: () {
                        widget.controller.beginResize(
                          entry.id,
                          adjacentPaneId: nextEntry.id,
                        );
                      },
                      onResizeEnd: () {
                        widget.controller.endResize(
                          entry.id,
                          adjacentPaneId: nextEntry.id,
                        );
                      },
                      onDoubleTap: () {
                        widget.controller.resetSize(entry.id);
                        widget.controller.resetSize(nextEntry.id);
                      },
                    ),
                  );
                },
              ),
            );
          }
        }

        return PaneFlex(
          direction: widget.direction,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        );
      },
    );
  }

  void _handleResize(
    String paneId,
    String adjacentPaneId,
    double delta,
    double resizerLayoutSize,
  ) {
    final containerSize = widget.direction == Axis.horizontal
        ? _containerSize.width
        : _containerSize.height;

    widget.controller.resize(
      paneId: paneId,
      delta: delta,
      containerSize: containerSize,
      resizerThickness: resizerLayoutSize,
      adjacentPaneId: adjacentPaneId,
    );
  }
}

/// A [Flex] layout that prioritizes [ResizerWrapper] children in hit-testing
/// and paints them above adjacent panes.
///
/// In a standard [Row], [Column], or [Flex], a pane placed after a
/// [ResizerWrapper] is hit-tested before the resizer and painted on top of it,
/// which cuts off half of the resizer's expanded hit area and clips any hover
/// effect that extends past `layoutSize`.
///
/// Use [PaneFlex] when building custom split views with [ResizerWrapper] and
/// [Resizer] so thin or zero-space resizers remain easy to grab from both sides.
class PaneFlex extends Flex {
  /// Creates a [PaneFlex].
  const PaneFlex({
    super.key,
    required super.direction,
    super.mainAxisAlignment,
    super.mainAxisSize,
    super.crossAxisAlignment,
    super.textDirection,
    super.verticalDirection,
    super.textBaseline,
    super.clipBehavior,
    super.children,
  });

  @override
  RenderFlex createRenderObject(BuildContext context) {
    return _RenderPaneFlex(
      direction: direction,
      mainAxisAlignment: mainAxisAlignment,
      mainAxisSize: mainAxisSize,
      crossAxisAlignment: crossAxisAlignment,
      textDirection: getEffectiveTextDirection(context),
      verticalDirection: verticalDirection,
      textBaseline: textBaseline,
      clipBehavior: clipBehavior,
    );
  }
}

class _RenderPaneFlex extends RenderFlex {
  _RenderPaneFlex({
    super.direction,
    super.mainAxisAlignment,
    super.mainAxisSize,
    super.crossAxisAlignment,
    super.textDirection,
    super.verticalDirection,
    super.textBaseline,
    super.clipBehavior,
  });

  @override
  void defaultPaint(PaintingContext context, Offset offset) {
    // Paint panes first so resizer hover/glow overlays paint cleanly on top.
    RenderBox? child = firstChild;
    while (child != null) {
      final childParentData = child.parentData! as FlexParentData;
      if (child is! _RenderResizerWrapper) {
        context.paintChild(child, childParentData.offset + offset);
      }
      child = childParentData.nextSibling;
    }
    child = firstChild;
    while (child != null) {
      final childParentData = child.parentData! as FlexParentData;
      if (child is _RenderResizerWrapper) {
        context.paintChild(child, childParentData.offset + offset);
      }
      child = childParentData.nextSibling;
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    // Hit-test resizers before panes so expanded hit areas work symmetrically
    // on both sides of thin or zero-space dividers.
    RenderBox? child = lastChild;
    while (child != null) {
      final childParentData = child.parentData! as FlexParentData;
      if (child is _RenderResizerWrapper) {
        final isHit = result.addWithPaintOffset(
          offset: childParentData.offset,
          position: position,
          hitTest: (BoxHitTestResult result, Offset transformed) {
            return child!.hitTest(result, position: transformed);
          },
        );
        if (isHit) return true;
      }
      child = childParentData.previousSibling;
    }

    child = lastChild;
    while (child != null) {
      final childParentData = child.parentData! as FlexParentData;
      if (child is! _RenderResizerWrapper) {
        final isHit = result.addWithPaintOffset(
          offset: childParentData.offset,
          position: position,
          hitTest: (BoxHitTestResult result, Offset transformed) {
            return child!.hitTest(result, position: transformed);
          },
        );
        if (isHit) return true;
      }
      child = childParentData.previousSibling;
    }

    return false;
  }
}

/// A wrapper around a child that sizes itself to [layoutSize] in the layout
/// axis while laying out and hit-testing its child at [hitTestSize] centered
/// on the layout bounds.
///
/// Pair with [PaneFlex] (used automatically by [MultiPane]) so adjacent panes
/// do not swallow the trailing half of the expanded hit area or paint over
/// resizer hover visuals.
class ResizerWrapper extends SingleChildRenderObjectWidget {
  final Axis direction;
  final double layoutSize;
  final double hitTestSize;

  const ResizerWrapper({
    super.key,
    required this.direction,
    required this.layoutSize,
    required this.hitTestSize,
    required super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderResizerWrapper(
        direction: direction,
        layoutSize: layoutSize,
        hitTestSize: hitTestSize,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderResizerWrapper renderObject,
  ) {
    renderObject
      ..direction = direction
      ..layoutSize = layoutSize
      ..hitTestSize = hitTestSize;
  }
}

class _RenderResizerWrapper extends RenderProxyBox {
  _RenderResizerWrapper({
    required Axis direction,
    required double layoutSize,
    required double hitTestSize,
  })  : _direction = direction,
        _layoutSize = layoutSize,
        _hitTestSize = hitTestSize;

  Axis _direction;
  Axis get direction => _direction;
  set direction(Axis value) {
    if (_direction == value) return;
    _direction = value;
    markNeedsLayout();
  }

  double _layoutSize;
  double get layoutSize => _layoutSize;
  set layoutSize(double value) {
    if (_layoutSize == value) return;
    _layoutSize = value;
    markNeedsLayout();
  }

  double _hitTestSize;
  double get hitTestSize => _hitTestSize;
  set hitTestSize(double value) {
    if (_hitTestSize == value) return;
    _hitTestSize = value;
    markNeedsLayout();
  }

  double get _effectiveHitTestSize =>
      _hitTestSize <= 0 ? 0.0 : math.max(_hitTestSize, _layoutSize);

  @override
  void performLayout() {
    final targetHitSize = _effectiveHitTestSize;
    if (child != null) {
      final childConstraints = direction == Axis.horizontal
          ? constraints.copyWith(minWidth: 0, maxWidth: targetHitSize)
          : constraints.copyWith(minHeight: 0, maxHeight: targetHitSize);
      child!.layout(childConstraints, parentUsesSize: true);
    }

    size = direction == Axis.horizontal
        ? Size(layoutSize, constraints.maxHeight)
        : Size(constraints.maxWidth, layoutSize);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null || (_hitTestSize <= 0 && _layoutSize <= 0)) return;

    final dx = direction == Axis.horizontal
        ? (layoutSize - child!.size.width) / 2
        : 0.0;
    final dy = direction == Axis.vertical
        ? (layoutSize - child!.size.height) / 2
        : 0.0;

    context.paintChild(child!, offset + Offset(dx, dy));
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final targetHitSize = _effectiveHitTestSize;
    if (targetHitSize <= 0) return false;

    final hitTestRect = direction == Axis.horizontal
        ? Rect.fromLTWH(
            (layoutSize - targetHitSize) / 2,
            0,
            targetHitSize,
            size.height,
          )
        : Rect.fromLTWH(
            0,
            (layoutSize - targetHitSize) / 2,
            size.width,
            targetHitSize,
          );

    if (hitTestRect.contains(position)) {
      if (hitTestChildren(result, position: position) ||
          hitTestSelf(position)) {
        result.add(BoxHitTestEntry(this, position));
        return true;
      }
    }
    return false;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (child != null) {
      final dx = direction == Axis.horizontal
          ? (layoutSize - child!.size.width) / 2
          : 0.0;
      final dy = direction == Axis.vertical
          ? (layoutSize - child!.size.height) / 2
          : 0.0;

      return result.addWithPaintOffset(
        offset: Offset(dx, dy),
        position: position,
        hitTest: (BoxHitTestResult result, Offset transformed) {
          return child!.hitTest(result, position: transformed);
        },
      );
    }
    return false;
  }
}
