import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'games_common.dart';

const arcadeInk = Color(0xff0a1020);
const arcadeText = Color(0xffe6f2ff);
const arcadeDim = Color(0xffa5b7d3);

bool get arcadeDesktop => switch (defaultTargetPlatform) {
  TargetPlatform.macOS || TargetPlatform.windows || TargetPlatform.linux => true,
  _ => false,
};

Color arcadeColor(int player) => Color.lerp(playerColors[player], Colors.white, .18)!;

/// У всех трёх аркад кнопки остаются вне игровых областей.
class ActionFrame extends StatelessWidget {
  final Widget center;
  final Widget child;
  final VoidCallback? onPause;
  final bool paused;
  final String instruction;
  const ActionFrame({
    super.key,
    required this.center,
    required this.child,
    required this.instruction,
    this.onPause,
    this.paused = false,
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: arcadeInk,
    body: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(colors: [Color(0xff162339), arcadeInk], radius: .85),
      ),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => Column(
            children: [
              SizedBox(
                height: box.maxHeight < 420 ? 40 : 52,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Выйти',
                      onPressed: () => Navigator.maybePop(context),
                      icon: const Icon(Icons.arrow_back_rounded, color: arcadeText, size: 21),
                    ),
                    Expanded(
                      child: Center(
                        child: FittedBox(fit: BoxFit.scaleDown, child: center),
                      ),
                    ),
                    IconButton(
                      tooltip: paused ? 'Продолжить' : 'Пауза',
                      onPressed: onPause,
                      icon: Icon(
                        paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                        color: onPause == null ? Colors.transparent : arcadeText,
                        size: 23,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: child),
              if (box.maxHeight > 480)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                  child: Text(
                    instruction,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: arcadeDim,
                      fontSize: 13,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class ArcadeButton extends StatelessWidget {
  const ArcadeButton({super.key, required this.title, required this.onTap});
  final String title;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: onTap,
    icon: const Icon(Icons.play_arrow_rounded, size: 21),
    label: Text(
      title,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
    ),
    style: FilledButton.styleFrom(
      backgroundColor: arcadeText,
      foregroundColor: arcadeInk,
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      shape: const StadiumBorder(),
      shadowColor: Colors.black87,
      elevation: 6,
    ),
  );
}
