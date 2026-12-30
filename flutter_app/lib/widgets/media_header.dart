import 'package:flutter/material.dart';
import '../theme.dart';

/// Wide actions keep their labels, narrow actions expose the same commands
/// with tooltips. Size according to the content pane, not the whole window.
class MediaHeader extends StatelessWidget {
  final String title;
  final String searchLabel;
  final VoidCallback onSearch;
  final VoidCallback? onDownload;
  final VoidCallback? onSuggest;

  const MediaHeader({
    super.key,
    required this.title,
    required this.searchLabel,
    required this.onSearch,
    this.onDownload,
    this.onSuggest,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 680;
      final roomy = constraints.maxWidth >= 470;
      Widget action(String label, IconData icon, VoidCallback tap, bool show, {bool accent = false}) {
        final fg = accent ? AppColors.onGold : AppColors.text;
        return Padding(
          padding: EdgeInsets.only(left: wide ? 10 : 5),
          child: Tooltip(
            message: label,
            child: Material(
              color: accent ? AppColors.gold : AppColors.surfaceHigh,
              shape: RoundedRectangleBorder(
                side: accent ? BorderSide.none : BorderSide(color: AppColors.border),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: tap,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 42, minHeight: 44),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: show ? (wide ? 16 : 9) : 9),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, color: fg, size: 19),
                        if (show) ...[
                          const SizedBox(width: 6),
                          Text(
                            label,
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: fg),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }

      return Padding(
        padding: EdgeInsets.fromLTRB(wide ? 26 : 14, wide ? 20 : 10, wide ? 26 : 14, 6),
        child: Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(title, style: AppText.display(wide ? 42 : 30, height: 1.25)),
              ),
            ),
            Expanded(
              flex: wide ? 3 : 4,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    action(
                      wide ? searchLabel : 'Поиск',
                      Icons.search_rounded,
                      onSearch,
                      wide || onSuggest == null,
                    ),
                    if (onDownload != null)
                      action('Скачанное', Icons.download_for_offline_outlined, onDownload!, true),
                    if (onSuggest != null)
                      action(
                        'Подобрать',
                        Icons.auto_awesome_rounded,
                        onSuggest!,
                        roomy || onDownload == null,
                        accent: true,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
