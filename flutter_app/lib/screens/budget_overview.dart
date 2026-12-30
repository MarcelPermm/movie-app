part of 'budget_screen.dart';

// Все суммы диаграмм и баланса в копейках, включая план.

/// Одна колонка на календарный день. Нажатие сужает историю, не меняя
/// месячный итог. Масштаб фиксируется, пока пользователь выбирает дату.
class _SpendCalendar extends StatelessWidget {
  final DateTime month;
  final Map<String, int> totals;
  final String? active;
  final Color accent;
  final ValueChanged<String?> onChanged;
  const _SpendCalendar({
    required this.month,
    required this.totals,
    required this.active,
    required this.accent,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final last = DateTime(month.year, month.month + 1, 0).day;
    final peak = totals.values.fold<int>(1, (max, amount) => math.max(max, amount.abs()));
    final motion = !MediaQuery.disableAnimationsOf(context);
    final prefix = ymd(month).substring(0, 8);
    Widget day(int d) {
      final key = '$prefix${d.toString().padLeft(2, '0')}';
      final amount = totals[key] ?? 0;
      final selected = active == key;
      final fraction = amount.abs() / peak;
      final color = amount < 0 ? AppColors.green : accent;
      final ink = selected || active == null ? color : AppColors.textDim;
      final label = '$d ${_BudgetScreenState._months[month.month - 1]} · ${formatCents(amount)}';
      return Expanded(
        child: Tooltip(
          message: label,
          waitDuration: const Duration(milliseconds: 110),
          child: Semantics(
            button: amount != 0,
            selected: selected,
            child: InkWell(
              key: ValueKey('spend-$key'),
              borderRadius: BorderRadius.circular(4),
              onTap: amount == 0 ? null : () => onChanged(selected ? null : key),
              child: Align(
                alignment: amount < 0 ? Alignment.topCenter : Alignment.bottomCenter,
                child: AnimatedContainer(
                  duration: motion ? const Duration(milliseconds: 210) : Duration.zero,
                  curve: Curves.easeOutCubic,
                  margin: const EdgeInsets.symmetric(horizontal: 1.6),
                  height: amount == 0 ? 2 : 4 + 56 * fraction,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    color: amount == 0
                        ? AppColors.border
                        : ink.withValues(
                            alpha: selected
                                ? 1.0
                                : active != null
                                ? .32
                                : .55 + .45 * fraction,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Column(
        children: [
          SizedBox(
            height: 60,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (var i = 1; i <= last; i++) day(i)],
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 18,
            child: Stack(
              children: [
                for (final d in [1, 8, 15, 22, last])
                  Align(
                    alignment: Alignment(-1 + 2 * (d - 1) / (last - 1), 0),
                    child: Text(
                      d.toString().padLeft(2, '0'),
                      style: TextStyle(fontSize: 11, color: AppColors.textDim),
                    ),
                  ),
              ],
            ),
          ),
          if (totals.values.any((amount) => amount < 0))
            Text('↑ Расходы · ↓ Возвраты', style: TextStyle(fontSize: 12, color: AppColors.textDim)),
          if (active != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => onChanged(null),
                icon: const Icon(Icons.close_rounded, size: 16),
                label: const Text('Все дни'),
              ),
            ),
        ],
      ),
    );
  }
}

bool get _paper => AppTheme.spec.id == AppThemeId.paper;
bool get _pulse => AppTheme.spec.id == AppThemeId.bento;

class _FinancePanel extends StatelessWidget {
  const _FinancePanel({required this.child, this.accent, this.padding = const EdgeInsets.all(18)});
  final Widget child;
  final Color? accent;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) {
    if (!_paper) return PlannerPanel(padding: padding, accent: accent, child: child);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.text)),
      ),
      child: Padding(padding: const EdgeInsets.only(top: 14), child: child),
    );
  }
}

class _Balance extends StatelessWidget {
  const _Balance({
    required this.regular,
    required this.trips,
    required this.regularPlan,
    required this.tripPlan,
    required this.onPlan,
    required this.slices,
    required this.onSelect,
    required this.selected,
    required this.count,
  });
  final int regular;
  final int trips;
  final int regularPlan;
  final int tripPlan;
  final VoidCallback onPlan;
  final List<_Slice> slices;
  final _Slice? selected;
  final ValueChanged<_Slice?> onSelect;
  final int count;

  @override
  Widget build(BuildContext context) {
    final plan = regularPlan + tripPlan;
    final spent = regular + trips;
    final left = plan - spent;
    final over = plan > 0 && left < 0;
    final tone = over ? AppColors.red : AppColors.gold;
    final ink = _pulse ? AppColors.onGold : AppColors.text;
    final accent = _pulse ? ink : tone;
    final travel = _pulse ? ink.withValues(alpha: .52) : AppColors.blue;
    final tiny = MediaQuery.sizeOf(context).width < 390;
    final wide = _pulse && MediaQuery.sizeOf(context).width >= 900;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                plan <= 0
                    ? 'Потрачено за месяц'
                    : over
                    ? 'Перерасход'
                    : 'Остаток бюджета',
                style: _paper
                    ? AppText.display(17, color: accent)
                    : TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: accent),
              ),
            ),
            IconButton(
              tooltip: 'Изменить лимиты',
              onPressed: onPlan,
              icon: Icon(Icons.edit_outlined, color: accent, size: 18),
            ),
          ],
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            formatCents(plan > 0 ? left.abs() : spent),
            style: AppText.number(
              tiny
                  ? 38
                  : wide
                  ? 56
                  : 46,
              color: over ? accent : ink,
            ),
          ),
        ),
      ],
    );
    final progress = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (plan > 0) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  'Потрачено ${formatCents(spent)} из ${formatCents(plan)}',
                  style: TextStyle(fontSize: 13, color: ink),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${(100 * spent / plan).round()}%',
                style: TextStyle(fontSize: 13, color: accent, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: SizedBox(
                height: _pulse ? 6 : 8,
                child: ColoredBox(
                  color: ink.withValues(alpha: .12),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: plan > 0 ? (spent / plan).clamp(0.0, 1.0) : 0.0),
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 400),
                    curve: Curves.easeOutCubic,
                    builder: (_, width, bar) => Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(widthFactor: width, child: bar),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (regular > 0)
                          Expanded(
                            flex: regular,
                            child: ColoredBox(color: accent),
                          ),
                        if (trips > 0)
                          Expanded(
                            flex: trips,
                            child: ColoredBox(color: travel),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              for (final (title, value, color) in [('Обычные', regular, accent), ('В поездках', trips, travel)])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Dot(color),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '$title  ${formatCents(value)}',
                        style: TextStyle(fontSize: 12, color: _pulse ? ink : AppColors.textDim),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ] else ...[
          Text('Укажи лимиты категорий, чтобы видеть остаток.', style: TextStyle(color: ink)),
          TextButton.icon(
            onPressed: onPlan,
            icon: Icon(Icons.add, size: 17, color: accent),
            label: Text(
              context.read<BudgetRepository>().categories.isEmpty ? 'Создать категорию' : 'Настроить лимиты',
              style: TextStyle(color: accent),
            ),
          ),
        ],
      ],
    );
    final ring = SizedBox.square(
      dimension: wide ? 104 : 72,
      child: _Donut(
        slices: slices,
        total: _sliceTotal(slices),
        selected: selected,
        onSelect: onSelect,
        child: Text('$count', style: AppText.number(wide ? 28 : 22, color: ink)),
      ),
    );
    if (_pulse) {
      return Container(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
        decoration: BoxDecoration(color: tone, borderRadius: BorderRadius.circular(AppRadius.medium)),
        child: wide
            ? Row(
                children: [
                  Expanded(child: heading),
                  const SizedBox(width: 32),
                  Expanded(child: progress),
                  const SizedBox(width: 24),
                  ring,
                ],
              )
            : Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: heading),
                      if (!tiny) ...[const SizedBox(width: 10), ring],
                    ],
                  ),
                  const SizedBox(height: 14),
                  progress,
                ],
              ),
      );
    }
    return _FinancePanel(
      accent: tone,
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [heading, const SizedBox(height: 14), progress],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.color);
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    height: 9,
    width: 9,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

// Поездки и траты без категории — отдельные сегменты. Обычная категория с
// названием «Поездки» остаётся отдельной, даже если названия совпадают.
typedef _Bucket = ({int? categoryId, bool trip});
typedef _Slice = ({_Bucket bucket, String label, int amount, Color color});

Color _categoryColor(int id) => switch ((id - 1) % 6) {
  0 => AppColors.gold,
  1 => AppColors.green,
  2 => HSLColor.fromColor(AppColors.blue).withHue(268).withSaturation(.7).toColor(),
  3 => AppColors.red,
  4 => HSLColor.fromColor(AppColors.green).withHue(177).toColor(),
  _ => HSLColor.fromColor(AppColors.red).withHue(327).toColor(),
};

List<_Slice> _distribution(BudgetRepository repo, Map<int?, int> spent, Map<int, BudgetCategory> categories) {
  final slices = <_Slice>[];
  int other = 0;
  for (final entry in spent.entries) {
    final category = categories[entry.key];
    if (category == null) {
      other += entry.value;
    } else if (entry.value > 0) {
      slices.add((
        bucket: (categoryId: category.id, trip: false),
        label: category.name,
        amount: entry.value,
        color: _categoryColor(category.id),
      ));
    }
  }
  final trips = repo.tripCents;
  if (trips > 0) {
    slices.add((bucket: (categoryId: null, trip: true), label: 'Поездки', amount: trips, color: AppColors.blue));
  }
  if (other > 0) {
    slices.add((
      bucket: (categoryId: null, trip: false),
      label: 'Без категории',
      amount: other,
      color: AppColors.textDim,
    ));
  }
  return slices..sort((a, b) => b.amount.compareTo(a.amount));
}

// В круг попадают только положительные категории. Из-за возвратов
// итог месяца может быть нулевым даже при наличии таких категорий.
int _sliceTotal(List<_Slice> slices) => slices.fold(0, (total, slice) => total + slice.amount);

class _DistributionPanel extends StatefulWidget {
  final List<_Slice> slices;
  final int total;
  final int count;
  final _Slice? selected;
  final ValueChanged<_Slice?> onSelect;
  final bool wide;
  const _DistributionPanel({
    required this.slices,
    required this.total,
    required this.count,
    required this.selected,
    required this.onSelect,
    required this.wide,
  });
  @override
  State<_DistributionPanel> createState() => _DistributionPanelState();
}

class _DistributionPanelState extends State<_DistributionPanel> {
  bool _expanded = false;

  String _percent(_Slice slice) {
    final percent = slice.amount * 100 / widget.total;
    return percent < 1 ? '<1%' : '${percent.round()}%';
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final count = widget.count;
    final noun = count % 100 >= 11 && count % 100 <= 14
        ? 'трат'
        : switch (count % 10) {
            1 => 'трата',
            2 || 3 || 4 => 'траты',
            _ => 'трат',
          };
    final displayed = widget.slices.take(4).toList();
    if (selected != null && !displayed.contains(selected) && !_expanded) displayed.last = selected;
    final chart = _Donut(
      slices: widget.slices,
      total: widget.total,
      selected: selected,
      onSelect: widget.onSelect,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(selected == null ? '$count' : _percent(selected), style: AppText.number(widget.wide ? 30 : 24)),
          const SizedBox(height: 3),
          Text(
            selected == null ? noun : formatCents(selected.amount),
            style: TextStyle(color: AppColors.textDim, fontSize: 13),
          ),
        ],
      ),
    );
    return _FinancePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('Структура трат', style: AppText.display(21)),
          const SizedBox(height: 12),
          if (widget.slices.isEmpty)
            Row(
              children: [
                SizedBox.square(dimension: 130, child: chart),
                const SizedBox(width: 20),
                Expanded(
                  child: Text(
                    'Здесь появится разбивка по категориям после первой траты.',
                    style: TextStyle(color: AppColors.textDim),
                  ),
                ),
              ],
            )
          else ...[
            Row(
              children: [
                Flexible(
                  flex: 4,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: widget.wide ? 162 : 136),
                      child: AspectRatio(aspectRatio: 1, child: chart),
                    ),
                  ),
                ),
                SizedBox(width: widget.wide ? 26 : 12),
                Expanded(flex: 6, child: Column(children: [for (final slice in displayed) _legend(slice)])),
              ],
            ),
            if (widget.slices.length > displayed.length) ...[
              if (_expanded)
                for (final s in widget.slices.skip(displayed.length)) _legend(s),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more, size: 18),
                  label: Text(_expanded ? 'Свернуть' : 'Ещё ${widget.slices.length - displayed.length}'),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _legend(_Slice slice) {
    final active = slice == widget.selected;
    return Semantics(
      button: true,
      selected: active,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.small),
        onTap: () => widget.onSelect(active ? null : slice),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            color: active ? slice.color.withValues(alpha: .15) : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.small),
          ),
          child: Row(
            children: [
              _Dot(slice.color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  slice.label,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: TextStyle(fontSize: 13, color: AppColors.text),
                ),
              ),
              if (widget.wide && MediaQuery.sizeOf(context).width >= 1080) ...[
                Expanded(
                  child: Text(
                    formatCents(slice.amount),
                    textAlign: TextAlign.end,
                    style: TextStyle(color: AppColors.textDim, fontSize: 13),
                  ),
                ),
                const SizedBox(width: 14),
              ],
              const SizedBox(width: 4),
              Text(
                _percent(slice),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: active ? slice.color : AppColors.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Donut extends StatelessWidget {
  const _Donut({
    required this.slices,
    required this.total,
    required this.selected,
    required this.onSelect,
    required this.child,
  });

  final List<_Slice> slices;
  final int total;
  final _Slice? selected;
  final ValueChanged<_Slice?> onSelect;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final painter = _RingPainter(slices, total, selected, AppColors.border);
    return MouseRegion(
      cursor: slices.isEmpty ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        onTapUp: (event) {
          final center = context.size!.center(Offset.zero);
          final delta = event.localPosition - center;
          if (delta.distance < center.dx * .68) {
            onSelect(null);
          } else if (delta.distance <= center.dx) {
            final angle = (delta.direction + math.pi / 2) % (2 * math.pi);
            double end = 0;
            for (final slice in slices) {
              end += painter.sweep(slice);
              if (angle <= end) {
                onSelect(slice == selected ? null : slice);
                break;
              }
            }
          }
        },
        child: CustomPaint(
          painter: painter,
          child: Center(
            child: FractionallySizedBox(
              widthFactor: .62,
              child: FittedBox(fit: BoxFit.scaleDown, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.slices, this.total, this.selected, this.track);
  final List<_Slice> slices;
  final int total;
  final _Slice? selected;
  final Color track;
  double sweep(_Slice slice) => 2 * math.pi * slice.amount / total;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.shortestSide / 2;
    final bounds = Rect.fromCircle(center: size.center(Offset.zero), radius: radius * .83);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * .24;
    if (slices.isEmpty) {
      canvas.drawOval(bounds, paint..color = track);
      return;
    }
    var start = -math.pi / 2;
    for (final slice in slices) {
      final arc = sweep(slice);
      final gap = slices.length == 1 ? 0.0 : math.min(.06, arc * .2);
      final active = slice == selected;
      paint
        ..color = selected == null || active ? slice.color : slice.color.withValues(alpha: .28)
        ..strokeWidth = radius * (active ? .33 : .24);
      canvas.drawArc(bounds, start + gap / 2, arc - gap, false, paint);
      start += arc;
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.slices != slices || old.selected != selected || old.track != track;
}
