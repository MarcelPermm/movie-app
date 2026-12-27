import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

int? gameDigit(LogicalKeyboardKey key) {
  const digits = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,
    LogicalKeyboardKey.digit8,
    LogicalKeyboardKey.digit9,
  ];
  const pad = [
    LogicalKeyboardKey.numpad1,
    LogicalKeyboardKey.numpad2,
    LogicalKeyboardKey.numpad3,
    LogicalKeyboardKey.numpad4,
    LogicalKeyboardKey.numpad5,
    LogicalKeyboardKey.numpad6,
    LogicalKeyboardKey.numpad7,
    LogicalKeyboardKey.numpad8,
    LogicalKeyboardKey.numpad9,
  ];
  final index = digits.contains(key) ? digits.indexOf(key) : pad.indexOf(key);
  return index == -1 ? null : index + 1;
}

AxisDirection? gameDirection(KeyEvent event) {
  final key = event.physicalKey;
  if (key == PhysicalKeyboardKey.keyW || event.logicalKey == LogicalKeyboardKey.arrowUp) {
    return AxisDirection.up;
  }
  if (key == PhysicalKeyboardKey.keyS || event.logicalKey == LogicalKeyboardKey.arrowDown) {
    return AxisDirection.down;
  }
  if (key == PhysicalKeyboardKey.keyA || event.logicalKey == LogicalKeyboardKey.arrowLeft) {
    return AxisDirection.left;
  }
  if (key == PhysicalKeyboardKey.keyD || event.logicalKey == LogicalKeyboardKey.arrowRight) {
    return AxisDirection.right;
  }
  return null;
}

bool gameActivate(LogicalKeyboardKey k) =>
    k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter;

int moveCursor(int pos, int width, int height, AxisDirection d) {
  final r = pos ~/ width, c = pos % width;
  return switch (d) {
    AxisDirection.left => r * width + (c - 1) % width,
    AxisDirection.right => r * width + (c + 1) % width,
    AxisDirection.up => (r - 1) % height * width + c,
    AxisDirection.down => (r + 1) % height * width + c,
  };
}

class TableControls extends StatelessWidget {
  final Widget child;
  final bool Function(KeyEvent event) handle;
  const TableControls({super.key, required this.child, required this.handle});
  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: (node, event) {
      if (event is KeyUpEvent ||
          ModalRoute.of(context)?.isCurrent == false ||
          HardwareKeyboard.instance.isControlPressed ||
          HardwareKeyboard.instance.isAltPressed) {
        return KeyEventResult.ignored;
      }
      if (event is KeyRepeatEvent && gameDirection(event) == null) return KeyEventResult.ignored;
      return handle(event) ? KeyEventResult.handled : KeyEventResult.ignored;
    },
    child: Builder(
      builder: (ctx) => Listener(onPointerDown: (_) => Focus.of(ctx).requestFocus(), child: child),
    ),
  );
}

class TableSurface extends StatelessWidget {
  final Widget child;
  final Color shade;
  final double radius;
  const TableSurface({
    super.key,
    required this.child,
    this.shade = const Color(0xff1a2944),
    this.radius = 22,
  });
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color.lerp(shade, Colors.white, .11)!, shade, Color.lerp(shade, Colors.black, .26)!],
      ),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: const Color(0x27ffffff)),
      boxShadow: [
        BoxShadow(color: Color.lerp(shade, Colors.black, .48)!, offset: const Offset(0, 4)),
        const BoxShadow(color: Color(0x29000000), blurRadius: 20, offset: Offset(0, 9)),
      ],
    ),
    child: child,
  );
}

class TableHint extends StatelessWidget {
  final String text;
  const TableHint(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
    child: Text(
      text,
      style: TextStyle(fontSize: 12.5, color: AppColors.textDim),
      textAlign: TextAlign.center,
    ),
  );
}

Duration gameMotion(BuildContext context, int millis) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : Duration(milliseconds: millis);
