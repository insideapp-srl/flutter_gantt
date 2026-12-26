import 'package:flutter_gantt/flutter_gantt.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GanttController date bounds', () {
    test('clamps the start date to minDate', () {
      final controller = GanttController(
        startDate: DateTime(2026, 1, 1),
        daysViews: 10,
        minDate: DateTime(2026, 1, 5),
      );

      expect(controller.startDate, DateTime.utc(2026, 1, 5));

      controller.startDate = DateTime(2025, 12, 1);
      expect(controller.startDate, DateTime.utc(2026, 1, 5));
    });

    test('keeps the visible end within maxDate', () {
      final controller = GanttController(
        startDate: DateTime(2026, 2, 10),
        daysViews: 10,
        maxDate: DateTime(2026, 1, 31),
      );

      expect(controller.startDate, DateTime.utc(2026, 1, 22));
    });

    test('starts at minDate when the range is shorter than the window', () {
      final controller = GanttController(
        startDate: DateTime(2026, 1, 3),
        daysViews: 10,
        minDate: DateTime(2026, 1, 1),
        maxDate: DateTime(2026, 1, 5),
      );

      expect(controller.startDate, DateTime.utc(2026, 1, 1));
    });

    test('next and prev stop at the bounds', () {
      final controller = GanttController(
        startDate: DateTime(2026, 1, 10),
        daysViews: 10,
        minDate: DateTime(2026, 1, 1),
        maxDate: DateTime(2026, 1, 31),
      );

      controller.prev(days: 30, fetchData: false);
      expect(controller.startDate, DateTime.utc(2026, 1, 1));

      controller.next(days: 60, fetchData: false);
      expect(controller.startDate, DateTime.utc(2026, 1, 22));
    });

    test('setDateBounds re-clamps the current start date', () {
      final controller = GanttController(
        startDate: DateTime(2026, 1, 1),
        daysViews: 10,
      );
      var notified = 0;
      controller.addListener(() => notified++);

      controller.setDateBounds(minDate: DateTime(2026, 1, 15));

      expect(controller.minDate, DateTime.utc(2026, 1, 15));
      expect(controller.startDate, DateTime.utc(2026, 1, 15));
      expect(notified, 1);
    });

    test('a wider grid re-clamps against maxDate', () {
      final controller = GanttController(
        startDate: DateTime(2026, 1, 20),
        maxDate: DateTime(2026, 1, 31),
      );

      // Grid not laid out yet: only the start day is considered visible.
      expect(controller.startDate, DateTime.utc(2026, 1, 20));

      controller.gridWidth = controller.theme.dayMinWidth * 20;
      expect(controller.startDate, DateTime.utc(2026, 1, 12));
    });
  });
}
