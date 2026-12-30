import 'package:flutter/material.dart';

/// Original Monkey Studio artwork. Only the large travel scene composites
/// three layers. Thumbnails can use the flattened asset and no ticker.
class AtlasScene extends StatelessWidget {
  const AtlasScene(this.index, {super.key, this.animate = true});
  final int index;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final moving = animate && !MediaQuery.disableAnimationsOf(context);
    final topic = index.clamp(0, 11);
    Widget image(Object name) => Image.asset(
      'assets/atlas/$name.webp',
      fit: BoxFit.cover,
      width: 600,
      height: 300,
      excludeFromSemantics: true,
      filterQuality: FilterQuality.medium,
    );
    final still = image(topic);
    Widget scene = still;
    if (moving) {
      final layers = topic == 0;
      final valley = layers ? image('valley') : still;
      final trees = layers ? image('pines') : null;
      scene = TweenAnimationBuilder<double>(
        key: ValueKey(topic),
        duration: Duration(milliseconds: layers ? 4400 : 3600),
        tween: Tween(begin: 0, end: 1),
        curve: const Cubic(.26, .68, .45, 1),
        child: layers ? image('train') : still,
        builder: (_, t, art) => layers
            ? Stack(
                fit: StackFit.expand,
                children: [
                  valley,
                  Transform.translate(
                    offset: Offset((t - 1) * 90, 0),
                    child: art,
                  ),
                  ?trees,
                ],
              )
            : Transform.scale(
                scale: 1.07 - .07 * t,
                alignment: topic.isEven
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: art,
              ),
      );
    }
    return RepaintBoundary(
      child: AspectRatio(
        aspectRatio: 2,
        child: ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(width: 600, height: 300, child: scene),
          ),
        ),
      ),
    );
  }
}
