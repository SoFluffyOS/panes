import 'dart:ui';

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
      expect(totalDelta, closeTo(30, 0.01));

      await tester.tap(find.byType(Resizer));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byType(Resizer));
      await tester.pumpAndSettle();

      expect(doubleTapped, 1);
    });
  });
}
