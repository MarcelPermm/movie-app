import 'package:flutter/material.dart';
import '../theme.dart';
import 'adventure.dart';
import 'art.dart';

export 'adventure.dart';

Color _ink(Color shade) {
  if (AppColors.bg.computeLuminance() < .32) return shade;
  final hsl = HSLColor.fromColor(shade);
  return hsl.withLightness(.30).withSaturation(.65).toColor();
}

class StoryPage extends StatelessWidget {
  const StoryPage({
    super.key,
    required this.kind,
    required this.title,
    this.eyebrow,
    required this.children,
    this.actions = const [],
    this.compact = false,
    this.step,
  });
  final Adventure kind;
  final String title;
  final String? eyebrow;
  final List<Widget> children, actions;
  final bool compact;
  final Object? step;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 550;
    final short = MediaQuery.sizeOf(context).height < 510;
    final brief = compact || short;
    final inset = narrow ? 14.0 : 24.0;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(
          kind.title,
          style: AppText.display(narrow ? 17 : 20, height: 1.25),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        titleSpacing: 0,
        actions: actions,
      ),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: SingleChildScrollView(
              key: ValueKey(step),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(inset, brief ? 8 : 14, inset, 36),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (brief) ...[
                    if (eyebrow != null) Text(eyebrow!, style: kEyebrowStyle.copyWith(color: _ink(kind.tint))),
                    const SizedBox(height: 5),
                    Text(title, style: AppText.display(narrow ? 23 : 27, height: 1.18)),
                  ] else
                    StoryBanner(kind: kind, eyebrow: eyebrow ?? kind.genre, title: title),
                  for (final child in children) ...[const SizedBox(height: 14), child],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class StoryBanner extends StatelessWidget {
  const StoryBanner({super.key, required this.kind, required this.eyebrow, required this.title});
  final Adventure kind;
  final String eyebrow, title;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final small = box.maxWidth < 440;
      return ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.large),
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            Positioned.fill(child: AdventureArt(kind: kind)),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [const Color(0xff0f101e), const Color(0xee101525), Color(small ? 0x44101525 : 0x00101525)],
                    stops: const [0, .28, .82],
                  ),
                ),
              ),
            ),
            Container(
              constraints: BoxConstraints(minHeight: small ? 120 : 142),
              alignment: Alignment.centerLeft,
              padding: EdgeInsets.fromLTRB(small ? 16 : 24, 20, box.maxWidth * (small ? .27 : .40), 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    eyebrow,
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: kind.tint, height: 1.35),
                  ),
                  const SizedBox(height: 7),
                  Text(title, style: AppText.display(small ? 23 : 30, color: Colors.white, height: 1.14)),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class StoryPanel extends StatelessWidget {
  const StoryPanel({super.key, required this.child, this.tint, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final Color? tint;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Material(
    color: tint == null ? AppColors.surface : Color.alphaBlend(tint!.withValues(alpha: .09), AppColors.surface),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.medium),
      side: BorderSide(color: tint == null ? AppColors.border : _ink(tint!).withValues(alpha: .27)),
    ),
    child: Padding(padding: padding, child: child),
  );
}

class StoryChoice extends StatelessWidget {
  const StoryChoice({
    super.key,
    required this.label,
    required this.onTap,
    this.detail,
    this.icon,
    this.selected = false,
    this.tint,
  });
  final String label;
  final String? detail;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool selected;
  final Color? tint;
  @override
  Widget build(BuildContext context) {
    final color = tint == null ? AppColors.gold : _ink(tint!);
    final enabled = onTap != null;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.medium),
      side: BorderSide(color: selected ? color : AppColors.border, width: selected ? 1.5 : 1),
    );
    return Semantics(
      selected: selected,
      button: true,
      enabled: enabled,
      child: Material(
        color: selected ? Color.alphaBlend(color.withValues(alpha: .11), AppColors.surface) : AppColors.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: shape,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, color: enabled ? color : AppColors.textDim, size: 22),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.35,
                          fontWeight: FontWeight.w700,
                          color: enabled || selected ? AppColors.text : AppColors.textDim,
                        ),
                      ),
                      if (detail != null) ...[
                        const SizedBox(height: 4),
                        Text(detail!, style: TextStyle(height: 1.42, color: AppColors.textDim, fontSize: 13)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : enabled
                      ? Icons.chevron_right_rounded
                      : Icons.lock_outline_rounded,
                  color: selected ? color : AppColors.textDim,
                  size: 19,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
