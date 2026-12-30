import 'trip_cover.dart';
import 'package:flutter/material.dart';

import '../models/json.dart';
import '../models/trip.dart';
import '../theme.dart';
import 'common.dart';
import 'city_postcard.dart';
import 'trip_landscape.dart';

/// Отображаем стандартные значки тем же шрифтом, что и элементы навигации.
/// Произвольные эмодзи с сайта остаются как есть.
class TripSymbol extends StatelessWidget {
  final String emoji;
  final double size;
  const TripSymbol(this.emoji, {super.key, this.size = 22});

  @override
  Widget build(BuildContext context) {
    final icon = switch (emoji) {
      '✈️' => Icons.flight_takeoff_rounded,
      '🏖️' => Icons.beach_access_outlined,
      '🏔️' => Icons.landscape_outlined,
      '🚗' => Icons.directions_car_filled_outlined,
      '🚆' || '🚂' => Icons.train_outlined,
      '🎄' => Icons.forest_outlined,
      '🎉' => Icons.celebration_outlined,
      '💍' => Icons.diamond_outlined,
      '🏠' => Icons.home_outlined,
      '🎓' => Icons.school_outlined,
      '📍' => Icons.place_outlined,
      '🧳' => Icons.luggage_outlined,
      _ => null,
    };
    return icon == null
        ? Text(emoji, style: TextStyle(fontSize: size))
        : Icon(icon, size: size, color: AppColors.gold, semanticLabel: emoji);
  }
}

enum TripPhase { active, future, undated, past }

/// Сравниваем календарные дни, включая дату окончания поездки.
class TripSchedule {
  final Trip trip;
  final DateTime today;
  final DateTime? start;
  final DateTime? end;

  TripSchedule(this.trip, DateTime now)
    : today = DateUtils.dateOnly(now),
      start = parseDate(trip.startDate),
      end = parseDate(trip.endDate);

  TripPhase get phase {
    final from = start ?? end;
    final to = end ?? start;
    if (from == null || to == null) return TripPhase.undated;
    if (to.isBefore(today)) return TripPhase.past;
    if (from.isAfter(today)) return TripPhase.future;
    return TripPhase.active;
  }

  int compareTo(TripSchedule other) {
    final order = phase.index.compareTo(other.phase.index);
    if (order != 0) return order;
    if (phase == TripPhase.undated) return 0;
    if (phase == TripPhase.past) return (other.end ?? other.start!).compareTo(end ?? start!);
    return (start ?? end!).compareTo(other.start ?? other.end!);
  }

  static int _days(DateTime a, DateTime b) =>
      DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

  static String _count(int n) {
    final unit = switch (n % 100) {
      >= 11 && <= 14 => 'дней',
      _ => switch (n % 10) {
        1 => 'день',
        2 || 3 || 4 => 'дня',
        _ => 'дней',
      },
    };
    return '$n $unit';
  }

  String get status {
    switch (phase) {
      case TripPhase.active:
        return trip.eventType == 'event' ? 'Сейчас' : 'В поездке';
      case TripPhase.future:
        final days = _days(today, start ?? end!);
        return days == 1 ? 'Завтра' : 'Через ${_count(days)}';
      case TripPhase.past:
        return trip.eventType == 'event' ? 'Завершено' : 'Завершена';
      case TripPhase.undated:
        return 'Без дат';
    }
  }

  String get dates {
    final from = start ?? end;
    final to = end ?? start;
    if (from == null || to == null) return trip.dateLabel;
    final days = _days(from, to) + 1;
    final range = from.year != to.year
        ? '${from.day} ${_month(from)} ${from.year} — ${to.day} ${_month(to)} ${to.year}'
        : days > 1 && from.month == to.month
        ? '${from.day}–${to.day} ${_month(to)} ${to.year}'
        : '${trip.dateLabel} ${to.year}';
    return days > 1 ? '$range  ·  ${_count(days)}' : range;
  }

  String _month(DateTime d) =>
      const ['янв', 'фев', 'мар', 'апр', 'мая', 'июн', 'июл', 'авг', 'сен', 'окт', 'ноя', 'дек'][d.month - 1];
}

/// На телефоне текст под панорамой, на широком экране — на её левом краю.
class TripPostcard extends StatelessWidget {
  final String destination;
  final int? tripId;
  final bool compact;
  final Widget child;
  final Widget? menu;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const TripPostcard({
    super.key,
    required this.child,
    this.destination = '',
    this.tripId,
    this.compact = false,
    this.menu,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final wide = width >= 680;
      final dark = AppTheme.spec.isDark;
      final cover = coverType(tripId);
      final photo = tripPhoto(tripId);
      final art = cover == null ? CityPostcard.forName(destination) : null;
      final tint = cover == 'Вечер'
          ? const Color(0x602030a8)
          : cover == 'Рассвет'
          ? const Color(0x60e15a1d)
          : null;
      final base = dark
          ? Color.alphaBlend(
              art == null
                  ? const Color(0x4025264d)
                  : art.kazan
                  ? const Color(0x80132f36)
                  : const Color(0x80221d34),
              AppColors.sheet,
            )
          : AppColors.sheet;
      final clear = base.withValues(alpha: 0);
      final h = compact ? 128.0 : (width * .52).clamp(144.0, 232.0);
      final radius = BorderRadius.circular(AppRadius.large);
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: AppTheme.spec.isDark
              ? const [BoxShadow(color: Color(0x23000000), blurRadius: 12, offset: Offset(0, 3))]
              : null,
        ),
        child: Material(
          color: base,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Positioned(
                top: 0,
                right: 0,
                left: wide ? (width * .18).floorToDouble() : 0,
                height: wide ? null : h,
                bottom: wide ? 0 : null,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: art ?? TripLandscape(light: cover == 'Рассвет' || (!dark && cover != 'Вечер')),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: tint,
                        image: photo == null ? null : DecorationImage(image: photo, fit: BoxFit.cover),
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: wide ? Alignment.centerLeft : Alignment.bottomCenter,
                            end: wide ? Alignment.centerRight : Alignment.topCenter,
                            colors: [
                              base,
                              base.withValues(alpha: wide ? .90 : .55),
                              clear,
                            ],
                            stops: wide ? const [0, .18, .58] : const [0, .12, .38],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              InkWell(
                onTap: onTap,
                onLongPress: onLongPress,
                child: Container(
                  width: double.infinity,
                  constraints: BoxConstraints(minHeight: wide ? (compact ? 176 : 268) : 0),
                  alignment: Alignment.centerLeft,
                  padding: wide
                      ? EdgeInsets.fromLTRB(32, 30, width * .55, 30)
                      : EdgeInsets.fromLTRB(20, h - 22, 20, 22),
                  child: child,
                ),
              ),
              if (menu != null) Positioned(right: 10, top: 10, child: menu!),
            ],
          ),
        ),
      );
    },
  );
}

class TripOverview extends StatelessWidget {
  final TripSchedule schedule;
  final List<Trip> cities;
  final int actualCents;
  final int planned;
  final bool openable;
  final bool hideMoney;

  const TripOverview({
    super.key,
    required this.schedule,
    required this.cities,
    required this.actualCents,
    required this.planned,
    this.openable = false,
    this.hideMoney = false,
  });

  @override
  Widget build(BuildContext context) {
    final trip = schedule.trip;
    final date = schedule.phase == TripPhase.undated ? null : schedule.dates;
    final wide = MediaQuery.sizeOf(context).width >= 870;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.goldWash(.13),
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TripSymbol(trip.emoji, size: 18),
              const SizedBox(width: 9),
              Flexible(
                child: Text(schedule.status.toUpperCase(), style: kEyebrowStyle.copyWith(color: AppColors.gold)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(trip.name, style: AppText.display(wide ? 46 : 32, height: 1.12)),
        if (date != null) ...[
          const SizedBox(height: 8),
          Text(
            date,
            style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w500),
          ),
        ],
        if (trip.subtitle.isNotEmpty) Text(trip.subtitle, style: TextStyle(color: AppColors.textDim)),
        if (cities.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.route_outlined, size: 18, color: AppColors.textDim),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 7,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final (i, city) in cities.indexed) ...[
                      if (i != 0) Icon(Icons.arrow_forward_rounded, size: 15, color: AppColors.textDim),
                      Text(city.name, style: TextStyle(color: AppColors.textDim, fontSize: 14)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: hideMoney
                  ? Text('Суммы скрыты', style: TextStyle(color: AppColors.textDim))
                  : TripBudget(actualCents: actualCents, planned: planned),
            ),
            if (openable) ...[
              const SizedBox(width: 16),
              Tooltip(
                message: 'Открыть',
                child: CircleAvatar(
                  radius: 21,
                  backgroundColor: AppTheme.spec.buttonBg,
                  foregroundColor: AppTheme.spec.buttonFg,
                  child: const Icon(Icons.arrow_forward_rounded, size: 21),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class TripBudget extends StatelessWidget {
  final int actualCents;
  final int planned;
  final bool compact;

  const TripBudget({super.key, required this.actualCents, required this.planned, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final over = planned > 0 && actualCents > planned * 100;
    final color = over ? AppColors.red : AppColors.gold;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 7,
          runSpacing: 3,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              formatCents(actualCents),
              style: AppText.number(compact ? 19 : 23, color: over ? color : AppColors.text),
            ),
            Text(
              planned > 0 ? 'из ${formatMoney(planned)}' : 'потрачено',
              style: TextStyle(color: AppColors.textDim, fontSize: 13),
            ),
            if (over && compact)
              Text('+${formatCents(actualCents - planned * 100)}', style: TextStyle(color: color, fontSize: 13)),
          ],
        ),
        if (planned > 0) ...[
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: (actualCents / (planned * 100)).clamp(0, 1),
            semanticsLabel: 'Доля бюджета',
            color: color,
            backgroundColor: AppColors.text.withValues(alpha: .13),
            minHeight: compact ? 4 : 6,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          if (!compact) ...[
            const SizedBox(height: 7),
            Text(
              '${over ? "Перерасход" : "Осталось"} ${formatCents((planned * 100 - actualCents).abs())}',
              style: TextStyle(color: over ? color : AppColors.textDim, fontSize: 13),
            ),
          ],
        ] else if (compact)
          const SizedBox(height: 14),
      ],
    );
  }
}
