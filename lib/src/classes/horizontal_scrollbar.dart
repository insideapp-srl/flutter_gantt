/// Configures the horizontal scrollbar shown under the timeline of the
/// `Gantt` chart.
///
/// The scrollbar moves the visible range one whole day at a time and fetches
/// new data when the gesture ends.
///
/// When both `Gantt.minDate` and `Gantt.maxDate` are set, the scrollbar spans
/// that range and is hidden if the range fits in the visible window.
/// Otherwise each unbounded side extends [bufferViews] visible windows beyond
/// the current range: when a scroll ends, the range is recentred on the new
/// position, so the thumb returns to the middle and the user can keep
/// scrolling indefinitely.
class GanttHorizontalScrollbar {
  /// Whether the thumb is always shown instead of only while scrolling
  /// (default: `true`).
  final bool thumbVisibility;

  /// Whether the track is always shown (default: `true`).
  final bool trackVisibility;

  /// The thickness of the scrollbar, in logical pixels (default: 8).
  final double thickness;

  /// The number of visible windows added on each unbounded side of the scroll
  /// range (default: 3).
  final int bufferViews;

  /// Creates a [GanttHorizontalScrollbar] configuration.
  const GanttHorizontalScrollbar({
    this.thumbVisibility = true,
    this.trackVisibility = true,
    this.thickness = 8,
    this.bufferViews = 3,
  }) : assert(thickness > 0 && bufferViews >= 1);
}
