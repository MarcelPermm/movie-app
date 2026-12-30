import 'package:flutter/material.dart';
import 'adventure.dart';
import 'catalog.dart';
import 'mystery.dart';
import 'parallel.dart';
import 'alibi.dart';
import 'call.dart';
import 'twin.dart';
import 'rpg.dart';

class AdventureHub extends StatelessWidget {
  const AdventureHub({super.key});

  static Future<void> show(BuildContext context) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => Scaffold(appBar: AppBar(), body: const AdventureHub()),
    ),
  );

  static Future<void> launch(BuildContext context, Adventure kind) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      settings: RouteSettings(name: 'adventures/${kind.name}'),
      builder: (_) => switch (kind) {
        Adventure.mystery => const MysteryScreen(),
        Adventure.parallel => const ParallelScreen(),
        Adventure.alibi => const AlibiScreen(),
        Adventure.call => const CallScreen(),
        Adventure.twin => const TwinScreen(),
        Adventure.rpg => const RpgScreen(),
      },
    ),
  );

  @override
  Widget build(BuildContext context) => AdventureCatalog(open: (kind) => launch(context, kind));
}
