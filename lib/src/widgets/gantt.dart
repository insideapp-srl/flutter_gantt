import 'package:linked_scroll_controller/linked_scroll_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../flutter_gantt.dart';
import 'activities_grid.dart';
import 'activities_list.dart';
import 'calendar_grid.dart';
import 'controller_extension.dart';

/// A function that converts a [DateTime] representing a month
/// into its textual representation, using the given [BuildContext].
///
/// The [BuildContext] can be used to access localization,
/// theme data, or other inherited widgets.
///
/// The returned string is typically a localized or human-readable
/// name of the month (e.g. "January", "Jan", "Gennaio").
///
/// Example:
/// ```dart
/// String monthName(BuildContext context, DateTime date) {
///   return MaterialLocalizations.of(context).formatMonthYear(date);
/// }
/// ```
typedef MonthToText = String Function(BuildContext context, DateTime date);

/// A customizable Gantt chart widget for Flutter.
///
/// Displays activities in a timeline view with configurable appearance and behavior.
/// The chart consists of three main components:
/// 1. ActivitiesList - Shows activity names on the left
/// 2. CalendarGrid - Shows date headers at the top
/// 3. ActivitiesGrid - Shows activity durations on the right
class Gantt extends StatefulWidget {
  /// The initial start date to display.
  final DateTime? startDate;

  /// The list of activities to display (mutually exclusive with [activitiesAsync]).
  final List<GanttActivity>? activities;

  /// Async function to load activities (mutually exclusive with [activities]).
  ///
  /// This function is called when the date range changes to fetch new activities.
  final Future<List<GanttActivity>> Function(
    DateTime startDate,
    DateTime endDate,
    List<GanttActivity> activities,
  )?
  activitiesAsync;

  /// The list of holidays to highlight (mutually exclusive with [holidaysAsync]).
  final List<GantDateHoliday>? holidays;

  /// Async function to load holidays (mutually exclusive with [holidays]).
  final Future<List<GantDateHoliday>> Function(
    DateTime startDate,
    DateTime endDate,
    List<GantDateHoliday> holidays,
  )?
  holidaysAsync;

  /// The theme to use for the Gantt chart.
  final GanttTheme? theme;

  /// The controller for managing Gantt chart state.
  final GanttController? controller;

  /// Callback when an activity's dates changes.
  final GanttActivityOnChangedEvent? onActivityChanged;

  /// Enable draggable cell.
  final bool enableDraggable;

  /// When set to true, this parameter enables the independent movement of a parent task within the Gantt chart, regardless of the fixed date boundaries of its child tasks.
  final bool allowParentIndependentDateMovement;

  /// The list of dates to highlight
  final List<DateTime>? highlightedDates;

  /// The flex ratio for the activities list column (default: 1).
  final int activitiesListFlex;

  /// The flex ratio for the grid area column (default: 4).
  final int gridAreaFlex;

  /// Makes the activities list column resizable by dragging its edge.
  ///
  /// If `null`, the column is not resizable and its width is driven by
  /// [activitiesListFlex] and [gridAreaFlex].
  final GanttActivitiesListWidth? activitiesListWidth;

  /// The width of the activities list column below which the actions of a row
  /// are grouped in a single "more" menu, in logical pixels.
  ///
  /// Applies to every row with more than one action, so the whole column
  /// switches together; a row with a single action keeps its button. If
  /// `null` (the default), the actions are always shown as buttons.
  ///
  /// Each menu item uses the [GanttActivityAction.tooltip] of its action as
  /// the label, so the actions of those rows need one: in debug mode a missing
  /// tooltip fails an assertion.
  final double? collapseActionsBelowWidth;

  /// Whether to show the ISO week number row.
  ///
  /// If `true`, a row displaying ISO-8601 week numbers is shown
  /// between the month headers and the day cells.
  final bool showIsoWeek;

  /// A callback used to convert a [DateTime] value into a textual
  /// representation of its month, using the provided [BuildContext].
  ///
  /// If provided, this function overrides the default month-to-text
  /// conversion logic.
  /// If `null`, a fallback or built-in formatter may be used instead.
  final MonthToText? monthToText;

  /// Optional widget shown in the empty area at the top of the activities
  /// list column, above the activity names and aligned with the calendar
  /// header.
  final Widget? activitiesListHeader;

  /// Creates a [Gantt] chart widget.
  ///
  /// Throws an [AssertionError] if:
  /// - Neither [startDate] nor [controller] is provided
  /// - Both [activities] and [activitiesAsync] are provided or both are null
  /// - Both [holidays] and [holidaysAsync] are provided
  /// [showIsoWeek] enables the ISO week-number row (default: `false`).
  const Gantt({
    super.key,
    this.startDate,
    this.theme,
    this.activities,
    this.activitiesAsync,
    this.holidays,
    this.holidaysAsync,
    this.controller,
    this.onActivityChanged,
    this.highlightedDates,
    this.enableDraggable = true,
    this.allowParentIndependentDateMovement = false,
    this.activitiesListFlex = 1,
    this.gridAreaFlex = 4,
    this.activitiesListWidth,
    this.collapseActionsBelowWidth,
    this.showIsoWeek = false,
    this.monthToText,
    this.activitiesListHeader,
  }) : assert(
         (startDate != null || controller != null) &&
             ((activities == null) != (activitiesAsync == null)) &&
             (holidays == null || holidaysAsync == null),
       );

  @override
  State<Gantt> createState() => _GanttState();
}

class _GanttState extends State<Gantt> {
  late GanttTheme theme;
  late GanttController controller;
  Offset? _lastPosition;
  DateTime? _panStartDate;
  late LinkedScrollControllerGroup _linkedControllers;
  late ScrollController _listController;
  late ScrollController _gridColumnsController;
  bool _loading = false;
  double? _listWidth;
  DateTime? _resizeStartEndDate;
  double? _resizeStartWidth;

  /// Width of the invisible drag handle on the activities list edge.
  static const double _resizeHandleWidth = 8;

  @override
  void initState() {
    super.initState();
    _listWidth = widget.activitiesListWidth?.width;
    _linkedControllers = LinkedScrollControllerGroup();
    _listController = _linkedControllers.addAndGet();
    _gridColumnsController = _linkedControllers.addAndGet();
    theme = widget.theme ?? GanttTheme();
    controller =
        widget.controller ?? GanttController(startDate: widget.startDate);
    controller.theme = theme;
    controller.addFetchListener(_getAsync);
    if (widget.onActivityChanged != null) {
      controller.addOnActivityChangedListener(widget.onActivityChanged!);
    }
    if (widget.holidays != null) {
      controller.setHolidays(widget.holidays!, notify: false);
    }
    if (widget.activities != null) {
      controller.setActivities(widget.activities!, notify: false);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) controller.fetch();
      });
    }
    if (widget.highlightedDates != null) {
      controller.setHighlightedDates(widget.highlightedDates!, notify: false);
    }
    controller.enableDraggable = widget.enableDraggable;
    controller.allowParentIndependentDateMovement =
        widget.allowParentIndependentDateMovement;
  }

  @override
  void didUpdateWidget(covariant Gantt oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Without this the theme read in initState stays forever, so a change of
    // the app theme (e.g. light to dark) never reaches the chart.
    if (widget.theme != oldWidget.theme) {
      theme = widget.theme ?? GanttTheme();
      controller.setTheme(theme, notify: false);
    }
    final width = widget.activitiesListWidth?.width;
    if (width != oldWidget.activitiesListWidth?.width) {
      _listWidth = width;
    }
  }

  @override
  void dispose() {
    controller.removeFetchListener(_getAsync);
    if (widget.onActivityChanged != null) {
      controller.removeOnActivityChangedListener(widget.onActivityChanged!);
    }
    if (widget.controller == null) {
      controller.dispose();
    }
    _listController.dispose();
    _gridColumnsController.dispose();
    super.dispose();
  }

  void _handlePanStart(DragStartDetails details) {
    _lastPosition = details.localPosition;
    _panStartDate = controller.startDate;
  }

  void _handlePanUpdate(
    DragUpdateDetails details,
    double maxWidth,
    BuildContext context,
  ) {
    final dayWidth = maxWidth / controller.internalDaysViews;
    final dx = (details.localPosition.dx - _lastPosition!.dx);
    if (_lastPosition != null && dx.abs() > dayWidth) {
      // Check text direction to handle RTL correctly
      // Try Directionality first, fallback to locale check
      final textDirection = Directionality.of(context);
      final locale = Localizations.localeOf(context);
      final isRTL =
          textDirection == TextDirection.rtl ||
          locale.languageCode == 'ar' ||
          locale.languageCode == 'he' ||
          locale.languageCode == 'fa' ||
          locale.languageCode == 'ur';

      // In RTL, swap next/prev to match user expectations
      // LTR: negative dx (left) → next, positive dx (right) → prev
      // RTL: negative dx (left) → prev, positive dx (right) → next
      if (isRTL) {
        // In RTL, invert the logic
        if (dx.isNegative) {
          controller.prev(fetchData: false); // Drag left → earlier dates
        } else {
          controller.next(fetchData: false); // Drag right → later dates
        }
      } else {
        // LTR behavior (original)
        if (dx.isNegative) {
          controller.next(fetchData: false);
        } else {
          controller.prev(fetchData: false);
        }
      }
      _lastPosition = details.localPosition;
    }
  }

  void _handlePanEnd(DragEndDetails details) => _reset();

  void _handlePanCancel() => _reset();

  void _reset() {
    final dateChanged =
        _panStartDate != null &&
        !controller.startDate.isAtSameMomentAs(_panStartDate!);
    _lastPosition = null;
    _panStartDate = null;
    if (dateChanged) controller.fetch();
  }

  /// Clamps [width] between the configured bounds, always leaving room
  /// for at least one day column in the grid area.
  double _clampListWidth(double width, double totalWidth) {
    final config = widget.activitiesListWidth!;
    final upper = (totalWidth - theme.dayMinWidth).clamp(0.0, config.maxWidth);
    return width.clamp(config.minWidth.clamp(0.0, upper), upper);
  }

  void _handleResizeStart(DragStartDetails details) {
    _resizeStartEndDate = controller.endDate;
    _resizeStartWidth = _listWidth;
  }

  void _handleResizeUpdate(
    DragUpdateDetails details,
    double currentWidth,
    double totalWidth,
  ) {
    final isRTL = Directionality.of(context) == TextDirection.rtl;
    final delta = isRTL ? -details.delta.dx : details.delta.dx;
    setState(() {
      final base = _clampListWidth(_listWidth ?? currentWidth, totalWidth);
      _listWidth = _clampListWidth(base + delta, totalWidth);
    });
  }

  void _handleResizeEnd(DragEndDetails details) {
    final startEndDate = _resizeStartEndDate;
    final startWidth = _resizeStartWidth;
    _resizeStartEndDate = null;
    _resizeStartWidth = null;
    final width = _listWidth;
    if (width != null && width != startWidth) {
      widget.activitiesListWidth?.onChanged?.call(width);
    }
    // The visible days depend on the grid width: reload data if the
    // visible range changed.
    if (startEndDate != null &&
        !controller.endDate.isAtSameMomentAs(startEndDate)) {
      controller.fetch();
    }
  }

  Future<void> _getAsync() async {
    if (!mounted) return;
    if (widget.activitiesAsync != null || widget.holidaysAsync != null) {
      var activities = <GanttActivity>[];
      var holidays = <GantDateHoliday>[];
      if (mounted) {
        setState(() {
          _loading = true;
        });
      }
      if (widget.activitiesAsync != null) {
        activities = await widget.activitiesAsync!(
          controller.startDate,
          controller.endDate,
          controller.activities,
        );
        if (!mounted) return;
        controller.setActivities(activities, notify: false);
      }
      if (widget.holidaysAsync != null) {
        holidays = await widget.holidaysAsync!(
          controller.startDate,
          controller.endDate,
          controller.holidays,
        );
        if (!mounted) return;
        controller.setHolidays(holidays, notify: false);
      }
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Widget _buildActivitiesList(GanttController c) => ActivitiesList(
    activities: c.activities,
    controller: _listController,
    showIsoWeek: widget.showIsoWeek,
    header: widget.activitiesListHeader,
    collapseActionsBelowWidth: widget.collapseActionsBelowWidth,
  );

  Widget _buildGridArea(GanttController c) => LayoutBuilder(
    builder: (context, constraints) {
      controller.gridWidth = constraints.maxWidth;
      return GestureDetector(
        onPanStart: _handlePanStart,
        onPanUpdate: (details) =>
            _handlePanUpdate(details, constraints.maxWidth, context),
        onPanEnd: _handlePanEnd,
        onPanCancel: _handlePanCancel,
        child: Stack(
          children: [
            CalendarGrid(
              holidays: c.holidays,
              showIsoWeek: widget.showIsoWeek,
              monthToText: widget.monthToText,
            ),
            ActivitiesGrid(
              activities: c.activities,
              controller: _gridColumnsController,
              showIsoWeek: widget.showIsoWeek,
            ),
          ],
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      Provider<GanttTheme>.value(value: theme),
      ChangeNotifierProvider<GanttController>.value(value: controller),
    ],
    builder: (context, child) {
      final c = context.watch<GanttController>();
      return Container(
        color: theme.backgroundColor,
        child: Column(
          children: [
            SizedBox(
              height: 4,
              child: _loading ? LinearProgressIndicator() : Container(),
            ),
            Expanded(
              child: widget.activitiesListWidth == null
                  ? Row(
                      children: [
                        Expanded(
                          flex: widget.activitiesListFlex,
                          child: _buildActivitiesList(c),
                        ),
                        Expanded(
                          flex: widget.gridAreaFlex,
                          child: _buildGridArea(c),
                        ),
                      ],
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final totalWidth = constraints.maxWidth;
                        final listWidth = _clampListWidth(
                          _listWidth ??
                              totalWidth *
                                  widget.activitiesListFlex /
                                  (widget.activitiesListFlex +
                                      widget.gridAreaFlex),
                          totalWidth,
                        );
                        return Stack(
                          children: [
                            Row(
                              children: [
                                SizedBox(
                                  width: listWidth,
                                  child: _buildActivitiesList(c),
                                ),
                                Expanded(child: _buildGridArea(c)),
                              ],
                            ),
                            PositionedDirectional(
                              start: listWidth - _resizeHandleWidth / 2,
                              top: 0,
                              bottom: 0,
                              width: _resizeHandleWidth,
                              child: MouseRegion(
                                cursor: SystemMouseCursors.resizeColumn,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.translucent,
                                  onHorizontalDragStart: _handleResizeStart,
                                  onHorizontalDragUpdate: (details) =>
                                      _handleResizeUpdate(
                                        details,
                                        listWidth,
                                        totalWidth,
                                      ),
                                  onHorizontalDragEnd: _handleResizeEnd,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      );
    },
  );
}
