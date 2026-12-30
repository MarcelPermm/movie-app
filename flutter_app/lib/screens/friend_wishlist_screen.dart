import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../data/wishlist_repository.dart';
import '../models/wishlist.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Виш-лист друга: можно забронировать подарок или скинуться на дорогой.
///
/// Данные всегда берутся с сервера, а не из кэша: бронь мог поставить
/// кто-то другой минуту назад, и показывать устаревшее здесь вреднее,
/// чем немного подождать.
class FriendWishlistScreen extends StatefulWidget {
  final Friend friend;
  const FriendWishlistScreen({super.key, required this.friend});

  @override
  State<FriendWishlistScreen> createState() => _FriendWishlistScreenState();
}

class _FriendWishlistScreenState extends State<FriendWishlistScreen> {
  List<WishItem> _items = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await context.read<WishlistRepository>().friendWishlist(widget.friend.id);
      if (!mounted) return;
      setState(() => _items = items);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.friend.displayName, style: TextStyle(color: AppColors.text, fontSize: 17)),
        actions: [
          if (_loading)
            Padding(
              padding: EdgeInsets.only(right: 18),
              child: Center(
                child: SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.goldDim),
                ),
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.gold,
        backgroundColor: AppColors.sheet,
        onRefresh: _load,
        child: Center(
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 840), child: _buildBody()),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.all(28),
        children: [
          const SizedBox(height: 80),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.red, fontSize: 14),
          ),
          TextButton(onPressed: _load, child: const Text('Попробовать снова')),
        ],
      );
    }

    if (_items.isEmpty) {
      return EmptyHint(
        emoji: '🎁',
        text: _loading ? 'Загружаем список…' : 'У ${widget.friend.displayName} пока пусто',
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),

      children: [
        for (final (name, group) in [
          ('Можно подарить', _items.where((i) => !i.isReserved)),
          ('Забронировано', _items.where((i) => i.isReserved)),
        ])
          if (group.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(name, style: AppText.display(23)),
            ),
            ...group.map(_buildCard),
          ],
      ],
    );
  }

  Widget _buildCard(WishItem item) {
    // Занято кем-то другим — подсвечиваем приглушённо, чтобы не дарить дважды.
    final takenByOther = item.isReserved && !item.reservedByMe;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: item.reservedByMe ? AppColors.green : AppColors.border),
        borderRadius: BorderRadius.circular(AppRadius.medium),
      ),
      child: Opacity(
        opacity: takenByOther ? 0.55 : 1,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.small),
                    child: SizedBox(
                      height: 64,
                      width: 64,
                      child: item.image == null || item.image!.isEmpty
                          ? Container(
                              color: AppColors.bg,
                              alignment: Alignment.center,
                              child: Icon(Icons.card_giftcard_rounded, color: AppColors.gold),
                            )
                          : CachedNetworkImage(
                              imageUrl: item.image!,
                              fit: BoxFit.cover,
                              placeholder: (_, _) => Container(color: AppColors.bg),
                              errorWidget: (_, _, _) => Container(
                                color: AppColors.bg,
                                alignment: Alignment.center,
                                child: Icon(Icons.card_giftcard_rounded, color: AppColors.gold),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            item.priorityLabel,
                            if (item.price != null) formatCents((item.price! * 100).round()),
                          ].join('  ·  '),
                          style: TextStyle(color: AppColors.textDim, fontSize: 12),
                        ),
                        if (item.note != null && item.note!.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(item.note!, style: TextStyle(color: AppColors.textDim, fontSize: 12)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if ((item.price ?? 0) > 0 && item.contributedTotal > 0) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: (item.contributedTotal / item.price!).clamp(0.0, 1.0),
                    minHeight: 4,
                    backgroundColor: AppColors.bg,
                    valueColor: AlwaysStoppedAnimation(AppColors.green),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Собрано ${formatCents((item.contributedTotal * 100).round())} из ${formatCents((item.price! * 100).round())}',
                  style: TextStyle(color: AppColors.textDim, fontSize: 11),
                ),
              ],
              const SizedBox(height: 10),
              _buildActions(item, takenByOther),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActions(WishItem item, bool takenByOther) {
    if (takenByOther) {
      return Text(
        'Уже дарит ${item.reserverName ?? 'кто-то'}',
        style: TextStyle(color: AppColors.textDim, fontSize: 12),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.tonal(
          style: FilledButton.styleFrom(
            backgroundColor: item.reservedByMe ? AppColors.green : AppColors.bg,
            foregroundColor: item.reservedByMe ? AppColors.bg : AppColors.text,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          ),
          onPressed: () => _toggleReserve(item),
          child: Text(item.reservedByMe ? 'Дарю я' : 'Беру на себя'),
        ),
        if (item.price != null)
          FilledButton.tonal(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.bg,
              foregroundColor: AppColors.text,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
            onPressed: () => _contribute(item),
            child: Text(
              item.myContribution == null
                  ? 'Скинуться'
                  : 'Мой вклад ${formatCents((item.myContribution! * 100).round())}',
            ),
          ),
      ],
    );
  }

  Future<void> _toggleReserve(WishItem item) async {
    final repo = context.read<WishlistRepository>();
    await repo.reserve(item.id, reserve: !item.reservedByMe);
    await _load();
  }

  Future<void> _contribute(WishItem item) async {
    final repo = context.read<WishlistRepository>();
    final owner = repo.session.userId;
    final cents = await showDialog<int>(context: context, builder: (_) => _Pledge(item));
    if (cents == null || !mounted || repo.session.userId != owner) return;
    if (cents == 0) {
      if (!await confirmDelete(context, 'Отменить свой вклад?') || !mounted || repo.session.userId != owner) {
        return;
      }
      await repo.removeContribution(item.id);
    } else {
      await repo.contribute(item.id, cents / 100);
    }
    if (mounted) await _load();
  }
}

class _Pledge extends StatefulWidget {
  final WishItem item;
  const _Pledge(this.item);
  @override
  State<_Pledge> createState() => _PledgeState();
}

class _PledgeState extends State<_Pledge> {
  late final input = TextEditingController(
    text: widget.item.myContribution == null ? '' : editableMoney((widget.item.myContribution! * 100).round()),
  );
  bool invalid = false;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Вклад в подарок'),
    scrollable: true,
    content: SizedBox(
      width: 400,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.item.title, maxLines: 3, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 12),
          const Text(
            'Друзья с доступом к списку могут увидеть ваше имя и сумму вклада. Владелец списка не видит сбор в своём списке.',
          ),
          const SizedBox(height: 8),
          const Text('Деньги не переводятся. Личные накопления и бюджет в сбор не входят.'),
          const SizedBox(height: 14),
          TextField(
            controller: input,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Мой вклад',
              suffixText: '₽',
              errorText: invalid ? 'Введите сумму больше нуля' : null,
            ),
          ),
        ],
      ),
    ),
    actions: [
      if (widget.item.myContribution != null)
        TextButton(onPressed: () => Navigator.pop(context, 0), child: const Text('Убрать вклад')),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
      FilledButton(
        onPressed: () {
          final cents = parseMoneyCents(input.text);
          if (cents == null || cents <= 0 || cents > 99999999900) {
            setState(() => invalid = true);
            return;
          }
          Navigator.pop(context, cents);
        },
        child: const Text('Подтвердить'),
      ),
    ],
  );
}
