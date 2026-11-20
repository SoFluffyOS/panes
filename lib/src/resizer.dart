import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:panes/src/pane_theme.dart';

/// A widget that handles drag events to resize panes.
class Resizer extends StatefulWidget {
  /// The direction of the resize drag.
  final Axis direction;

  /// Callback when resizing occurs with the delta in pixels.
  final ValueChanged<double> onResize;

  /// Callback when resizing starts.
  final VoidCallback? onResizeStart;

  /// Callback when resizing ends or is canceled.
  final VoidCallback? onResizeEnd;

  /// Callback when the resizer is double-tapped (e.g., to reset size).
  final VoidCallback? onDoubleTap;

  /// Optional override color for the resizer.
  final Color? color;

  /// Optional override for the visual thickness of the resizer line.
  ///
  /// Defaults to [PaneThemeData.resizerThickness] from the ambient [PaneTheme].
  final double? thickness;

  /// Optional override for the visual thickness when hovered, dragged, or
  /// focused.
  ///
  /// Defaults to [PaneThemeData.resizerHoverThickness] from the ambient
  /// [PaneTheme], falling back to [thickness].
  final double? hoverThickness;

  /// Optional override for the hit-test thickness of the resizer.
  ///
  /// Defaults to [PaneThemeData.resizerHitTestThickness] from the ambient
  /// [PaneTheme].
  final double? hitTestThickness;

  /// Optional override for the hover effect style.
  ///
  /// Defaults to [PaneThemeData.resizerHoverEffect] from the ambient
  /// [PaneTheme].
  final ResizerHoverEffect? hoverEffect;

  /// Creates a [Resizer].
  const Resizer({
    super.key,
    required this.direction,
    required this.onResize,
    this.onResizeStart,
    this.onResizeEnd,
    this.onDoubleTap,
    this.color,
    this.thickness,
    this.hoverThickness,
    this.hitTestThickness,
    this.hoverEffect,
  });

  @override
  State<Resizer> createState() => _ResizerState();
}

class _ResizerState extends State<Resizer> with SingleTickerProviderStateMixin {
  /// A short delay, then the change: passing over a resizer on the way
  /// elsewhere barely lights it.
  static const Duration _glowFadeDuration = Duration(milliseconds: 200);
  static const Curve _glowFadeCurve =
      Interval(0.25, 1.0, curve: Curves.fastOutSlowIn);
  static const double _minGlowBeamThickness = 3.0;

  /// How bright the glow is while hovered or focused, against `1.0` while
  /// pressed or dragged.
  static const double _hoverGlowLevel = 0.3;

  bool _isPressed = false;
  bool _isDragging = false;
  bool _isHovering = false;
  bool _isFocused = false;

  /// Track the start position for accurate total delta calculation.
  /// Using start position prevents drift from accumulated floating point errors.
  Offset? _startGlobalPosition;

  /// Accumulated delta reported to parent (for comparing with total).
  double _reportedDelta = 0;

  late final AnimationController _glowController;
  late final ValueNotifier<double?> _pointerAxisPosition;
  late final Map<ShortcutActivator, VoidCallback> _keyBindings;

  bool get _isActive => _isDragging || _isHovering || _isFocused;

  @override
  void initState() {
    super.initState();
    _glowController = AnimationController(
      vsync: this,
      duration: _glowFadeDuration,
    );
    _pointerAxisPosition = ValueNotifier<double?>(null);
    _keyBindings = {
      // Horizontal resizer: Left/Right arrows
      const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
          _handleKeyResize(-10, Axis.horizontal),
      const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
          _handleKeyResize(10, Axis.horizontal),
      // Vertical resizer: Up/Down arrows
      const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
          _handleKeyResize(-10, Axis.vertical),
      const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
          _handleKeyResize(10, Axis.vertical),
    };
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncGlowState(instant: true);
  }

  @override
  void didUpdateWidget(Resizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hoverEffect != widget.hoverEffect) {
      _syncGlowState(instant: true);
    }
  }

  @override
  void dispose() {
    _glowController.dispose();
    _pointerAxisPosition.dispose();
    super.dispose();
  }

  ResizerHoverEffect _resolveHoverEffect() {
    return widget.hoverEffect ?? PaneTheme.of(context).resizerHoverEffect;
  }

  double _axisCoord(Offset localPosition) {
    return widget.direction == Axis.horizontal
        ? localPosition.dy
        : localPosition.dx;
  }

  void _syncGlowState({bool instant = false}) {
    if (_resolveHoverEffect() != ResizerHoverEffect.glow) {
      if (_glowController.value != 0.0) {
        _glowController.value = 0.0;
      }
      return;
    }

    final reducesMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final target = (_isPressed || _isDragging)
        ? 1.0
        : _isActive
            ? _hoverGlowLevel
            : 0.0;

    if (instant || reducesMotion) {
      _glowController.value = target;
      return;
    }
    _glowController.animateTo(
      target,
      duration: _glowFadeDuration,
      curve: _glowFadeCurve,
    );
  }

  void _handleKeyResize(double delta, Axis keyDirection) {
    // Only respond if the key direction matches the resizer direction
    if (widget.direction == keyDirection && delta != 0) {
      widget.onResize(delta);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = PaneTheme.of(context);
    final effectiveEffect = widget.hoverEffect ?? theme.resizerHoverEffect;
    final effectiveThickness = widget.thickness ?? theme.resizerThickness;
    final isActive = _isActive;
    final visualThickness = isActive
        ? (widget.hoverThickness ??
            theme.resizerHoverThickness ??
            effectiveThickness)
        : effectiveThickness;

    // Base color from widget or theme
    final baseColor = widget.color ?? theme.resizerColor ?? Colors.grey[600]!;
    final hoverColor = theme.resizerHoverColor ?? baseColor;
    final focusedColor = theme.resizerFocusedColor ?? hoverColor;

    // Show hover color when hovering or dragging, otherwise show base color
    final effectiveColor = (_isDragging || _isHovering)
        ? hoverColor
        : (_isFocused ? focusedColor : baseColor);

    final effectiveGlowThickness = widget.hoverThickness ??
        theme.resizerHoverThickness ??
        math.max(effectiveThickness, _minGlowBeamThickness);

    final effectiveHitTestThickness = math.max(
      widget.hitTestThickness ?? theme.resizerHitTestThickness,
      math.max(
        effectiveThickness,
        effectiveEffect == ResizerHoverEffect.glow
            ? effectiveGlowThickness
            : visualThickness,
      ),
    );

    // Inner line should also be transparent if base color is transparent
    final innerLineColor = baseColor == Colors.transparent
        ? ((_isDragging || _isHovering || _isFocused)
            ? effectiveColor.withValues(alpha: 0.5)
            : Colors.transparent)
        : (widget.color?.withValues(alpha: 0.5) ??
            theme.resizerColor?.withValues(alpha: 0.5) ??
            Colors.grey[800]);

    final Widget visualChild;
    if (effectiveEffect == ResizerHoverEffect.glow) {
      final glowColor = (_isFocused && !_isHovering && !_isDragging)
          ? focusedColor
          : hoverColor;

      visualChild = SizedBox(
        width: widget.direction == Axis.horizontal
            ? effectiveHitTestThickness
            : double.infinity,
        height: widget.direction == Axis.vertical
            ? effectiveHitTestThickness
            : double.infinity,
        child: CustomPaint(
          painter: _ResizerGlowPainter(
            direction: widget.direction,
            baseColor: baseColor,
            innerLineColor: baseColor == Colors.transparent
                ? Colors.transparent
                : innerLineColor,
            glowColor: glowColor,
            baseThickness: effectiveThickness,
            glowThickness: effectiveGlowThickness,
            fadeAnimation: _glowController,
            pointerPosition: _pointerAxisPosition,
          ),
        ),
      );
    } else {
      visualChild = Container(
        // Hit-test area (transparent)
        width: widget.direction == Axis.horizontal
            ? effectiveHitTestThickness
            : double.infinity,
        height: widget.direction == Axis.vertical
            ? effectiveHitTestThickness
            : double.infinity,
        color: Colors.transparent,
        child: Center(
          child: Container(
            // Visual Line
            width: widget.direction == Axis.horizontal
                ? visualThickness
                : double.infinity,
            height: widget.direction == Axis.vertical
                ? visualThickness
                : double.infinity,
            color: effectiveColor,
            child: Center(
              child: Container(
                // Optional inner line
                width:
                    widget.direction == Axis.horizontal ? 1 : double.infinity,
                height: widget.direction == Axis.vertical ? 1 : double.infinity,
                color: innerLineColor,
              ),
            ),
          ),
        ),
      );
    }

    return CallbackShortcuts(
      bindings: _keyBindings,
      child: FocusableActionDetector(
        onShowFocusHighlight: (focused) {
          setState(() => _isFocused = focused);
          _syncGlowState();
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onDoubleTap?.call(),
          ),
        },
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        child: MouseRegion(
          cursor: widget.direction == Axis.horizontal
              ? SystemMouseCursors.resizeColumn
              : SystemMouseCursors.resizeRow,
          onEnter: (event) {
            _pointerAxisPosition.value = _axisCoord(event.localPosition);
            setState(() => _isHovering = true);
            _syncGlowState();
          },
          onHover: (event) {
            _pointerAxisPosition.value = _axisCoord(event.localPosition);
          },
          onExit: (_) {
            setState(() => _isHovering = false);
            _syncGlowState();
          },
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            dragStartBehavior: DragStartBehavior.down,
            onPanDown: (details) {
              _pointerAxisPosition.value = _axisCoord(details.localPosition);
              setState(() => _isPressed = true);
              _syncGlowState();
            },
            onPanStart: (details) {
              _pointerAxisPosition.value = _axisCoord(details.localPosition);
              setState(() => _isDragging = true);
              _syncGlowState();
              _startGlobalPosition = details.globalPosition;
              _reportedDelta = 0;
              widget.onResizeStart?.call();
            },
            onPanEnd: (_) {
              setState(() {
                _isPressed = false;
                _isDragging = false;
              });
              _syncGlowState();
              _startGlobalPosition = null;
              _reportedDelta = 0;
              widget.onResizeEnd?.call();
            },
            onPanCancel: () {
              setState(() {
                _isPressed = false;
                _isDragging = false;
              });
              _syncGlowState();
              _startGlobalPosition = null;
              _reportedDelta = 0;
              widget.onResizeEnd?.call();
            },
            onPanUpdate: (details) {
              _pointerAxisPosition.value = _axisCoord(details.localPosition);
              final currentGlobal = details.globalPosition;
              final startGlobal = _startGlobalPosition ?? currentGlobal;

              // Calculate total delta from start position (more accurate than
              // accumulating incremental deltas, prevents floating point drift)
              final totalDelta = widget.direction == Axis.horizontal
                  ? currentGlobal.dx - startGlobal.dx
                  : currentGlobal.dy - startGlobal.dy;

              // Calculate incremental delta to report (difference from what
              // we've already reported ensures no updates are lost)
              final incrementalDelta = totalDelta - _reportedDelta;
              _reportedDelta = totalDelta;

              if (incrementalDelta != 0) {
                widget.onResize(incrementalDelta);
              }
            },
            onDoubleTap: widget.onDoubleTap,
            child: visualChild,
          ),
        ),
      ),
    );
  }
}

/// Paints the idle resizer line plus a light along it, brightest at the
/// pointer and fading to nothing at both ends.
class _ResizerGlowPainter extends CustomPainter {
  final Axis direction;
  final Color baseColor;
  final Color? innerLineColor;
  final Color glowColor;
  final double baseThickness;
  final double glowThickness;
  final Animation<double> fadeAnimation;
  final ValueListenable<double?> pointerPosition;

  _ResizerGlowPainter({
    required this.direction,
    required this.baseColor,
    required this.innerLineColor,
    required this.glowColor,
    required this.baseThickness,
    required this.glowThickness,
    required this.fadeAnimation,
    required this.pointerPosition,
  }) : super(repaint: Listenable.merge([fadeAnimation, pointerPosition]));

  @override
  void paint(Canvas canvas, Size size) {
    final isVerticalLine = direction == Axis.horizontal;
    final axisLength = isVerticalLine ? size.height : size.width;
    final crossLength = isVerticalLine ? size.width : size.height;
    final crossCenter = crossLength / 2;

    if (axisLength <= 0) return;

    // 1. Base idle divider line.
    if (baseThickness > 0 && baseColor.a > 0) {
      final baseRect = isVerticalLine
          ? Rect.fromCenter(
              center: Offset(crossCenter, axisLength / 2),
              width: baseThickness,
              height: axisLength,
            )
          : Rect.fromCenter(
              center: Offset(axisLength / 2, crossCenter),
              width: axisLength,
              height: baseThickness,
            );
      canvas.drawRect(baseRect, Paint()..color = baseColor);

      final inner = innerLineColor;
      if (inner != null && inner.a > 0) {
        final innerRect = isVerticalLine
            ? Rect.fromCenter(
                center: Offset(crossCenter, axisLength / 2),
                width: math.min(1.0, baseThickness),
                height: axisLength,
              )
            : Rect.fromCenter(
                center: Offset(axisLength / 2, crossCenter),
                width: axisLength,
                height: math.min(1.0, baseThickness),
              );
        canvas.drawRect(innerRect, Paint()..color = inner);
      }
    }

    // 2. Light along the whole resizer, brightest at the pointer and fading
    // in a straight line to nothing at both ends.
    final intensity = fadeAnimation.value.clamp(0.0, 1.0);
    if (intensity <= 0.001 || glowColor.a <= 0) return;

    final lineHalfWidth = glowThickness / 2;
    if (lineHalfWidth <= 0) return;

    final pointer = pointerPosition.value ?? (axisLength / 2);
    final peak = (pointer / axisLength).clamp(0.05, 0.95);
    final lineRect = isVerticalLine
        ? Rect.fromLTRB(crossCenter - lineHalfWidth, 0,
            crossCenter + lineHalfWidth, size.height)
        : Rect.fromLTRB(0, crossCenter - lineHalfWidth, size.width,
            crossCenter + lineHalfWidth);
    final end = isVerticalLine ? Offset(0, size.height) : Offset(size.width, 0);
    final edgeColor = glowColor.withValues(alpha: 0);
    final peakColor = glowColor.withValues(alpha: glowColor.a * intensity);

    final paint = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        end,
        [edgeColor, peakColor, edgeColor],
        [0.0, peak, 1.0],
      );
    canvas.drawRect(lineRect, paint);
  }

  @override
  bool shouldRepaint(_ResizerGlowPainter oldDelegate) {
    return oldDelegate.direction != direction ||
        oldDelegate.baseColor != baseColor ||
        oldDelegate.innerLineColor != innerLineColor ||
        oldDelegate.glowColor != glowColor ||
        oldDelegate.baseThickness != baseThickness ||
        oldDelegate.glowThickness != glowThickness ||
        oldDelegate.fadeAnimation != fadeAnimation ||
        oldDelegate.pointerPosition != pointerPosition;
  }
}
