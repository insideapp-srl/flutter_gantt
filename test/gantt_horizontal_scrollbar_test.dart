import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_gantt/flutter_gantt.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Grid area: 800px (flex 1:4 of 1000px) over 20 days, so 40px a day.
const double dayWidth = 40;
const int visibleDays = 20;

class Harness {
  final GanttController controller;
  int fetches = 0;

  Harness(this.controller);
}

Future<Harness> pumpGantt(
  WidgetTester tester, {
  GanttHorizontalScrollbar? scrollbar = const GanttHorizontalScrollbar(),
  DateTime? minDate,
  DateTime? maxDate,
  TextDirection textDirection = TextDirection.ltr,
}) async {
  tester.view.physicalSize = const Size(1000, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final harness = Harness(
    GanttController(startDate: DateTime(2026, 3, 1), daysViews: visibleDays),
  );
  addTearDown(harness.controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: textDirection,
        child: Scaffold(
          body: Gantt(
            controller: harness.controller,
            minDate: minDate,
            maxDate: maxDate,
            horizontalScrollbar: scrollbar,
            activitiesAsync: (start, end, activities) async {
              harness.fetches++;
              return [
                GanttActivity(
                  key: 'a',
                  start: DateTime(2026, 3, 2),
                  end: DateTime(2026, 3, 5),
                  title: 'Activity',
                ),
              ];
            },
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  harness.fetches = 0;
  return harness;
}

Finder get scrollbarFinder => find.byType(Scrollbar);

ScrollPosition stripPosition(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(of: scrollbarFinder, matching: find.byType(Scrollable)),
    )
    .position;

/// The centre of the scrollbar thumb.
Offset thumbCenter(WidgetTester tester) {
  final rect = tester.getRect(scrollbarFinder);
  final position = stripPosition(tester);
  final content = position.maxScrollExtent + position.viewportDimension;
  final thumbLength = rect.width * position.viewportDimension / content;
  final fraction = position.pixels / position.maxScrollExtent;
  return Offset(
    rect.left + thumbLength / 2 + (rect.width - thumbLength) * fraction,
    rect.center.dy,
  );
}

void main() {
  group('Gantt.horizontalScrollbar', () {
    testWidgets('is not shown when not configured', (tester) async {
      await pumpGantt(tester, scrollbar: null);

      expect(scrollbarFinder, findsNothing);
    });

    testWidgets('starts centred on a sliding range when unbounded', (
      tester,
    ) async {
      await pumpGantt(tester);

      final position = stripPosition(tester);
      expect(position.pixels, 3 * visibleDays * dayWidth);
      expect(position.maxScrollExtent, 6 * visibleDays * dayWidth);
    });

    testWidgets('dragging the thumb moves the dates and fetches once', (
      tester,
    ) async {
      final harness = await pumpGantt(tester);
      final before = harness.controller.startDate;

      await tester.dragFrom(thumbCenter(tester), const Offset(100, 0));
      await tester.pumpAndSettle();

      expect(harness.controller.startDate.isAfter(before), isTrue);
      expect(harness.fetches, 1);
      // The range is recentred on the new start date.
      expect(stripPosition(tester).pixels, 3 * visibleDays * dayWidth);
    });

    testWidgets('follows changes made through the controller', (tester) async {
      final harness = await pumpGantt(
        tester,
        minDate: DateTime(2026, 1, 1),
        maxDate: DateTime(2026, 12, 31),
      );
      final before = stripPosition(tester).pixels;

      harness.controller.next(days: 5, fetchData: false);
      await tester.pumpAndSettle();

      expect(stripPosition(tester).pixels, before + 5 * dayWidth);
    });

    testWidgets('spans minDate..maxDate and stops at maxDate', (tester) async {
      final harness = await pumpGantt(
        tester,
        minDate: DateTime(2026, 2, 1),
        maxDate: DateTime(2026, 4, 30),
      );

      final position = stripPosition(tester);
      // 2026-03-01 is 28 days after minDate.
      expect(position.pixels, 28 * dayWidth);
      // 89 days in the range, 20 visible.
      expect(position.maxScrollExtent, (89 - visibleDays) * dayWidth);

      await tester.dragFrom(thumbCenter(tester), const Offset(800, 0));
      await tester.pumpAndSettle();

      expect(harness.controller.startDate, DateTime.utc(2026, 4, 11));
    });

    testWidgets('keeps the list and the grid rows aligned at the bottom', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1000, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = GanttController(
        startDate: DateTime(2026, 3, 1),
        daysViews: visibleDays,
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Gantt(
              controller: controller,
              horizontalScrollbar: const GanttHorizontalScrollbar(),
              activities: List.generate(
                40,
                (i) => GanttActivity(
                  key: 'a$i',
                  start: DateTime(2026, 3, 2),
                  end: DateTime(2026, 3, 5),
                  title: 'Activity $i',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.text('Activity 0').first, const Offset(0, -5000));
      await tester.pumpAndSettle();

      final titles = find.text('Activity 39');
      expect(titles, findsNWidgets(2));
      expect(
        tester.getCenter(titles.first).dy,
        closeTo(tester.getCenter(titles.last).dy, 1),
      );
    });

    testWidgets('is hidden when the bounded range fits the window', (
      tester,
    ) async {
      final harness = await pumpGantt(
        tester,
        minDate: DateTime(2026, 3, 1),
        maxDate: DateTime(2026, 3, 10),
      );

      expect(scrollbarFinder, findsNothing);
      expect(harness.controller.startDate, DateTime.utc(2026, 3, 1));
    });
  });

  group('Gantt wheel scrolling', () {
    Future<void> scroll(WidgetTester tester, Offset delta) async {
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      pointer.hover(const Offset(600, 300));
      await tester.sendEventToBinding(pointer.scroll(delta));
      await tester.pump();
    }

    testWidgets('horizontal wheel moves whole days and fetches once', (
      tester,
    ) async {
      final harness = await pumpGantt(tester, scrollbar: null);

      await scroll(tester, const Offset(3 * dayWidth, 0));
      await scroll(tester, const Offset(dayWidth / 2, 0));

      expect(harness.controller.startDate, DateTime.utc(2026, 3, 4));
      expect(harness.fetches, 0);

      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(harness.fetches, 1);
    });

    testWidgets('shift + vertical wheel scrolls horizontally', (tester) async {
      final harness = await pumpGantt(tester, scrollbar: null);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await scroll(tester, const Offset(0, 2 * dayWidth));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);

      expect(harness.controller.startDate, DateTime.utc(2026, 3, 3));
      await tester.pumpAndSettle(const Duration(milliseconds: 300));
    });

    testWidgets('vertical wheel does not move the dates', (tester) async {
      final harness = await pumpGantt(tester, scrollbar: null);

      await scroll(tester, const Offset(0, 5 * dayWidth));
      await tester.pumpAndSettle(const Duration(milliseconds: 300));

      expect(harness.controller.startDate, DateTime.utc(2026, 3, 1));
      expect(harness.fetches, 0);
    });

    testWidgets('is inverted in RTL', (tester) async {
      final harness = await pumpGantt(
        tester,
        scrollbar: null,
        textDirection: TextDirection.rtl,
      );

      await scroll(tester, const Offset(2 * dayWidth, 0));

      expect(harness.controller.startDate, DateTime.utc(2026, 2, 27));
      await tester.pumpAndSettle(const Duration(milliseconds: 300));
    });

    testWidgets('respects the bounds', (tester) async {
      final harness = await pumpGantt(
        tester,
        scrollbar: null,
        minDate: DateTime(2026, 2, 28),
      );

      await scroll(tester, const Offset(-5 * dayWidth, 0));

      expect(harness.controller.startDate, DateTime.utc(2026, 2, 28));
      await tester.pumpAndSettle(const Duration(milliseconds: 300));
    });

    testWidgets('trackpad horizontal pan moves the dates', (tester) async {
      final harness = await pumpGantt(tester, scrollbar: null);

      final gesture = await tester.createGesture(
        kind: PointerDeviceKind.trackpad,
      );
      await gesture.panZoomStart(const Offset(600, 300));
      for (var i = 1; i <= 10; i++) {
        await gesture.panZoomUpdate(
          const Offset(600, 300),
          pan: Offset(-i * dayWidth / 2, 0),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.panZoomEnd();
      await tester.pumpAndSettle();

      expect(
        harness.controller.startDate.isAfter(DateTime.utc(2026, 3, 1)),
        isTrue,
      );
      expect(harness.fetches, 1);
    });
  });
}
