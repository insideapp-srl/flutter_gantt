import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../flutter_gantt.dart';
import '../utils/datetime.dart';
import 'controller_extension.dart';

/// Callback type for activity dates changes.
typedef GanttActivityOnChangedEvent = void Function(
  GanttActivity activity,
  DateTime? start,
  DateTime? end,
);

/// Controls the state and behavior of a [Gantt] widget.
///
/// This controller manages the timeline view, activities data, and handles
/// user interactions like date range changes and activity modifications.
class GanttController extends ChangeNotifier {
  DateTime _startDate;
  List<GanttActivity> _activities = [];
  List<GantDateHoliday> _holidays = [];
  int? _daysViews;
  DateTime? _minDate;
  DateTime? _maxDate;
  final List<GanttActivityOnChangedEvent> _onActivityChangedListeners = [];
  double _gridWidth = 0;
  List<DateTime> _highlightedDates = [];
  bool _enableDraggable = true;
  bool _allowParentIndependentDateMovement = false;
  Duration _dragStartDelay;

  late GanttTheme _theme;

  GanttTheme get theme => _theme;

  set theme(GanttTheme value) => setTheme(value);

  /// Sets the theme, notifying the listeners only if it changed and [notify]
  /// is `true`.
  ///
  /// Pass `notify: false` while a build is in progress, e.g. from
  /// `didUpdateWidget`: the widgets that need the theme read it from the
  /// [Gantt] itself.
  void setTheme(GanttTheme value, {bool notify = true}) {
    if (value != _theme) {
      _theme = value;
      if (notify) {
        notifyListeners();
      }
    }
  }

  /// The current delay of starting drag.
  Duration get dragStartDelay => _dragStartDelay;

  /// Sets the delay of starting drag and notifies listeners if changed.
  set dragStartDelay(Duration value) {
    if (value != _dragStartDelay) {
      _dragStartDelay = value;
      notifyListeners();
    }
  }

  /// The width of the grid area, in logical pixels, set by the [Gantt]
  /// layout.
  ///
  /// Changing it changes the number of visible days, so the start date is
  /// re-clamped to [minDate]/[maxDate] without notifying the listeners: it is
  /// set during layout.
  double get gridWidth => _gridWidth;

  set gridWidth(double value) {
    _gridWidth = value;
    _startDate = _clampStartDate(_startDate);
  }

  /// The current start date of the visible range.
  DateTime get startDate => _startDate;

  /// Sets the start date and notifies listeners if changed.
  ///
  /// The value is clamped so that the visible range stays within [minDate]
  /// and [maxDate], when set.
  set startDate(DateTime value) {
    value = _clampStartDate(value.toDate);
    if (value != _startDate) {
      _startDate = value;
      notifyListeners();
    }
  }

  /// The earliest date the chart can show, or `null` for no lower bound.
  DateTime? get minDate => _minDate;

  /// Sets the lower bound, see [setDateBounds].
  set minDate(DateTime? value) =>
      setDateBounds(minDate: value, maxDate: _maxDate);

  /// The latest date the chart can show, or `null` for no upper bound.
  DateTime? get maxDate => _maxDate;

  /// Sets the upper bound, see [setDateBounds].
  set maxDate(DateTime? value) =>
      setDateBounds(minDate: _minDate, maxDate: value);

  /// Sets both bounds of the navigable date range at once.
  ///
  /// Every change of the visible range (dragging, [next], [prev], the
  /// scrollbar, the mouse wheel or setting [startDate]) keeps the visible
  /// days within [minDate] and [maxDate]. When the bounded range is shorter
  /// than the visible window, the chart starts at [minDate]. A `null` bound
  /// leaves that side unbounded.
  ///
  /// The current start date is re-clamped; listeners are notified if anything
  /// changed and [notify] is `true`. No data is fetched: call [fetch] if the
  /// start date moved.
  void setDateBounds({
    DateTime? minDate,
    DateTime? maxDate,
    bool notify = true,
  }) {
    final min = minDate?.toDate;
    final max = maxDate?.toDate;
    assert(
      min == null || max == null || !max.isBefore(min),
      'maxDate must not be before minDate',
    );
    if (min == _minDate && max == _maxDate) return;
    _minDate = min;
    _maxDate = max;
    _startDate = _clampStartDate(_startDate);
    if (notify) {
      notifyListeners();
    }
  }

  /// Clamps a start date so that the visible days stay within the bounds.
  DateTime _clampStartDate(DateTime value) {
    final visibleDays = math.max(internalDaysViews, 1);
    final max = _maxDate;
    if (max != null) {
      final latest = max.subtractDays(visibleDays - 1);
      if (value.isAfter(latest)) value = latest;
    }
    final min = _minDate;
    if (min != null && value.isBefore(min)) value = min;
    return value;
  }

  /// The list of activities in the Gantt chart.
  List<GanttActivity> get activities => _activities;

  /// Sets the activities list and optionally notifies listeners.
  void setActivities(List<GanttActivity> value, {bool notify = true}) {
    if (value != _activities) {
      _activities = value;
      if (notify) {
        notifyListeners();
      }
    }
  }

  /// The list of holidays in the Gantt chart.
  List<GantDateHoliday> get holidays => _holidays;

  /// Sets the holidays list and optionally notifies listeners.
  void setHolidays(List<GantDateHoliday> value, {bool notify = true}) {
    if (value != _holidays) {
      _holidays = value;
      if (notify) {
        notifyListeners();
      }
    }
  }

  /// The list of highlighted dates in the Gantt chart.
  List<DateTime> get highlightedDates => _highlightedDates;

  /// Sets the highlighted dates list and optionally notifies listeners.
  void setHighlightedDates(List<DateTime> value, {bool notify = true}) {
    if (value != _highlightedDates) {
      _highlightedDates = value;
      if (notify) {
        notifyListeners();
      }
    }
  }

  /// Return if a date has to be highlighted.
  bool dateToHighlight(DateTime date) =>
      _highlightedDates.map((e) => e.toDate).contains(date.toDate) == true ||
      _highlightedDates.map((e) => e.toDate).contains(date.addDays(1).toDate) ==
          true;

  /// The enable draggable value.
  bool get enableDraggable => _enableDraggable;

  /// Sets the enable draggable value.
  set enableDraggable(bool value) {
    if (value != _enableDraggable) {
      _enableDraggable = value;
      notifyListeners();
    }
  }

  /// The allow parent independent date movement value.
  bool get allowParentIndependentDateMovement =>
      _allowParentIndependentDateMovement;

  /// Sets the allow parent independent date movement value.
  set allowParentIndependentDateMovement(bool value) {
    if (value != _allowParentIndependentDateMovement) {
      _allowParentIndependentDateMovement = value;
      notifyListeners();
    }
  }

  /// The number of days currently visible in the chart, if null will be calculated automatically
  int? get daysViews => _daysViews;

  /// Sets the number of visible days and notifies listeners if changed, if set to null will be calculated automatically
  set daysViews(int? value) {
    if (value != _daysViews) {
      _daysViews = value;
      _startDate = _clampStartDate(_startDate);
      notifyListeners();
    }
  }

  /// Moves the view forward by [days] and optionally fetches new data.
  ///
  /// [days] - Number of days to move forward (default: 1)
  /// [fetchData] - Whether to trigger data fetch (default: true)
  void next({int days = 1, bool fetchData = true}) =>
      _addStartDate(days: -days, fetchData: fetchData);

  /// Moves the view backward by [days] and optionally fetches new data.
  ///
  /// [days] - Number of days to move backward (default: 1)
  /// [fetchData] - Whether to trigger data fetch (default: true)
  void prev({int days = 1, bool fetchData = true}) =>
      _addStartDate(days: days, fetchData: fetchData);

  void _addStartDate({int days = 1, bool fetchData = true}) {
    startDate = startDate.subtract(Duration(days: days));
    if (fetchData) {
      fetch();
    }
  }

  /// Forces an update of the chart and fetches new data.
  void update() {
    fetch();
    notifyListeners();
  }

  bool _fetchInFlight = false;
  bool _fetchPending = false;

  final List<FutureOr<void> Function()> _fetchListener =
      <FutureOr<void> Function()>[];

  /// Adds a listener to be called when data needs to be fetched.
  void addFetchListener(FutureOr<void> Function() fn) => _fetchListener.add(fn);

  /// Removes a fetch listener.
  void removeFetchListener(FutureOr<void> Function() fn) =>
      _fetchListener.remove(fn);

  /// Removes all fetch listeners.
  ///
  /// Clears the list in one go: removing the listeners one by one while
  /// iterating over it threw a [ConcurrentModificationError] as soon as one
  /// was registered, e.g. on [dispose] while a [Gantt] was still mounted.
  void removeAllFetchListener() => _fetchListener.clear();

  /// Notifies all fetch listeners to load new data.
  ///
  /// If a fetch is already in flight, this does not start a second one in
  /// parallel — it just marks that another fetch is needed and returns.
  /// Once the running fetch completes, it immediately re-runs exactly once
  /// more, picking up whatever changed in the meantime. This guarantees at
  /// most one fetch in flight at any time, so a slower/older fetch can never
  /// overwrite a faster/newer one — there is nothing left to race against.
  ///
  /// A listener that throws is reported through [FlutterError.reportError]: it
  /// neither skips the remaining listeners nor leaves the controller unable to
  /// fetch again.
  void fetch() {
    if (_fetchInFlight) {
      _fetchPending = true;
      return;
    }
    unawaited(_runFetch());
  }

  Future<void> _runFetch() async {
    _fetchInFlight = true;
    try {
      // Iterate over a snapshot: listeners may be added or removed while this
      // loop is suspended on an await (a Gantt widget being disposed mid-fetch
      // removes its own listener), which would otherwise throw a
      // ConcurrentModificationError.
      for (final fn in List<FutureOr<void> Function()>.of(_fetchListener)) {
        try {
          await Future.sync(fn);
        } catch (error, stackTrace) {
          // A listener that throws must not abort the remaining listeners nor
          // leave the controller wedged, but the failure still has to surface.
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: error,
              stack: stackTrace,
              library: 'flutter_gantt',
              context: ErrorDescription(
                'while running a GanttController fetch listener',
              ),
            ),
          );
        }
      }
    } finally {
      _fetchInFlight = false;
    }
    if (_fetchPending) {
      _fetchPending = false;
      unawaited(_runFetch());
    }
  }

  @override
  void dispose() {
    removeAllFetchListener();
    super.dispose();
  }

  /// Creates a [GanttController] with optional start date.
  ///
  /// If no [startDate] is provided, defaults to 30 days before today.
  /// [minDate] and [maxDate] bound the navigable range, see [setDateBounds].
  GanttController({
    DateTime? startDate,
    this._daysViews,
    this._dragStartDelay = kLongPressTimeout,
    GanttTheme? theme,
    DateTime? minDate,
    DateTime? maxDate,
  }) : assert(
         minDate == null || maxDate == null || !maxDate.isBefore(minDate),
         'maxDate must not be before minDate',
       ),
       _startDate =
           (startDate?.toDate ??
           DateTime.now().toDate.subtract(Duration(days: 30))),
       _minDate = minDate?.toDate,
       _maxDate = maxDate?.toDate,
       _theme = theme ?? GanttTheme() {
    _startDate = _clampStartDate(_startDate);
  }

  /// Adds a listener for activity dates changes.
  void addOnActivityChangedListener(GanttActivityOnChangedEvent listener) {
    _onActivityChangedListeners.add(listener);
  }

  /// Removes a listener for activity dates changes.
  void removeOnActivityChangedListener(GanttActivityOnChangedEvent listener) {
    _onActivityChangedListeners.remove(listener);
  }

  /// Gets the list of dates change listeners.
  List<GanttActivityOnChangedEvent> get onActivityChangedListeners =>
      _onActivityChangedListeners;
}
