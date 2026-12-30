import 'package:flutter/material.dart';

import '../theme.dart';

/// Общая шапка планировщика. Ширина считается по свободному месту рядом
/// с навигацией, в том числе в неполноэкранном окне Windows.
class PlannerPage extends StatelessWidget {
  final String title;
  final String? subtitle;
  final TextStyle? subtitleStyle;
  final String actionLabel;
  final VoidCallback onAdd;
  final bool showAdd;
  final List<Widget> tools;
  final Widget child;

  const PlannerPage({
    super.key,
    required this.title,
    this.subtitle,
    this.subtitleStyle,
    required this.actionLabel,
    required this.onAdd,
    this.showAdd = true,
    this.tools = const [],
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1200),
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 740;
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final compact = box.maxHeight < 410;
            final inline = box.maxWidth >= 820 * scale;
            final tiny = box.maxWidth < 385 * scale;
            final inset = wide ? 30.0 : 16.0;
            final heading = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.display(wide ? 38 : 29, height: 1.14),
                ),
                if (!compact && subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.textDim, fontSize: wide ? 14 : 13).merge(subtitleStyle),
                  ),
                ],
              ],
            );
            final controls = SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(mainAxisSize: MainAxisSize.min, children: tools),
            );
            return Padding(
              padding: EdgeInsets.symmetric(horizontal: inset),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (box.maxHeight >= 116) ...[
                    SizedBox(height: compact ? 4 : (wide ? 28 : 16)),
                    Row(
                      children: [
                        Expanded(child: heading),
                        const SizedBox(width: 10),
                        if (inline && tools.isNotEmpty) ...[
                          ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: box.maxWidth * .44),
                            child: controls,
                          ),
                          const SizedBox(width: 14),
                        ],
                        if (showAdd)
                          Tooltip(
                            message: actionLabel,
                            child: FilledButton(
                              onPressed: onAdd,
                              style: FilledButton.styleFrom(
                                minimumSize: Size.square(wide ? 46 : 44),
                                padding: EdgeInsets.symmetric(horizontal: tiny ? 10 : (wide ? 20 : 14)),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(AppRadius.pill),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.add_rounded, size: 22, semanticLabel: tiny ? actionLabel : null),
                                  if (!tiny) ...[
                                    const SizedBox(width: 7),
                                    Text(
                                      actionLabel,
                                      style: TextStyle(
                                        fontFamily: AppTheme.spec.bodyFont,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (!inline && tools.isNotEmpty && box.maxHeight >= 185) ...[
                      if (!compact) const SizedBox(height: 10),
                      controls,
                    ],
                    SizedBox(
                      height: compact
                          ? 6
                          : wide
                          ? 24
                          : 14,
                    ),
                  ],
                  Expanded(child: child),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Матовая поверхность с лёгким оттенком раздела. В «Стекле» затемняем
/// фон под текстом, сохраняя сквозь него общий градиент окна.
class PlannerPanel extends StatelessWidget {
  final EdgeInsetsGeometry padding;
  final Color? accent;
  final Widget child;

  const PlannerPanel({super.key, this.padding = const EdgeInsets.all(20), this.accent, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.spec;
    final glass = theme.cardStyle == CardStyle.glass;
    final base = glass ? const Color(0x82221B32) : theme.surface;
    final tint = accent ?? (glass ? Colors.white : base);
    final radius = BorderRadius.circular(AppRadius.medium);
    final decoration = BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.alphaBlend(tint.withValues(alpha: accent == null ? .055 : (theme.isDark ? .14 : .10)), base),
          base,
        ],
      ),
      borderRadius: radius,
      border: Border.all(color: glass ? const Color(0x26FFFFFF) : theme.border),
      boxShadow: [
        if (theme.cardStyle == CardStyle.tile || glass)
          BoxShadow(
            color: Colors.black.withValues(alpha: glass ? .08 : .035),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
      ],
    );
    return DecoratedBox(
      decoration: decoration,
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}
