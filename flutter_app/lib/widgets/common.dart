import 'package:flutter/material.dart';

import '../data/local_first_repository.dart';
import '../theme.dart';

/// Состояние синхронизации: крутилка, счётчик неотправленного или «офлайн».
/// Ничего не показывает, когда всё в порядке — чтобы не мельтешить.
class SyncBadge extends StatelessWidget {
  final LocalFirstRepository repo;
  const SyncBadge(this.repo, {super.key});

  @override
  Widget build(BuildContext context) {
    if (repo.syncing) {
      return SizedBox(
        height: 13,
        width: 13,
        child: CircularProgressIndicator(strokeWidth: 1.6, color: AppColors.goldDim),
      );
    }
    if (repo.pendingWrites > 0) {
      return _pill('↑ ${repo.pendingWrites}', AppColors.blue, 'Ждёт отправки на сервер');
    }
    if (repo.lastError != null) {
      return _pill('офлайн', AppColors.textDim, repo.lastError!);
    }
    return const SizedBox.shrink();
  }

  Widget _pill(String text, Color color, String tooltip) => Tooltip(
    message: tooltip,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
      child: Text(text, style: TextStyle(color: color, fontSize: 11)),
    ),
  );
}

/// Заголовок раздела с кнопками справа.
class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  const SectionHeader({super.key, required this.title, this.subtitle, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(MediaQuery.sizeOf(context).width < 600 ? 16 : 24, 19, 14, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.display(MediaQuery.sizeOf(context).width < 600 ? 26 : 34, height: 1.25)),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(subtitle!, style: TextStyle(color: AppColors.textDim, fontSize: 12.5)),
                  ),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

/// Подсказка на месте пустого списка. Внутри ListView, чтобы работал
/// жест «потянуть вниз».
class EmptyHint extends StatelessWidget {
  final String text;
  final String emoji;

  const EmptyHint({super.key, required this.text, this.emoji = '🌱'});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(top: 90),
      children: [
        // Встроенные значки работают и без загрузки шрифтов из сети.
        Center(
          child: Container(
            height: 76,
            width: 76,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.surface,
              border: Border.all(color: AppColors.border),
              boxShadow: AppShadow.card,
            ),
            alignment: Alignment.center,
            child: Icon(
              switch (emoji) {
                '💸' => Icons.account_balance_wallet_outlined,
                '⚠' => Icons.error_outline_rounded,
                '🎭' => Icons.theater_comedy_outlined,
                '📚' => Icons.menu_book_rounded,
                '🎁' => Icons.card_giftcard_rounded,
                '🎯' => Icons.track_changes_rounded,
                '📝' => Icons.edit_note_rounded,
                '📋' => Icons.checklist_rounded,
                '🔍' => Icons.search_rounded,
                '📊' => Icons.bar_chart_rounded,
                '🎬' || '🍿' => Icons.movie_outlined,
                '📺' => Icons.tv_rounded,
                '✈️' => Icons.flight_takeoff_rounded,
                _ => Icons.auto_awesome_outlined,
              },
              size: 32,
              color: AppColors.gold,
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textDim, fontSize: 14, height: 1.55),
        ),
      ],
    );
  }
}

/// Переключатель из двух-трёх вариантов — тот же, что в шапке сайта.
class SegmentedToggle<T> extends StatelessWidget {
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  const SegmentedToggle({super.key, required this.value, required this.options, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: options.entries.map((e) {
          final active = e.key == value;
          return MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => onChanged(e.key),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
                decoration: BoxDecoration(
                  gradient: active ? AppColors.goldGradient : null,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  boxShadow: active
                      ? const [BoxShadow(color: Color(0x55000000), blurRadius: 10, offset: Offset(0, 3))]
                      : null,
                ),
                child: Text(
                  e.value,
                  style: TextStyle(
                    color: active ? AppColors.bg : AppColors.textDim,
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Переключение периода стрелками: «‹ Август 2026 ›».
class PeriodStepper extends StatelessWidget {
  final String label;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  const PeriodStepper({super.key, required this.label, required this.onPrev, required this.onNext});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          onPressed: onPrev,
          icon: Icon(Icons.chevron_left, color: AppColors.textDim),
          visualDensity: VisualDensity.compact,
        ),
        Text(
          label,
          style: TextStyle(color: AppColors.text, fontSize: 14, fontWeight: FontWeight.w600),
        ),
        IconButton(
          onPressed: onNext,
          icon: Icon(Icons.chevron_right, color: AppColors.textDim),
          visualDensity: VisualDensity.compact,
        ),
      ],
    );
  }
}

/// Круглая кнопка «добавить» в заголовке раздела.
class AddButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String tooltip;

  const AddButton({super.key, required this.onPressed, this.tooltip = 'Добавить'});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(Icons.add, color: AppColors.bg),
      style: IconButton.styleFrom(
        backgroundColor: AppColors.gold,
        minimumSize: const Size(36, 36),
        padding: EdgeInsets.zero,
      ),
    );
  }
}

/// Диалог с одним текстовым полем — им создаётся почти всё:
/// задача, цель, список, категория.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String hint = '',
  String initial = '',
  String confirmLabel = 'Добавить',
  TextInputType? keyboardType,
}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.sheet,
      title: Text(title, style: TextStyle(color: AppColors.text, fontSize: 17)),
      content: TextField(
        controller: controller,
        autofocus: true,
        keyboardType: keyboardType,
        decoration: InputDecoration(hintText: hint),
        style: TextStyle(color: AppColors.text),
        onSubmitted: (v) => Navigator.pop(dialogContext, v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text('Отмена', style: TextStyle(color: AppColors.textDim)),
        ),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: Text(confirmLabel)),
      ],
    ),
  );
}

/// Подтверждение удаления — везде одинаковое.
Future<bool> confirmDelete(BuildContext context, String what) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.sheet,
      title: Text('Удалить?', style: TextStyle(color: AppColors.text, fontSize: 17)),
      content: Text(what, style: TextStyle(color: AppColors.textDim)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text('Отмена', style: TextStyle(color: AppColors.textDim)),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.red, foregroundColor: Colors.white),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Удалить'),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Поле ввода не использует разделители тысяч и знак валюты.
String editableMoney(int cents) => formatCents(cents).replaceAll(' ', '').replaceAll('₽', '');

int? parseMoneyCents(String text) {
  final v = text.replaceAll(RegExp(r'\s'), '');
  final match = RegExp(r'^(\d+)(?:[.,](\d{1,2}))?$').firstMatch(v);
  if (match == null) return null;
  return int.tryParse('${match[1]}${(match[2] ?? '').padRight(2, '0')}');
}

/// Денежные значения из выписки считаются в целых копейках до вывода на экран.
String formatCents(int cents, {bool fixed = false}) {
  if (cents % 100 == 0 && !fixed) return formatMoney(cents ~/ 100);
  final digits = formatMoney(cents.abs() ~/ 100).replaceFirst(' ₽', '');
  final fraction = (cents.abs() % 100).toString().padLeft(2, '0');
  return '${cents < 0 ? '−' : ''}$digits,$fraction ₽';
}

/// Разбивка сумм по разрядам: 12 500 ₽.
String formatMoney(num value) {
  final digits = value.round().abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(' ');
    buffer.write(digits[i]);
  }
  return '${value < 0 ? '−' : ''}$buffer ₽';
}

const monthNames = [
  'Январь',
  'Февраль',
  'Март',
  'Апрель',
  'Май',
  'Июнь',
  'Июль',
  'Август',
  'Сентябрь',
  'Октябрь',
  'Ноябрь',
  'Декабрь',
];
