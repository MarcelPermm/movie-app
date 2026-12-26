import 'package:flutter/material.dart';
import '../core/local_ledger.dart';
import '../theme.dart';
import '../widgets/common.dart';

Future<void> showStatementReview(BuildContext context, List<ReviewRow> rows) =>
    showDialog<void>(context: context, builder: (_) => _Review(rows));

class _Review extends StatefulWidget {
  final List<ReviewRow> rows;
  const _Review(this.rows);

  @override
  State<_Review> createState() => _ReviewState();
}

class _ReviewState extends State<_Review> {
  String _query = '';

  String money(int cents) => formatCents(cents, fixed: true);

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows
        .where(
          (e) => [
            e.label,
            e.group,
            e.date.split('-').reversed.join('.'),
            money(e.cents).replaceAll(' ', ''),
          ].join(' ').toLowerCase().contains(_query),
        )
        .toList();
    final total = rows.fold<int>(0, (sum, e) => sum + e.cents);
    final dim = TextStyle(fontSize: 13, color: AppColors.textDim);
    return Dialog(
      backgroundColor: AppColors.sheet,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
          child: LayoutBuilder(
            builder: (context, box) {
              final compact = box.maxHeight < 330;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (box.maxHeight >= 168)
                    Row(
                      children: [
                        Expanded(child: Text('На сверке', style: AppText.display(24))),
                        CloseButton(onPressed: () => Navigator.of(context).pop()),
                      ],
                    ),
                  if (!compact) ...[
                    Text('Операции из выписки за все месяцы. В бюджет они не входят.', style: dim),
                    const SizedBox(height: 16),
                  ],
                  if (box.maxHeight > 98)
                    TextField(
                      decoration: const InputDecoration(
                        hintText: 'Название, дата или сумма',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                      onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                    ),
                  if (!compact)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          Expanded(child: Text('Операций · ${rows.length}', style: dim)),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(money(total), style: AppText.number(20, color: AppColors.gold)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: rows.isEmpty
                        ? const Center(child: Text('Ничего не найдено'))
                        : ListView.separated(
                            key: ValueKey(_query),
                            itemCount: rows.length,
                            separatorBuilder: (_, _) => const Divider(),
                            itemBuilder: (context, i) {
                              final e = rows[i];
                              final date = e.date.split('-').reversed.join('.');
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            e.label,
                                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Text(money(e.cents), style: AppText.number(15)),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text('$date  ·  ${e.group}  ·  стр. ${e.page}', style: dim),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
