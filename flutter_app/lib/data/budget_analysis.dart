import '../models/json.dart';
import '../widgets/common.dart' show formatCents, monthNames;
import 'budget_history.dart';
import 'budget_limits.dart';

String shortDate(DateTime d) => ymd(d).split('-').reversed.join('.');
String monthTitle(SpendMonth m) => '${monthNames[m.start.month - 1]} ${m.start.year}';

/// Only these fixed group names may be used in the opt-in online summary.
/// The catalog and free-form labels never become prompt text.
enum SpendGroup {
  meals('Кафе и доставка', 'Попробуйте заменить один заказ домашним ужином.'),
  leisure('Досуг', 'Выберите одну встречу, которую можно провести дешевле.'),
  media('Подписки и игры', 'Проверьте, какими подписками вы не пользовались в этом месяце.'),
  taxi('Такси', 'Посмотрите, для какой дневной поездки подойдёт общественный транспорт.'),
  travel('Поездки'),
  groceries('Продукты'),
  transport('Транспорт'),
  other('Остальное');

  final String title;
  final String? tip;
  const SpendGroup(this.title, [this.tip]);

  static SpendGroup of(String key) => switch (key) {
    'кафе' || 'ресторан' || 'кафе/ресторан' || 'кафе и рестораны' || 'доставка еды' || 'кофейни' => meals,
    'развлечения' || 'бар' || 'бары' || 'алкоголь' || 'алкоголь/бар' || 'досуг' => leisure,
    'подписки' || 'подписки/игры' || 'игры' => media,
    'такси' => taxi,
    'путешествия' || 'поездки' => travel,
    'продукты' => groceries,
    'такси/транспорт' || 'транспорт' || 'билеты/транспорт' || 'азс/топливо' => transport,
    _ => other,
  };
}

class SpendLine {
  final String name, key;
  final SpendGroup group;
  final int cents, count;
  const SpendLine(this.name, this.key, this.group, this.cents, this.count);
  int get average => (cents / count).round();
  String share(int total) {
    final n = (100 * cents / total).round();
    return n == 0 ? '<1%' : '$n%';
  }
}

class BudgetAnalysis {
  final List<SpendMonth> months;
  late final List<SpendLine> lines;
  late final List<SpendLine> flexible;
  late final int total, count, held;
  late final String first, last;
  BudgetAnalysis(this.months) {
    final all = months.expand((m) => m.records).toList()..sort((a, b) => a.date.compareTo(b.date));
    first = all.isEmpty ? '' : shortDate(DateTime.parse(all.first.date));
    last = all.isEmpty ? '' : shortDate(DateTime.parse(all.last.date));
    held = months.fold(0, (n, m) => n + m.held);
    count = all.length;
    total = months.fold(0, (n, m) => n + m.total);
    final byKey = <String, SpendLine>{};
    for (final r in all) {
      final name = r.label.trim().isEmpty ? 'Без категории' : r.label.trim();
      final key = r.trip ? '#trips' : 'category:${categoryKey(name)}';
      final old = byKey[key];
      byKey[key] = SpendLine(
        old?.name ?? name,
        key,
        r.trip ? SpendGroup.travel : SpendGroup.of(categoryKey(name)),
        r.cents + (old?.cents ?? 0),
        1 + (old?.count ?? 0),
      );
    }
    lines = byKey.values.toList()..sort((a, b) => b.cents.compareTo(a.cents));
    flexible = lines.where((l) => l.group.tip != null).toList();
  }

  bool get quarter => months.length == 3;
  Map<SpendGroup, int> get groupTotals {
    final totals = <SpendGroup, int>{};
    for (final l in lines) {
      totals[l.group] = (totals[l.group] ?? 0) + l.cents;
    }
    return totals;
  }

  /// Equal calendar windows keep a partial current month comparable.
  /// Skip the comparison if even one month is missing or unverified.
  ({int days, int delta, int percent})? get comparison {
    if (!quarter || months.any((m) => m.offline || m.missing || m.records.isEmpty)) return null;
    final lastEntry = months.last.records
        .map((r) => int.parse(r.date.substring(8)))
        .reduce((a, b) => a > b ? a : b);
    final days = months.fold<int>(lastEntry, (n, m) => n < m.end.day ? n : m.end.day);
    int amount(SpendMonth m) => m.records
        .where((e) => int.parse(e.date.substring(8)) <= days && !e.trip)
        .fold(0, (v, e) => v + e.cents);
    final first = amount(months.first);
    final second = amount(months[1]);
    if (first == 0 || second == 0) return null;
    final baseline = (first + second + 1) ~/ 2;
    final current = amount(months.last);
    if (current == 0) return null;
    final delta = current - baseline;
    return (days: days, delta: delta, percent: (100 * delta / baseline).round());
  }

  String get comparisonText {
    final c = comparison;
    if (c == null) return '';
    final change = c.percent == 0
        ? 'примерно на уровне среднего'
        : 'на ${formatCents(c.delta.abs())} (${c.percent.abs()}%) ${c.delta > 0 ? 'выше' : 'ниже'} среднего';
    final period = c.days == 1 ? 'За 1-е число' : 'С 1-го по ${c.days}-е число';
    return '$period расходы без поездок в последнем месяце $change за те же даты двух предыдущих месяцев.';
  }

  String get period => '${shortDate(months.first.start)} — ${shortDate(months.last.end)}';
  String get coverage {
    final missing = months.where((m) => m.missing).map(monthTitle).join(', ').toLowerCase();
    final cached = months.where((m) => m.offline && !m.missing).map(monthTitle).join(', ').toLowerCase();
    return [
      if (months.any((m) => m.damaged)) 'Не удалось прочитать локальные расходы.',
      if (missing.isNotEmpty) 'Неполные данные за $missing.',
      if (cached.isNotEmpty) 'Сохранённые данные за $cached. Суммы могли измениться.',
      if (held > 0) 'На сверке — $held. Эти операции исключены.',
    ].join(' ');
  }

  String get insight {
    if (lines.isEmpty) return 'За этот период нет доступных расходов.';
    final top = lines.first;
    final extra = flexible.firstOrNull;
    return [
      'Больше всего ушло на «${top.name}» — ${formatCents(top.cents)} (${top.share(total)}).',
      if (extra != null)
        '${top == extra ? 'Здесь' : 'В категории «${extra.name}»'} ${extra.count == 1 ? 'одна покупка.' : '${extra.count} ${_purchases(extra.count)}, в среднем по ${formatCents(extra.average)}.'}',
      if (extra == null) 'Категорий для автоматического предложения экономии пока нет.',
    ].join(' ');
  }

  static String _purchases(int n) {
    if (n % 100 >= 11 && n % 100 <= 14) return 'покупок';
    return switch (n % 10) {
      1 => 'покупка',
      2 || 3 || 4 => 'покупки',
      _ => 'покупок',
    };
  }

  String report(BudgetScenario scenario) => [
    'Monkey App · Разбор бюджета',
    period,
    'Учтено операций — $count  ·  ${formatCents(total)}',
    if (count > 0) 'Даты записей — $first — $last',
    if (coverage.isNotEmpty) coverage,
    '',
    insight,
    if (comparisonText.isNotEmpty) comparisonText,
    if (quarter) ...[
      '',
      'По месяцам',
      for (final m in months)
        '${monthTitle(m)}  ·  ${m.records.isEmpty && m.missing ? 'нет данных' : formatCents(m.total)}${m.missing ? ' (неполные данные)' : ''}',
    ],
    '',
    'По категориям  ·  сумма  ·  доля  ·  число операций',
    for (final line in lines)
      '${line.name}  ·  ${formatCents(line.cents)}  ·  ${line.share(total)}  ·  ${line.count}',
    if (scenario.chosen.isNotEmpty) ...[
      '',
      'Вариант на такой же период при прежних расходах',
      'Сократить на ${scenario.percent}% расходы по выбранным категориям',
      for (final line in scenario.chosen)
        '${line.name}  ·  экономия ${formatCents(scenario.savingFor(line))}',
      'Можно высвободить ${formatCents(scenario.saving)}. Расходы составят ${formatCents(total - scenario.saving)}.',
      scenario.tip,
    ],
    '',
    'Расчёт по внесённым операциям. Плановые платежи и будущие даты исключены.',
  ].join('\r\n');
}

/// Replay the same period with a different spending pattern. Never changes
/// actual transactions, plans, or the balance on the main budget page.
class BudgetScenario {
  final BudgetAnalysis analysis;
  final int percent;
  final List<SpendLine> chosen;
  final int? income;
  final int target;
  BudgetScenario(
    this.analysis, {
    required Set<String> selected,
    this.percent = 15,
    this.income,
    this.target = 0,
  }) : assert(percent >= 0 && percent <= 100),
       chosen = analysis.flexible.where((l) => selected.contains(l.key)).toList();
  int savingFor(SpendLine l) => (l.cents * percent + 50) ~/ 100;
  int get saving => chosen.fold(0, (n, l) => n + savingFor(l));
  int? get left => income == null ? null : income! - analysis.total - target;
  int? get after => left == null ? null : left! + saving;
  String get tip {
    if (chosen.isEmpty) return 'Выберите категорию для расчёта.';
    final line = chosen.first;
    return '${line.group.tip} Ориентир для «${line.name}» на такой же срок — ${formatCents(line.cents - savingFor(line))}.';
  }

  /// Deliberately built from an allowlist. Money, dates, user labels, IDs
  /// and raw transactions are not available to the chat transport.
  static String _shares(BudgetAnalysis a) {
    return a.groupTotals.entries
        .map((e) {
          final share = (100 * e.value / a.total).round();
          return '${e.key.title} ${share == 0 ? '<1' : share}%';
        })
        .join(', ');
  }

  String get shareable {
    final comparison = analysis.comparison;
    return [
      analysis.quarter ? 'Период до трёх месяцев.' : 'Период до месяца.',
      'Доли округлены. ${_shares(analysis)}.',
      if (analysis.quarter && analysis.months.last.total > 0)
        'Отдельно за последний месяц в периоде — ${_shares(BudgetAnalysis([analysis.months.last]))}.',
      if (comparison != null)
        'Расходы без поездок за равное число дней в последнем месяце относительно среднего двух предыдущих — ${comparison.percent > 0 ? '+' : ''}${comparison.percent}%.',
      if (analysis.months.any((m) => m.missing || m.offline)) 'Данные могут быть неполными.',
      if (chosen.isNotEmpty)
        'Сценарий −$percent% по выбранным статьям из групп «${chosen.map((l) => l.group.title).toSet().join('», «')}». Это около ${(100 * saving / analysis.total).toStringAsFixed(1)}% всех расходов.',
      if (left != null)
        'После расходов${target > 0 ? ' и цели накоплений' : ''} ${left! < 0 ? 'есть дефицит' : 'дефицита нет'}. Со сценарием ${after! < 0 ? 'остался бы дефицит' : 'хватило бы дохода'}.',
    ].join(' ');
  }
}
