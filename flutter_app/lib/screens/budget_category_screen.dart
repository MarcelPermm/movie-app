import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/budget_repository.dart';
import '../models/budget.dart';
import '../models/json.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/planner.dart';

class BudgetCategoryScreen extends StatelessWidget {
  final int categoryId;
  final VoidCallback onAdd;
  final ValueChanged<Expense> onEdit;

  const BudgetCategoryScreen({
    super.key,
    required this.categoryId,
    required this.onAdd,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<BudgetRepository>();
    final owner = repo.limitOwner(categoryId);
    final category = repo.budgetCategories.where((c) => c.id == owner).firstOrNull;
    if (category == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyHint(emoji: '💸', text: 'Категория не найдена'),
      );
    }

    final members = repo.activeLimits.project(repo.categories).owners;
    final own = repo.expensesByDate.where((e) => (members[e.categoryId] ?? e.categoryId) == owner).toList();
    final total = own.fold<int>(0, (sum, e) => sum + e.cents);
    final plan = BudgetRepository.isTravelCategory(category) ? 0 : category.planMonthly * 100;
    final over = plan > 0 && total > plan;
    final color = over ? AppColors.red : AppColors.gold;
    return Scaffold(
      appBar: AppBar(
        title: Text(category.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [IconButton(tooltip: 'Новая трата', icon: const Icon(Icons.add), onPressed: onAdd)],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 740),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 48),
            children: [
              PlannerPanel(
                accent: color,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${monthNames[repo.month.month - 1]} ${repo.month.year}  ·  Потрачено',
                      style: kEyebrowStyle,
                    ),
                    const SizedBox(height: 10),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        formatCents(total),
                        style: AppText.number(42, color: over ? color : AppColors.text),
                      ),
                    ),
                    if (plan > 0) ...[
                      const SizedBox(height: 16),
                      LinearProgressIndicator(
                        value: (total / plan).clamp(0.0, 1.0),
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        backgroundColor: AppColors.border,
                        color: color,
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 10,
                          children: [
                            Text('План ${formatCents(plan)}', style: TextStyle(color: AppColors.textDim)),
                            Text(
                              '${over ? 'Перерасход' : 'Остаток'} ${formatCents((plan - total).abs())}',
                              style: TextStyle(color: over ? color : AppColors.green),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              PlannerPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('История трат', style: AppText.display(21)),
                    const SizedBox(height: 12),
                    if (own.isEmpty)
                      Text(
                        'В этой категории за месяц ничего нет',
                        style: TextStyle(color: AppColors.textDim),
                      ),
                    for (final e in own)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        onTap: () => onEdit(e),
                        title: Text(e.label, maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          [
                            _dayLabel(e.date),
                            if ((e.merchant?.isNotEmpty ?? false) && (e.note?.isNotEmpty ?? false)) e.note!,
                          ].join('  ·  '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .36),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              formatCents(e.cents),
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: onAdd,
                      icon: const Icon(Icons.add),
                      label: const Text('Добавить трату'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _monthsShort = [
  'января',
  'февраля',
  'марта',
  'апреля',
  'мая',
  'июня',
  'июля',
  'августа',
  'сентября',
  'октября',
  'ноября',
  'декабря',
];

String _dayLabel(String date) {
  final d = parseDate(date);
  if (d == null) return date;
  return '${d.day} ${_monthsShort[d.month - 1]}';
}
