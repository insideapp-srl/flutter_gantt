import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../flutter_gantt.dart';
import '../utils/datetime.dart';
import 'controller_extension.dart';

/// The horizontal scrollbar under the timeline.
///
/// The timeline is not a scroll view: it always lays out the visible days
/// only. This widget renders Flutter's [Scrollbar] over an empty horizontal
/// scroll view whose offset maps to [GanttController.startDate], one day per
/// [GanttCtrlInternal.dayColumnWidth], so the platform look and behaviour
/// (hover, dragging the thumb, clicking the track) come for free.
class TimelineScrollbar extends StatefulWidget {
  /// The scrollbar configuration.
  final GanttHorizontalScrollbar config;

  /// Creates a [TimelineScrollbar].
  const TimelineScrollbar({super.key, required this.config});

  @override
  State<TimelineScrollbar> createState() => _TimelineScrollbarState();
}

class _TimelineScrollbarState extends State<TimelineScrollbar> {
  ScrollController _scrollController = ScrollController();

  /// Whether the scroll view is being moved by this widget to follow the
  /// controller: those scroll notifications must not move the dates back.
  bool _syncing = false;

  /// Whether the user is scrolling: the range stays frozen until the scroll
  /// ends, otherwise it would slide under the thumb.
  bool _userScrolling = false;
  DateTime? _gestureStartDate;

  /// The start dates at the two ends of the scroll range.
  DateTime? _firstStart;
  DateTime? _lastStart;
  double _dayWidth = 0;

  double get _height => widget.config.thickness + 4;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _computeRange(GanttController c, int visibleDays) {
    final buffer = widget.config.bufferViews * visibleDays;
    _firstStart = c.minDate ?? c.startDate.subtractDays(buffer);
    _lastStart =
        c.maxDate?.subtractDays(visibleDays - 1) ?? c.startDate.addDays(buffer);
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (_syncing || notification.depth != 0) return false;
    final c = context.read<GanttController>();
    if (notification is ScrollStartNotification) {
      _userScrolling = true;
      _gestureStartDate = c.startDate;
    } else if (notification is ScrollUpdateNotification &&
        _userScrolling &&
        _dayWidth > 0) {
      final days = (notification.metrics.pixels / _dayWidth).round();
      c.startDate = _firstStart!.addDays(days);
    } else if (notification is ScrollEndNotification && _userScrolling) {
      final moved =
          _gestureStartDate != null && c.startDate != _gestureStartDate;
      _userScrolling = false;
      _gestureStartDate = null;
      // Recentre the range (when unbounded) and snap to the day.
      setState(() {});
      if (moved) c.fetch();
    }
    return false;
  }

  /// Moves the scroll view to [target] after the frame, unless the user
  /// is scrolling it.
  void _scheduleSync(double target) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _userScrolling || !_scrollController.hasClients) return;
      final position = _scrollController.position;
      final clamped = target.clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if ((position.pixels - clamped).abs() < 0.5) return;
      _syncing = true;
      try {
        position.jumpTo(clamped);
      } finally {
        _syncing = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<GanttController>();
    final config = widget.config;
    return LayoutBuilder(
      builder: (context, constraints) {
        c.layoutGridWidth(constraints.maxWidth);
        final visibleDays = c.internalDaysViews;
        if (visibleDays <= 0) return SizedBox(height: _height);
        if (!_userScrolling || _firstStart == null) {
          _computeRange(c, visibleDays);
        }
        _dayWidth = c.dayColumnWidth;
        final steps = _lastStart!.diffInDays(_firstStart!);
        if (steps <= 0) return SizedBox(height: _height);

        final target = c.startDate.diffInDays(_firstStart!) * _dayWidth;
        if (!_scrollController.hasClients) {
          // First time shown: start at the right offset instead of jumping
          // there after a frame.
          _scrollController.dispose();
          _scrollController = ScrollController(initialScrollOffset: target);
        } else if (!_userScrolling) {
          _scheduleSync(target);
        }

        return SizedBox(
          height: _height,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context)
                .copyWith(scrollbars: false, overscroll: false),
            child: NotificationListener<ScrollNotification>(
              onNotification: _handleScrollNotification,
              child: Scrollbar(
                controller: _scrollController,
                thumbVisibility: config.thumbVisibility,
                trackVisibility:
                    config.thumbVisibility && config.trackVisibility,
                thickness: config.thickness,
                interactive: true,
                child: SingleChildScrollView(
                  controller: _scrollController,
                  scrollDirection: Axis.horizontal,
                  physics: const _NoFlingScrollPhysics(),
                  child: SizedBox(
                    width: (steps + visibleDays) * _dayWidth,
                    height: _height,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Clamping physics that stop where the user releases the thumb instead of
/// flinging: each day scrolled would otherwise move the dates on its own.
class _NoFlingScrollPhysics extends ClampingScrollPhysics {
  const _NoFlingScrollPhysics({super.parent});

  @override
  _NoFlingScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _NoFlingScrollPhysics(parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) => super.createBallisticSimulation(position, 0);
}
