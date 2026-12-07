import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_motion.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:intl/intl.dart';

/// 弹出 iMemory 的日期范围选择器。
///
/// 外形是一页「台历」：顶上一排装订环，月份下面一道撕页虚线。点一下选开始日，再点一下
/// 选结束日（只点一天就是那一天）；常用范围放成四枚纸签，一下就能选好。
/// 取消返回 null，完成返回闭区间（`end` 是那一天的 0 点，由调用方决定是否取到当天结束）。
/// 想直接敲日期时点左下角的键盘，换成系统日期选择器的输入模式（保留 Material 选择器原有的手输能力）。
Future<DateTimeRange?> showImDateRangePicker({
  required BuildContext context,
  DateTimeRange? initialRange,
  DateTime? firstDate,
  DateTime? lastDate,
}) async {
  final colors = context.im;
  final result = await showGeneralDialog<Object>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: colors.overlay,
    transitionDuration: ImMotion.resolve(context, ImMotion.base),
    pageBuilder: (dialogContext, _, _) => SafeArea(
      child: Center(
        // 横屏、分屏时高度不够，整页可以滚动，确保「完成」始终点得到。
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: ImSpace.xl, vertical: ImSpace.lg),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: ImDateRangePicker(
              initialRange: initialRange,
              firstDate: firstDate,
              lastDate: lastDate,
              onCancel: () => Navigator.of(dialogContext).pop(),
              onDone: (range) => Navigator.of(dialogContext).pop(range),
              onTypeIn: (current) => Navigator.of(dialogContext).pop(_TypeIn(current)),
            ),
          ),
        ),
      ),
    ),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(parent: animation, curve: ImMotion.enter, reverseCurve: ImMotion.exit);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(curved),
          child: ScaleTransition(scale: Tween<double>(begin: 0.96, end: 1).animate(curved), child: child),
        ),
      );
    },
  );
  if (result is DateTimeRange) {
    return result;
  }
  if (result is! _TypeIn || !context.mounted) {
    return null;
  }
  final first = firstDate ?? DateTime(1900);
  final last = lastDate ?? DateTime.now();
  return showDateRangePicker(
    context: context,
    firstDate: first,
    lastDate: last,
    // 带上台历里当前的选择（打开时已经载入了 initialRange）；在台历里清除过就是空的，
    // 不能再退回 initialRange，否则直接确定会把刚清掉的范围又提交回去。
    initialDateRange: result.range,
    initialEntryMode: DatePickerEntryMode.inputOnly,
  );
}

/// 弹窗里点了「键盘输入」时的返回值，带着台历上当前的选择。
class _TypeIn {
  const _TypeIn(this.range);

  final DateTimeRange? range;
}

/// 台历本体。公开出来供截图与测试直接实例化。
class ImDateRangePicker extends StatefulWidget {
  const ImDateRangePicker({
    super.key,
    this.initialRange,
    this.firstDate,
    this.lastDate,
    this.today,
    this.onDone,
    this.onCancel,
    this.onTypeIn,
  });

  final DateTimeRange? initialRange;
  final DateTime? firstDate;
  final DateTime? lastDate;

  /// 「今天」，测试里固定下来；生产为空时取当前日期。
  final DateTime? today;
  final ValueChanged<DateTimeRange>? onDone;
  final VoidCallback? onCancel;

  /// 改用键盘输入日期；参数是台历上当前的选择（还没选时为 null）。
  final ValueChanged<DateTimeRange?>? onTypeIn;

  @override
  State<ImDateRangePicker> createState() => _ImDateRangePickerState();
}

class _ImDateRangePickerState extends State<ImDateRangePicker> {
  late final DateTime _today = _day(widget.today ?? DateTime.now());
  late final DateTime _first = _day(widget.firstDate ?? DateTime(1900));
  late final DateTime _last = _day(widget.lastDate ?? _today);
  late DateTime? _start = widget.initialRange == null ? null : _day(widget.initialRange!.start);
  late DateTime? _end = widget.initialRange == null ? null : _day(widget.initialRange!.end);
  late DateTime _month = _monthOf(_end ?? _start ?? _clamp(_today));
  bool _years = false;

  /// 上一次翻页的方向，决定新月份从哪边滑进来。
  int _direction = 1;

  static DateTime _day(DateTime date) => DateTime(date.year, date.month, date.day);
  static DateTime _monthOf(DateTime date) => DateTime(date.year, date.month);

  DateTime _clamp(DateTime date) => date.isBefore(_first) ? _first : (date.isAfter(_last) ? _last : date);

  bool get _canPrev => _monthOf(_first).isBefore(_month);
  bool get _canNext => _month.isBefore(_monthOf(_last));

  void _shift(int months) {
    final next = DateTime(_month.year, _month.month + months);
    if ((months < 0 && !_canPrev) || (months > 0 && !_canNext)) {
      return;
    }
    setState(() {
      _direction = months.sign;
      _month = next;
    });
  }

  void _tapDay(DateTime day) {
    setState(() {
      final start = _start;
      if (start == null || _end != null) {
        // 没选过，或上一段已经选完：从这一天重新开始。
        _start = day;
        _end = null;
      } else if (day.isBefore(start)) {
        _start = day;
        _end = start;
      } else {
        _end = day;
      }
    });
  }

  void _preset(DateTimeRange range) {
    setState(() {
      _start = _clamp(_day(range.start));
      _end = _clamp(_day(range.end));
      _direction = _monthOf(_end!).isBefore(_month) ? -1 : 1;
      _month = _monthOf(_end!);
      _years = false;
    });
  }

  void _clear() => setState(() {
    _start = null;
    _end = null;
  });

  void _done() {
    final start = _start;
    if (start == null) {
      return;
    }
    widget.onDone?.call(DateTimeRange(start: start, end: _end ?? start));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final reduce = ImMotion.reduced(context);

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.fromLTRB(ImSpace.xl, ImSpace.xxl + 6, ImSpace.xl, ImSpace.lg),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(ImRadius.xl),
              border: Border.all(color: colors.line.withValues(alpha: 0.8), width: 0.8),
              boxShadow: ImShadow.lifted(colors.shadow),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(
                  month: _month,
                  locale: locale,
                  yearsOpen: _years,
                  canPrev: _canPrev && !_years,
                  canNext: _canNext && !_years,
                  onPrev: () => _shift(-1),
                  onNext: () => _shift(1),
                  onToggleYears: () => setState(() => _years = !_years),
                ),
                const SizedBox(height: ImSpace.md),
                _Presets(today: _today, onPick: _preset),
                const SizedBox(height: ImSpace.md),
                const _TearLine(),
                const SizedBox(height: ImSpace.md),
                SizedBox(
                  height: 6 * _DayGrid.rowHeight + 22,
                  child: AnimatedSwitcher(
                    duration: reduce ? Duration.zero : ImMotion.base,
                    switchInCurve: ImMotion.enter,
                    switchOutCurve: ImMotion.exit,
                    transitionBuilder: (child, animation) {
                      final incoming = child.key == ValueKey(_years ? 'years' : _month);
                      final dx = incoming ? 0.12 * _direction : -0.12 * _direction;
                      return FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween(
                            begin: Offset(_years ? 0 : dx, _years ? 0.04 : 0),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      );
                    },
                    layoutBuilder: (current, previous) =>
                        Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
                    child: _years
                        ? _YearGrid(
                            key: const ValueKey('years'),
                            first: _first.year,
                            last: _last.year,
                            selected: _month.year,
                            onPick: (year) => setState(() {
                              _direction = year < _month.year ? -1 : 1;
                              _month = _monthOf(_clamp(DateTime(year, _month.month)));
                              _years = false;
                            }),
                          )
                        : GestureDetector(
                            key: ValueKey(_month),
                            behavior: HitTestBehavior.opaque,
                            onHorizontalDragEnd: (details) {
                              final velocity = details.primaryVelocity ?? 0;
                              if (velocity.abs() > 200) {
                                _shift(velocity < 0 ? 1 : -1);
                              }
                            },
                            child: _DayGrid(
                              month: _month,
                              today: _today,
                              first: _first,
                              last: _last,
                              start: _start,
                              end: _end,
                              onTap: _tapDay,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: ImSpace.sm),
                _Footer(
                  start: _start,
                  end: _end,
                  locale: locale,
                  hint: strings('date.hint'),
                  onClear: _start == null ? null : _clear,
                  onCancel: widget.onCancel,
                  onTypeIn: widget.onTypeIn == null
                      ? null
                      : () => widget.onTypeIn!(
                          _start == null ? null : DateTimeRange(start: _start!, end: _end ?? _start!),
                        ),
                  onDone: _start == null ? null : _done,
                ),
              ],
            ),
          ),
          const Positioned(left: 0, right: 0, top: 0, height: 34, child: _Binding()),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.month,
    required this.locale,
    required this.yearsOpen,
    required this.canPrev,
    required this.canNext,
    required this.onPrev,
    required this.onNext,
    required this.onToggleYears,
  });

  final DateTime month;
  final String locale;
  final bool yearsOpen;
  final bool canPrev;
  final bool canNext;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onToggleYears;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return Row(
      children: [
        Expanded(
          child: Semantics(
            button: true,
            label: strings('date.pickYear'),
            child: ImPress(
              onTap: onToggleYears,
              pressedScale: 0.98,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          DateFormat.y(locale).format(month),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ImType.label.copyWith(color: colors.terracottaDeep, fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 2),
                      AnimatedRotation(
                        turns: yearsOpen ? 0.5 : 0,
                        duration: ImMotion.resolve(context, ImMotion.fast),
                        child: ImIcon(ImGlyph.chevronDown, size: 14, color: colors.terracottaDeep),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateFormat.MMMM(locale).format(month),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ImType.display.copyWith(color: colors.ink, fontSize: 28, height: 1.1),
                  ),
                ],
              ),
            ),
          ),
        ),
        _ArrowButton(glyph: ImGlyph.chevronLeft, onTap: canPrev ? onPrev : null),
        const SizedBox(width: ImSpace.xs),
        _ArrowButton(glyph: ImGlyph.chevronRight, onTap: canNext ? onNext : null),
      ],
    );
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({required this.glyph, this.onTap});

  final ImGlyph glyph;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return AnimatedOpacity(
      duration: ImMotion.resolve(context, ImMotion.fast),
      opacity: onTap == null ? 0.3 : 1,
      child: ImPress(
        onTap: onTap,
        borderRadius: ImRadius.brPill,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: colors.surfaceMuted.withValues(alpha: 0.7),
            shape: BoxShape.circle,
            border: Border.all(color: colors.line.withValues(alpha: 0.8), width: 0.8),
          ),
          alignment: Alignment.center,
          child: ImIcon(glyph, size: 17, color: colors.ink),
        ),
      ),
    );
  }
}

/// 常用范围：今天、近七天、本月、今年。
class _Presets extends StatelessWidget {
  const _Presets({required this.today, required this.onPick});

  final DateTime today;
  final ValueChanged<DateTimeRange> onPick;

  @override
  Widget build(BuildContext context) {
    final strings = ImStrings.of(context);
    final presets = <(String, DateTimeRange)>[
      (strings('date.today'), DateTimeRange(start: today, end: today)),
      // 按年月日往回数，不减 6×24 小时：跨夏令时那一周会差出一天。
      (strings('date.week'), DateTimeRange(start: DateTime(today.year, today.month, today.day - 6), end: today)),
      (strings('date.month'), DateTimeRange(start: DateTime(today.year, today.month), end: today)),
      (strings('date.year'), DateTimeRange(start: DateTime(today.year), end: today)),
    ];
    return Row(
      children: [
        for (var i = 0; i < presets.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: _PresetChip(label: presets[i].$1, onTap: () => onPick(presets[i].$2)),
          ),
        ],
      ],
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return ImPress(
      onTap: onTap,
      borderRadius: ImRadius.brPill,
      child: Container(
        height: 32,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(color: colors.sageWash.withValues(alpha: 0.75), borderRadius: ImRadius.brPill),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: ImType.caption.copyWith(color: colors.sageDeep, fontWeight: FontWeight.w600, fontSize: 12),
          ),
        ),
      ),
    );
  }
}

class _DayGrid extends StatelessWidget {
  const _DayGrid({
    required this.month,
    required this.today,
    required this.first,
    required this.last,
    required this.start,
    required this.end,
    required this.onTap,
  });

  static const double rowHeight = 42;

  final DateTime month;
  final DateTime today;
  final DateTime first;
  final DateTime last;
  final DateTime? start;
  final DateTime? end;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final material = MaterialLocalizations.of(context);
    final firstWeekday = material.firstDayOfWeekIndex; // 0 = 周日
    final weekdays = material.narrowWeekdays;
    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    final leading = (DateTime(month.year, month.month).weekday % 7 - firstWeekday) % 7;

    return Column(
      children: [
        SizedBox(
          height: 22,
          child: Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Center(
                    child: Text(
                      weekdays[(firstWeekday + i) % 7],
                      style: ImType.caption.copyWith(
                        color: (firstWeekday + i) % 7 == 0 || (firstWeekday + i) % 7 == 6
                            ? colors.terracotta
                            : colors.inkFaint,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        for (var row = 0; row < 6; row++)
          SizedBox(
            height: rowHeight,
            child: Row(
              children: [
                for (var column = 0; column < 7; column++)
                  Expanded(child: _cell(context, row * 7 + column - leading + 1, daysInMonth, column)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _cell(BuildContext context, int dayNumber, int daysInMonth, int column) {
    if (dayNumber < 1 || dayNumber > daysInMonth) {
      return const SizedBox.shrink();
    }
    final colors = context.im;
    final day = DateTime(month.year, month.month, dayNumber);
    final disabled = day.isBefore(first) || day.isAfter(last);
    final isStart = start != null && DateUtils.isSameDay(day, start);
    final isEnd = end != null && DateUtils.isSameDay(day, end);
    final endpoint = isStart || isEnd;
    final inRange = start != null && end != null && day.isAfter(start!) && day.isBefore(end!);
    final hasBand = start != null && end != null && !DateUtils.isSameDay(start, end) && (inRange || endpoint);
    final isToday = DateUtils.isSameDay(day, today);

    // 区间底色是一条连续的淡绿带：端点只铺一半，行首行尾收成圆头。
    Widget band = const SizedBox.expand();
    if (hasBand) {
      final roundLeft = isStart || column == 0 || dayNumber == 1;
      final roundRight = isEnd || column == 6 || dayNumber == daysInMonth;
      band = Padding(
        padding: EdgeInsets.only(left: isStart ? 20 : 0, right: isEnd ? 20 : 0, top: 4, bottom: 4),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.sageWash,
            borderRadius: BorderRadius.horizontal(
              left: Radius.circular(roundLeft && !isStart ? 17 : 0),
              right: Radius.circular(roundRight && !isEnd ? 17 : 0),
            ),
          ),
        ),
      );
    }

    final foreground = endpoint
        ? colors.onSage
        : disabled
        ? colors.inkFaint.withValues(alpha: 0.4)
        : isToday
        ? colors.terracottaDeep
        : colors.ink;

    return Semantics(
      button: !disabled,
      selected: endpoint || inRange,
      label: MaterialLocalizations.of(context).formatFullDate(day),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: disabled ? null : () => onTap(day),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(child: band),
            AnimatedContainer(
              duration: ImMotion.resolve(context, ImMotion.fast),
              curve: ImMotion.enter,
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: endpoint ? colors.sage : Colors.transparent,
                shape: BoxShape.circle,
                border: isToday && !endpoint
                    ? Border.all(color: colors.terracotta.withValues(alpha: 0.55), width: 1)
                    : null,
              ),
              alignment: Alignment.center,
              child: Text(
                '$dayNumber',
                style: ImType.label.copyWith(
                  color: foreground,
                  fontWeight: endpoint || isToday ? FontWeight.w700 : FontWeight.w500,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _YearGrid extends StatefulWidget {
  const _YearGrid({super.key, required this.first, required this.last, required this.selected, required this.onPick});

  final int first;
  final int last;
  final int selected;
  final ValueChanged<int> onPick;

  @override
  State<_YearGrid> createState() => _YearGridState();
}

class _YearGridState extends State<_YearGrid> {
  late final ScrollController _controller;

  @override
  void initState() {
    super.initState();
    // 年份从新到旧排，打开时让选中的那一年落在第二行附近。
    final index = widget.last - widget.selected;
    _controller = ScrollController(initialScrollOffset: math.max(0, (index ~/ 3 - 1) * 48.0));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final count = widget.last - widget.first + 1;
    return GridView.builder(
      controller: _controller,
      padding: const EdgeInsets.symmetric(vertical: ImSpace.xs),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisExtent: 40,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemCount: count,
      itemBuilder: (context, index) {
        final year = widget.last - index;
        final selected = year == widget.selected;
        return ImPress(
          onTap: () => widget.onPick(year),
          borderRadius: ImRadius.brPill,
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? colors.sage : colors.surfaceMuted.withValues(alpha: 0.6),
              borderRadius: ImRadius.brPill,
            ),
            child: Text(
              '$year',
              style: ImType.label.copyWith(
                color: selected ? colors.onSage : colors.ink,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.start,
    required this.end,
    required this.locale,
    required this.hint,
    this.onClear,
    this.onCancel,
    this.onTypeIn,
    this.onDone,
  });

  final DateTime? start;
  final DateTime? end;
  final String locale;
  final String hint;
  final VoidCallback? onClear;
  final VoidCallback? onCancel;
  final VoidCallback? onTypeIn;
  final VoidCallback? onDone;

  String _summary() {
    final from = start;
    if (from == null) {
      return hint;
    }
    final to = end ?? from;
    final sameYear = from.year == to.year && from.year == DateTime.now().year;
    final format = sameYear ? DateFormat.MMMd(locale) : DateFormat.yMMMd(locale);
    if (DateUtils.isSameDay(from, to)) {
      return format.format(from);
    }
    return '${format.format(from)} – ${format.format(to)}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final days = start == null ? 0 : imCalendarDays(start!, end ?? start!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: ImSpace.md, vertical: 10),
          decoration: BoxDecoration(
            color: colors.canvasDeep.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(ImRadius.md),
          ),
          child: Row(
            children: [
              ImIcon(ImGlyph.calendar, size: 16, color: start == null ? colors.inkFaint : colors.sageDeep),
              const SizedBox(width: ImSpace.sm),
              Expanded(
                child: AnimatedSwitcher(
                  duration: ImMotion.resolve(context, ImMotion.fast),
                  layoutBuilder: (current, previous) =>
                      Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
                  child: Text(
                    _summary(),
                    key: ValueKey(_summary()),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: start == null
                        ? ImType.bodySmall.copyWith(color: colors.inkFaint)
                        : ImType.headline.copyWith(color: colors.ink, fontSize: 15),
                  ),
                ),
              ),
              if (days > 1)
                Text(
                  strings('date.days', args: {'n': days}),
                  style: ImType.caption.copyWith(color: colors.inkSoft, fontWeight: FontWeight.w600),
                ),
            ],
          ),
        ),
        const SizedBox(height: ImSpace.md),
        Builder(
          builder: (context) {
            final secondary = [
              TextButton(
                onPressed: onClear,
                style: TextButton.styleFrom(foregroundColor: colors.terracottaDeep),
                child: Text(strings('date.clear')),
              ),
              if (onTypeIn != null)
                IconButton(
                  onPressed: onTypeIn,
                  tooltip: strings('date.typeIn'),
                  icon: ImIcon(ImGlyph.edit, size: 17, color: colors.inkSoft),
                ),
            ];
            final primary = [
              TextButton(onPressed: onCancel, child: Text(strings('common.cancel'))),
              const SizedBox(width: ImSpace.xs),
              FilledButton(
                onPressed: onDone,
                style: FilledButton.styleFrom(minimumSize: const Size(88, 42)),
                child: Text(strings('date.done')),
              ),
            ];
            // 按按钮的实际宽度决定是否换行：分屏、日语、大字号都可能一行放不下，
            // 放不下时两组上下排开、都靠右，主要动作在下面。
            return OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              overflowAlignment: OverflowBarAlignment.end,
              children: [
                Row(mainAxisSize: MainAxisSize.min, children: secondary),
                // 主操作组内部也能换行：极窄分屏 + 大字号时「取消」一个词就可能占掉大半行。
                Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: ImSpace.xs,
                  children: primary,
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// 撕页线：一排细小的圆点，像台历上可以沿着撕下来的那条线。
class _TearLine extends StatelessWidget {
  const _TearLine();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 4,
      child: CustomPaint(painter: _TearLinePainter(color: context.im.line)),
    );
  }
}

class _TearLinePainter extends CustomPainter {
  const _TearLinePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    const gap = 7.0;
    final count = (size.width / gap).floor();
    final start = (size.width - (count - 1) * gap) / 2;
    for (var i = 0; i < count; i++) {
      canvas.drawCircle(Offset(start + i * gap, size.height / 2), 1.3, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TearLinePainter oldDelegate) => oldDelegate.color != color;
}

/// 顶上的装订环：纸上打一排孔，铁环从孔里穿出来绕到纸的上沿之外。
class _Binding extends StatelessWidget {
  const _Binding();

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return IgnorePointer(
      child: CustomPaint(
        painter: _BindingPainter(hole: colors.canvasDeep, ring: colors.inkSoft, highlight: colors.highlight),
      ),
    );
  }
}

class _BindingPainter extends CustomPainter {
  const _BindingPainter({required this.hole, required this.ring, required this.highlight});

  final Color hole;
  final Color ring;
  final Color highlight;

  @override
  void paint(Canvas canvas, Size size) {
    const rings = 7;
    const spacing = 30.0;
    final start = size.width / 2 - (rings - 1) * spacing / 2;
    final holePaint = Paint()..color = hole;
    final ringPaint = Paint()
      ..color = ring.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    final shine = Paint()
      ..color = highlight
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < rings; i++) {
      final x = start + i * spacing;
      // 纸面上的孔（纸从 y=12 开始）。
      canvas.drawCircle(Offset(x, 24), 3.6, holePaint);
      // 铁环：从孔里出来，向上绕过纸沿。
      final path = Path()
        ..moveTo(x, 24)
        ..cubicTo(x, 6, x + 2, 1, x + 5, 1)
        ..cubicTo(x + 8, 1, x + 8, 8, x + 7, 13);
      canvas.drawPath(path, ringPaint);
      canvas.drawPath(path, shine);
    }
  }

  @override
  bool shouldRepaint(covariant _BindingPainter oldDelegate) =>
      oldDelegate.hole != hole || oldDelegate.ring != ring || oldDelegate.highlight != highlight;
}

/// 两个日期之间跨了几个日历日（含首尾）。按年月日算，不受夏令时那一小时影响。
int imCalendarDays(DateTime start, DateTime end) =>
    DateTime.utc(end.year, end.month, end.day).difference(DateTime.utc(start.year, start.month, start.day)).inDays + 1;
