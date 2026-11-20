import 'dart:ui';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:panes/panes.dart';

void main() {
  group('Resizer', () {
    testWidgets('uses PaneTheme thickness and colors by default', (
      tester,
    ) async {
      const idleColor = Color(0xFF112233);
      const hoverColor = Color(0xFF445566);

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: PaneTheme(
            data: const PaneThemeData(
              resizerColor: idleColor,
              resizerHoverColor: hoverColor,
              resizerThickness: 3.0,
              resizerHitTestThickness: 10.0,
            ),
            child: SizedBox(
              width: 100,
              height: 200,
              child: Center(
                child: Resizer(
                  direction: Axis.horizontal,
                  onResize: (_) {},
                ),
              ),
            ),
          ),
        ),
      );

      final resizerRect = tester.getRect(find.byType(Resizer));
      expect(resizerRect.width, 10.0);

      final lineFinder = find.descendant(
        of: find.byType(Resizer),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.color == idleColor &&
              widget.constraints?.maxWidth == 3.0,
        ),
      );
      expect(lineFinder, findsOneWidget);

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(tester.getCenter(find.byType(Resizer)));
      await tester.pump();

      final hoveredLine = find.descendant(
        of: find.byType(Resizer),
        matching: find.byWidgetPredicate(
          (widget) => widget is Container && widget.color == hoverColor,
        ),
      );
      expect(hoveredLine, findsOneWidget);
    });

    testWidgets('honors explicit thickness even when it equals 4.0', (
      tester,
    ) async {
      const idleColor = Color(0xFF112233);

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: PaneTheme(
            data: const PaneThemeData(
              resizerColor: idleColor,
              resizerThickness: 2.0,
              resizerHitTestThickness: 12.0,
            ),
            child: SizedBox(
              width: 100,
              height: 200,
              child: Center(
                child: Resizer(
                  direction: Axis.horizontal,
                  thickness: 4.0,
                  hitTestThickness: 14.0,
                  onResize: (_) {},
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.getRect(find.byType(Resizer)).width, 14.0);

      final lineFinder = find.descendant(
        of: find.byType(Resizer),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.color == idleColor &&
              widget.constraints?.maxWidth == 4.0,
        ),
      );
      expect(lineFinder, findsOneWidget);
    });

    testWidgets('reports drag deltas and double-tap callbacks', (tester) async {
      var started = 0;
      var ended = 0;
      var doubleTapped = 0;
      var totalDelta = 0.0;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: PaneTheme(
            data: const PaneThemeData(),
            child: SizedBox(
              width: 200,
              height: 200,
              child: Center(
                child: Resizer(
                  direction: Axis.horizontal,
                  onResizeStart: () => started++,
                  onResize: (delta) => totalDelta += delta,
                  onResizeEnd: () => ended++,
                  onDoubleTap: () => doubleTapped++,
                ),
              ),
            ),
          ),
        ),
      );

      final drag = await tester.startGesture(
        tester.getCenter(find.byType(Resizer)),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveBy(const Offset(20, 0));
      await tester.pump();
      await drag.moveBy(const Offset(30, 0));
      await tester.pump();
      await drag.up();
      await tester.pump();

      expect(started, 1);
      expect(ended, 1);
      expect(totalDelta, closeTo(50, 0.01));

      await tester.tap(find.byType(Resizer));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byType(Resizer));
      await tester.pumpAndSettle();

      expect(doubleTapped, 1);
    });

    test('PaneThemeData defaults resizerHitTestThickness to at least 8.0', () {
      expect(const PaneThemeData(resizerThickness: 0.0).resizerHitTestThickness,
          8.0);
      expect(const PaneThemeData(resizerThickness: 1.0).resizerHitTestThickness,
          8.0);
      expect(const PaneThemeData(resizerThickness: 4.0).resizerHitTestThickness,
          8.0);
      expect(const PaneThemeData(resizerThickness: 8.0).resizerHitTestThickness,
          12.0);
      expect(
        const PaneThemeData(
          resizerThickness: 1.0,
          resizerHitTestThickness: 14.0,
        ).resizerHitTestThickness,
        14.0,
      );
    });

    testWidgets(
      'MultiPane hits thin 0px resizer symmetrically on both leading and trailing sides',
      (tester) async {
        var rightPaneTaps = 0;
        final controller = PaneController(
          entries: [
            PaneEntry(id: 'left', initialSize: PaneSize.pixel(200)),
            PaneEntry(id: 'right', initialSize: PaneSize.fraction(1.0)),
          ],
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: PaneTheme(
              data: const PaneThemeData(
                resizerThickness: 0.0,
                resizerHitTestThickness: 12.0,
              ),
              child: SizedBox(
                width: 500,
                height: 300,
                child: MultiPane(
                  direction: Axis.horizontal,
                  controller: controller,
                  paneBuilder: (context, id, _) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: id == 'right' ? () => rightPaneTaps++ : null,
                    child: SizedBox.expand(key: Key('pane_$id')),
                  ),
                ),
              ),
            ),
          ),
        );

        // Seam is at x = 200; hit area is [194, 206].
        // Drag starting 4px into the trailing ('right') pane (x = 204).
        final rightSideDrag = await tester.startGesture(
          const Offset(204, 150),
          kind: PointerDeviceKind.mouse,
        );
        await rightSideDrag.moveBy(const Offset(20, 0));
        await tester.pump();
        await rightSideDrag.moveBy(const Offset(30, 0));
        await rightSideDrag.up();
        await tester.pump();

        expect(controller.getPixelSize('left'), greaterThan(200));

        // Reset and drag starting 4px into the leading ('left') pane (x = 196).
        controller.resetSize('left');
        await tester.pumpAndSettle();
        expect(controller.getPixelSize('left'), isNull);

        final leftSideDrag = await tester.startGesture(
          const Offset(196, 150),
          kind: PointerDeviceKind.mouse,
        );
        await leftSideDrag.moveBy(const Offset(20, 0));
        await tester.pump();
        await leftSideDrag.moveBy(const Offset(30, 0));
        await leftSideDrag.up();
        await tester.pump();

        expect(controller.getPixelSize('left'), greaterThan(200));

        // Tapping outside the hit zone still reaches the trailing pane.
        await tester.tapAt(const Offset(280, 150));
        await tester.pumpAndSettle();
        expect(rightPaneTaps, 1);
      },
    );

    testWidgets(
      'MultiPane hits thin 1px vertical resizer symmetrically above and below seam',
      (tester) async {
        final controller = PaneController(
          entries: [
            PaneEntry(id: 'top', initialSize: PaneSize.pixel(150)),
            PaneEntry(id: 'bottom', initialSize: PaneSize.fraction(1.0)),
          ],
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: PaneTheme(
              data: const PaneThemeData(
                resizerThickness: 1.0,
                resizerHitTestThickness: 12.0,
              ),
              child: SizedBox(
                width: 400,
                height: 400,
                child: MultiPane(
                  direction: Axis.vertical,
                  controller: controller,
                  paneBuilder: (context, id, _) =>
                      SizedBox.expand(key: Key('pane_$id')),
                ),
              ),
            ),
          ),
        );

        // Seam is at y = [150, 151], centered at 150.5; hit area is [144.5, 156.5].
        // Grab 4px below the seam (inside the 'bottom' pane).
        final bottomSideDrag = await tester.startGesture(
          const Offset(200, 154),
          kind: PointerDeviceKind.mouse,
        );
        await bottomSideDrag.moveBy(const Offset(0, 20));
        await tester.pump();
        await bottomSideDrag.moveBy(const Offset(0, 25));
        await bottomSideDrag.up();
        await tester.pump();

        expect(controller.getPixelSize('top'), greaterThan(150));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'hidden non-autoHide resizer does not intercept taps on adjacent pane',
      (tester) async {
        var mainTaps = 0;
        final controller = PaneController(
          entries: [
            PaneEntry(
              id: 'left',
              initialSize: PaneSize.pixel(200),
              visible: false,
            ),
            PaneEntry(id: 'main', initialSize: PaneSize.fraction(1.0)),
          ],
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: PaneTheme(
              data: const PaneThemeData(
                resizerThickness: 4.0,
                resizerHitTestThickness: 16.0,
              ),
              child: SizedBox(
                width: 400,
                height: 300,
                child: MultiPane(
                  direction: Axis.horizontal,
                  controller: controller,
                  paneBuilder: (context, id, _) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: id == 'main' ? () => mainTaps++ : null,
                    child: SizedBox.expand(key: Key('pane_$id')),
                  ),
                ),
              ),
            ),
          ),
        );

        // Tap right near the left edge where the hidden resizer sits.
        await tester.tapAt(const Offset(2, 150));
        await tester.pump();
        expect(mainTaps, 1);
      },
    );

    testWidgets(
      'resizerHoverThickness expands visual bar on hover without shifting layout',
      (tester) async {
        const hoverColor = Color(0xFF445566);

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: PaneTheme(
              data: const PaneThemeData(
                resizerColor: Color(0xFF112233),
                resizerHoverColor: hoverColor,
                resizerThickness: 1.0,
                resizerHoverThickness: 4.0,
                resizerHitTestThickness: 12.0,
              ),
              child: SizedBox(
                width: 200,
                height: 200,
                child: PaneFlex(
                  direction: Axis.horizontal,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Expanded(child: SizedBox.expand()),
                    ResizerWrapper(
                      direction: Axis.horizontal,
                      layoutSize: 1.0,
                      hitTestSize: 12.0,
                      child: Resizer(
                        direction: Axis.horizontal,
                        onResize: (_) {},
                      ),
                    ),
                    const Expanded(child: SizedBox.expand()),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(tester.getRect(find.byType(ResizerWrapper)).width, 1.0);

        final hover = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await hover.addPointer(location: Offset.zero);
        addTearDown(hover.removePointer);
        await hover.moveTo(tester.getCenter(find.byType(ResizerWrapper)));
        await tester.pump();

        // Layout width remains 1.0, while the visual hover line expands to 4.0.
        expect(tester.getRect(find.byType(ResizerWrapper)).width, 1.0);
        final expandedLine = find.descendant(
          of: find.byType(Resizer),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Container &&
                widget.color == hoverColor &&
                widget.constraints?.maxWidth == 4.0,
          ),
        );
        expect(expandedLine, findsOneWidget);
      },
    );

    testWidgets(
      'ResizerWrapper updates child layout when hitTestSize changes dynamically',
      (tester) async {
        double hitSize = 8.0;
        late StateSetter setOuterState;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (context, setState) {
                setOuterState = setState;
                return SizedBox(
                  width: 200,
                  height: 200,
                  child: Center(
                    child: ResizerWrapper(
                      direction: Axis.horizontal,
                      layoutSize: 1.0,
                      hitTestSize: hitSize,
                      child: Resizer(
                        direction: Axis.horizontal,
                        hitTestThickness: hitSize,
                        onResize: (_) {},
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );

        expect(tester.getRect(find.byType(Resizer)).width, 8.0);

        setOuterState(() => hitSize = 18.0);
        await tester.pump();

        expect(tester.getRect(find.byType(Resizer)).width, 18.0);
      },
    );

    test('PaneThemeData glow properties support copyWith, lerp, and equality',
        () {
      const a = PaneThemeData(
        resizerHoverEffect: ResizerHoverEffect.solid,
        resizerHoverThickness: 2.0,
      );
      const b = PaneThemeData(
        resizerHoverEffect: ResizerHoverEffect.glow,
        resizerHoverThickness: 6.0,
      );

      expect(a, isNot(equals(b)));
      expect(
        a.copyWith(
          resizerHoverEffect: ResizerHoverEffect.glow,
          resizerHoverThickness: 6.0,
        ),
        equals(b),
      );

      final mid = a.lerp(b, 0.5);
      expect(mid.resizerHoverEffect, ResizerHoverEffect.glow);
      expect(mid.resizerHoverThickness, 4.0);
    });

    testWidgets(
      'ResizerHoverEffect.solid is default and glow is opt-in via PaneTheme',
      (tester) async {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: PaneTheme(
              data: const PaneThemeData(),
              child: SizedBox(
                width: 200,
                height: 300,
                child: Center(
                  child: Resizer(
                    direction: Axis.horizontal,
                    onResize: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );

        expect(
          find.descendant(
            of: find.byType(Resizer),
            matching: find.byType(CustomPaint),
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'ResizerHoverEffect.glow tracks pointer on hover and drag in both axes',
      (tester) async {
        for (final direction in [Axis.horizontal, Axis.vertical]) {
          final deltas = <double>[];

          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: PaneTheme(
                data: const PaneThemeData(
                  resizerColor: Color(0x00000000),
                  resizerHoverColor: Color(0xFF6C6CFF),
                  resizerThickness: 0.0,
                  resizerHitTestThickness: 12.0,
                  resizerHoverEffect: ResizerHoverEffect.glow,
                ),
                child: SizedBox(
                  width: 300,
                  height: 300,
                  child: Center(
                    child: Resizer(
                      direction: direction,
                      onResize: deltas.add,
                    ),
                  ),
                ),
              ),
            ),
          );

          expect(
            find.descendant(
              of: find.byType(Resizer),
              matching: find.byType(CustomPaint),
            ),
            findsOneWidget,
          );

          final rect = tester.getRect(find.byType(Resizer));
          final mouse = await tester.createGesture(
            kind: PointerDeviceKind.mouse,
          );
          await mouse.addPointer(location: Offset.zero);

          // Hover enter, move along the divider axis, then exit.
          await mouse.moveTo(rect.center);
          await tester.pumpAndSettle();

          final alongOffset = direction == Axis.horizontal
              ? Offset(rect.center.dx, rect.top + 40)
              : Offset(rect.left + 40, rect.center.dy);
          await mouse.moveTo(alongOffset);
          await tester.pump();

          await mouse.moveTo(Offset.zero);
          await tester.pumpAndSettle();
          await mouse.removePointer();

          // Dragging still reports resize deltas cleanly with glow enabled.
          final drag = await tester.startGesture(
            rect.center,
            kind: PointerDeviceKind.mouse,
          );
          final step = direction == Axis.horizontal
              ? const Offset(20, 0)
              : const Offset(0, 20);
          await drag.moveBy(step);
          await tester.pump();
          await drag.moveBy(step);
          await drag.up();
          await drag.removePointer();
          await tester.pumpAndSettle();

          expect(deltas.fold<double>(0, (a, b) => a + b), greaterThan(0));
        }
      },
    );

    testWidgets(
      'ResizerHoverEffect.glow snaps immediately when disableAnimations is true',
      (tester) async {
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: PaneTheme(
                data: const PaneThemeData(
                  resizerColor: Color(0x00000000),
                  resizerHoverColor: Color(0xFF6C6CFF),
                  resizerHoverEffect: ResizerHoverEffect.glow,
                ),
                child: SizedBox(
                  width: 200,
                  height: 200,
                  child: Center(
                    child: Resizer(
                      direction: Axis.horizontal,
                      onResize: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);

        await mouse.moveTo(tester.getCenter(find.byType(Resizer)));
        // Single pump settles immediately with no ongoing ticker frames.
        await tester.pump();
        expect(tester.binding.hasScheduledFrame, isFalse);

        await mouse.moveTo(Offset.zero);
        await tester.pump();
        expect(tester.binding.hasScheduledFrame, isFalse);
      },
    );

    testWidgets(
      'glow is faint on hover and full from the moment the pointer presses',
      (tester) async {
        const accent = Color(0xFF0870E4);
        final boundaryKey = GlobalKey();

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: RepaintBoundary(
              key: boundaryKey,
              child: PaneTheme(
                data: const PaneThemeData(
                  resizerColor: Color(0x00000000),
                  resizerHoverColor: accent,
                  resizerThickness: 4.0,
                  resizerHitTestThickness: 8.0,
                  resizerHoverEffect: ResizerHoverEffect.glow,
                ),
                child: SizedBox(
                  width: 100,
                  height: 200,
                  child: Center(
                    child: Resizer(
                      direction: Axis.horizontal,
                      onResize: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        Future<double> alphaAtCenter() async {
          final boundary = boundaryKey.currentContext?.findRenderObject();
          if (boundary is! RenderRepaintBoundary) {
            return -1;
          }
          final image = await tester.runAsync(() => boundary.toImage());
          final bytes = await tester.runAsync(
            () async => image?.toByteData(format: ImageByteFormat.rawRgba),
          );
          if (image == null || bytes == null) {
            return -1;
          }

          final center = tester.getCenter(find.byType(Resizer));
          final offset =
              (center.dy.round() * image.width + center.dx.round()) * 4;
          return bytes.getUint8(offset + 3) / 255;
        }

        final center = tester.getCenter(find.byType(Resizer));
        final mouse = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await mouse.addPointer(location: Offset.zero);
        await mouse.moveTo(center);
        await tester.pumpAndSettle();

        expect(await alphaAtCenter(), closeTo(0.3, 0.05));

        await mouse.down(center);
        await tester.pumpAndSettle();

        expect(await alphaAtCenter(), closeTo(1.0, 0.05));

        await mouse.up();
        await tester.pumpAndSettle();

        expect(await alphaAtCenter(), closeTo(0.3, 0.05));
        await mouse.removePointer();
      },
    );
  });
}
