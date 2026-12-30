import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/organizer.dart';
import '../data/budget_repository.dart';
import '../data/wishlist_repository.dart';
import '../models/wishlist.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'friend_wishlist_screen.dart';

class WishlistScreen extends StatefulWidget {
  const WishlistScreen({super.key});

  @override
  State<WishlistScreen> createState() => _WishlistScreenState();
}

class _WishlistScreenState extends State<WishlistScreen> {
  bool _showItems = true;
  final _recording = <int>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<WishlistRepository>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<WishlistRepository>();
    final pendingRequests = repo.incoming.length;

    return Column(
      children: [
        SectionHeader(
          title: 'Желания',
          actions: [
            AddButton(
              onPressed: _showItems ? _addItem : _addFriend,
              tooltip: _showItems ? 'Новое желание' : 'Добавить друга',
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedToggle<bool>(
                value: _showItems,
                options: {
                  true: 'Мой список · ${repo.items.length}',
                  false: pendingRequests > 0
                      ? 'Друзья · ${repo.friends.length} (+$pendingRequests)'
                      : 'Друзья · ${repo.friends.length}',
                },
                onChanged: (v) => setState(() => _showItems = v),
              ),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.gold,
            backgroundColor: AppColors.sheet,
            onRefresh: () => context.read<WishlistRepository>().refresh(),
            child: _showItems
                ? ListenableBuilder(listenable: Organizer.watch, builder: (_, _) => _buildItems(repo))
                : _buildFriends(repo),
          ),
        ),
      ],
    );
  }

  // ─── Свой список ────────────────────────────────────────────────────

  Widget _buildItems(WishlistRepository repo) {
    if (repo.items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 48, 20, 24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                children: [
                  Icon(Icons.card_giftcard_rounded, color: AppColors.gold, size: 46),
                  const SizedBox(height: 18),
                  Text('Что хочется?', style: AppText.display(27)),
                  const SizedBox(height: 10),
                  Text(
                    'Сохрани ссылку на подарок или придумай своё желание. Список увидят друзья.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textDim, height: 1.45),
                  ),
                  const SizedBox(height: 22),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      FilledButton.icon(
                        onPressed: () => _addItem(paste: true),
                        icon: const Icon(Icons.content_paste_rounded, size: 18),
                        label: const Text('Вставить ссылку'),
                      ),
                      OutlinedButton(onPressed: _addItem, child: const Text('Добавить вручную')),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    final active = repo.items.where((e) => !_done(e)).toList();
    final fulfilled = repo.items.where(_done).toList();
    Widget section(String name, List<WishItem> items) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(name, style: AppText.display(24))),
              Text('${items.length}', style: AppText.number(19, color: AppColors.gold)),
            ],
          ),
          const SizedBox(height: 14),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(
                name == 'Хочу' ? 'Все желания исполнились' : 'Отметь галочкой то, что уже сбылось.',
                style: TextStyle(color: AppColors.textDim),
              ),
            ),
          ...items.map(_buildItemCard),
        ],
      );
    }

    return LayoutBuilder(
      builder: (_, box) {
        final wide = box.maxWidth >= 840;
        final todo = section('Хочу', active);
        final done = section('Исполнилось', fulfilled);
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(wide ? 28 : 16, 20, wide ? 28 : 16, 48),
          children: [
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 11, child: todo),
                  const SizedBox(width: 28),
                  Expanded(flex: 10, child: done),
                ],
              )
            else ...[
              todo,
              const SizedBox(height: 14),
              done,
            ],
          ],
        );
      },
    );
  }

  // A gift can be fulfilled without buying it. The marker must never
  // create, reverse or duplicate a budget transaction.
  bool _done(WishItem item) {
    final goal = Organizer.data['wish-${item.id}'];
    return goal is Map && (goal['fulfilled'] ?? goal['bought']) == true;
  }

  Future<void> _toggle(WishItem item) async {
    if (item.id <= 0 || Organizer.user == null || _recording.contains(item.id)) return;
    final key = 'wish-${item.id}';
    final current = Organizer.data[key];
    await Organizer.set(key, {
      if (current is Map) ...Map<String, dynamic>.from(current),
      'fulfilled': !_done(item),
    });
  }

  Widget _buildItemCard(WishItem item) {
    final goal = Organizer.data['wish-${item.id}'];
    final saved = goal is Map && goal['saved'] is int ? goal['saved'] as int : 0;
    final purchased = goal is Map && goal['bought'] == true;
    final cost = ((item.price ?? 0) * 100).round();
    final done = _done(item);
    final tint = done
        ? AppColors.green
        : [AppColors.gold, AppColors.green, AppColors.blue, AppColors.red][item.id % 4];
    final paper = AppTheme.spec.id == AppThemeId.paper;
    return Dismissible(
      key: ValueKey('wish-${item.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: AppColors.red.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
        child: Icon(Icons.delete_outline, color: AppColors.red),
      ),
      confirmDismiss: (_) => allowRemoval(context, item.title),
      onDismissed: (_) => context.read<WishlistRepository>().removeItem(item),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),

        decoration: paper
            ? cardDecoration()
            : BoxDecoration(
                color: done ? AppColors.surface : Color.alphaBlend(tint.withValues(alpha: .05), AppColors.surface),
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(AppRadius.medium),
              ),
        child: InkWell(
          onTap: () => _editItem(item),
          borderRadius: BorderRadius.circular(AppRadius.medium),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (item.image?.isNotEmpty == true)
                  _WishImage(url: item.image)
                else
                  CircleAvatar(
                    radius: 21,
                    backgroundColor: tint.withValues(alpha: .14),
                    foregroundColor: tint,
                    child: Icon(done ? Icons.celebration_outlined : Icons.card_giftcard_outlined, size: 22),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          color: done ? AppColors.textDim : AppColors.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _PriorityChip(priority: item.priority),
                          if (item.price != null) ...[
                            Text(
                              'Цена · ${formatCents(cost)}',
                              style: TextStyle(color: AppColors.gold, fontSize: 13),
                            ),
                          ],
                        ],
                      ),
                      if (item.note != null && item.note!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          item.note!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: AppColors.textDim, fontSize: 12),
                        ),
                      ],
                      if (item.id > 0 && item.currency == 'RUB') ...[
                        const SizedBox(height: 10),
                        if (saved > 0 && !purchased && !done) ...[
                          if (cost > 0 && !Organizer.private)
                            LinearProgressIndicator(
                              value: (saved / cost).clamp(0.0, 1.0),
                              color: AppColors.green,
                              backgroundColor: AppColors.border,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          const SizedBox(height: 6),
                          Text(
                            Organizer.private ? 'Сумма скрыта' : 'Отложено · ${formatCents(saved)}',
                            style: TextStyle(fontSize: 13, color: AppColors.green),
                          ),
                        ],
                        if (purchased)
                          const Text('Покупка учтена', style: TextStyle(fontSize: 13))
                        else if (!done)
                          TextButton.icon(
                            onPressed: _recording.contains(item.id) ? null : () => _savings(item, saved),
                            icon: const Icon(Icons.savings_outlined, size: 18),
                            label: Text(saved == 0 ? 'Копить' : 'Моя цель'),
                          ),
                      ],
                    ],
                  ),
                ),
                if (item.id > 0)
                  IconButton(
                    tooltip: done ? 'Вернуть в желания' : 'Отметить исполненным',
                    icon: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 170),
                      child: Icon(
                        done ? Icons.check_circle_rounded : Icons.circle_outlined,
                        key: ValueKey(done),
                        color: done ? AppColors.green : AppColors.textDim,
                        size: 24,
                      ),
                    ),
                    onPressed: _recording.contains(item.id) ? null : () => _toggle(item),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _savings(WishItem item, int saved) async {
    final owner = Organizer.user;
    final key = 'wish-${item.id}';
    if (owner == null) return;
    final budget = context.read<BudgetRepository>();
    final result = await showDialog<({int amount, bool buy})>(
      context: context,
      builder: (_) => _SavingsDialog(item: item, saved: saved),
    );
    if (!mounted || owner != Organizer.user || result == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final current = Organizer.data[key];
    if (current is Map && current['bought'] == true) return;
    if (!result.buy) {
      await Organizer.set(key, {
        if (current is Map) ...Map<String, dynamic>.from(current),
        'saved': result.amount,
      });
      return;
    }
    final now = DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Записать покупку?'),
        scrollable: true,
        content: Text(
          '${item.title}\n${formatCents(result.amount)} · ${now.day}.${now.month}.${now.year}\n\n'
          'Создадим расход без категории. Если покупка уже в выписке, отмените действие. Деньги со счёта не списываются.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Записать в расходы')),
        ],
      ),
    );
    if (!mounted || owner != Organizer.user || ok != true) return;
    final latest = Organizer.data[key];
    if (latest is Map && latest['bought'] == true || _recording.contains(item.id)) return;
    setState(() => _recording.add(item.id));
    final active = budget.month.year == now.year && budget.month.month == now.month;
    final target = active ? budget : BudgetRepository(api: budget.api, session: budget.session);
    try {
      await target.load();
      if (!mounted || owner != Organizer.user) return;
      if (target.month.year != now.year ||
          target.month.month != now.month ||
          target.lastError != null && target.expenses.isEmpty) {
        messenger.showSnackBar(const SnackBar(content: Text('Обновите бюджет перед добавлением покупки')));
        return;
      }
      await target.addExpense(amount: result.amount ~/ 100, merchant: item.title, date: now);
      if (owner != Organizer.user) return;
      await Organizer.set(key, {'saved': saved, 'bought': true});
      if (mounted) messenger.showSnackBar(const SnackBar(content: Text('Покупка добавлена в бюджет')));
    } on Object {
      if (mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('Проверьте историю трат перед повторной записью')));
      }
    } finally {
      if (mounted) setState(() => _recording.remove(item.id));
      if (!active) target.dispose();
    }
  }

  Future<void> _addItem({bool paste = false}) async {
    var pasted = '';
    if (paste) {
      try {
        final value = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
        if (_isShopLink(value)) pasted = value;
      } on Object {
        // Clipboard access is optional. The URL field accepts manual input.
      }
      if (!mounted) return;
    }
    final result = await showDialog<_WishDraft>(
      context: context,
      builder: (_) => _WishDialog(pasted: pasted, focusLink: paste),
    );
    if (result == null || !mounted) return;
    await context.read<WishlistRepository>().addItem(
      title: result.title,
      url: result.url,
      image: result.image,
      price: result.price,
      note: result.note,
      priority: result.priority,
    );
  }

  Future<void> _editItem(WishItem item) async {
    final result = await showDialog<_WishDraft>(
      context: context,
      builder: (_) => _WishDialog(item: item),
    );
    if (result == null || !mounted) return;
    await context.read<WishlistRepository>().updateItem(
      item,
      title: result.title,
      url: result.url,
      image: result.image,
      price: result.price,
      note: result.note,
      priority: result.priority,
    );
  }

  // ─── Друзья ─────────────────────────────────────────────────────────

  Widget _buildFriends(WishlistRepository repo) {
    if (repo.friends.isEmpty && repo.incoming.isEmpty && repo.outgoing.isEmpty) {
      return const EmptyHint(emoji: '👋', text: 'Друзей пока нет.\nДобавь по логину — и увидишь их списки');
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        if (repo.incoming.isNotEmpty) ...[
          const _GroupLabel('Заявки к тебе'),
          ...repo.incoming.map((r) => _buildRequestTile(r, incoming: true)),
          const SizedBox(height: 12),
        ],
        if (repo.outgoing.isNotEmpty) ...[
          const _GroupLabel('Отправленные'),
          ...repo.outgoing.map((r) => _buildRequestTile(r, incoming: false)),
          const SizedBox(height: 12),
        ],
        if (repo.friends.isNotEmpty) const _GroupLabel('Друзья'),
        ...repo.friends.map(_buildFriendTile),
      ],
    );
  }

  Widget _buildRequestTile(FriendRequest request, {required bool incoming}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(AppRadius.medium),
      ),
      child: ListTile(
        leading: _Avatar(name: request.displayName),
        title: Text(request.displayName, style: TextStyle(color: AppColors.text, fontSize: 15)),
        subtitle: Text('@${request.username}', style: TextStyle(color: AppColors.textDim, fontSize: 12)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (incoming)
              IconButton(
                tooltip: 'Принять',
                icon: Icon(Icons.check, color: AppColors.green),
                onPressed: () => context.read<WishlistRepository>().acceptRequest(request),
              ),
            IconButton(
              tooltip: incoming ? 'Отклонить' : 'Отменить',
              icon: Icon(Icons.close, color: AppColors.textDim),
              onPressed: () => context.read<WishlistRepository>().declineRequest(request),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFriendTile(Friend friend) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(AppRadius.medium),
      ),
      child: ListTile(
        onTap: () =>
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => FriendWishlistScreen(friend: friend))),
        onLongPress: () => _removeFriend(friend),
        leading: _Avatar(name: friend.displayName),
        title: Text(friend.displayName, style: TextStyle(color: AppColors.text, fontSize: 15)),
        subtitle: Text('@${friend.username}', style: TextStyle(color: AppColors.textDim, fontSize: 12)),
        trailing: PopupMenuButton<String>(
          tooltip: 'Действия с другом',
          icon: const Icon(Icons.more_horiz_rounded),
          onSelected: (v) {
            if (v == 'remove') _removeFriend(friend);
            if (v == 'list') {
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => FriendWishlistScreen(friend: friend)));
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'list', child: Text('Открыть желания')),
            PopupMenuItem(value: 'remove', child: Text('Убрать из друзей')),
          ],
        ),
      ),
    );
  }

  Future<void> _addFriend() async {
    final username = await promptText(
      context,
      title: 'Добавить друга',
      hint: 'Логин пользователя',
      confirmLabel: 'Отправить',
    );
    if (username == null || username.isEmpty || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      final message = await context.read<WishlistRepository>().sendFriendRequest(username);
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _removeFriend(Friend friend) async {
    final ok = await confirmDelete(context, '${friend.displayName} — убрать из друзей?');
    if (!ok || !mounted) return;
    await context.read<WishlistRepository>().removeFriend(friend);
  }
}

// ─── Мелкие части ─────────────────────────────────────────────────────

class _SavingsDialog extends StatefulWidget {
  final WishItem item;
  final int saved;
  const _SavingsDialog({required this.item, required this.saved});
  @override
  State<_SavingsDialog> createState() => _SavingsDialogState();
}

class _SavingsDialogState extends State<_SavingsDialog> {
  late final input = TextEditingController(text: widget.saved > 0 ? editableMoney(widget.saved) : '');
  bool buy = false;
  String? error;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void submit() {
    final amount = parseMoneyCents(input.text);
    if (amount == null || amount > 99999999900 || buy && (amount <= 0 || amount % 100 != 0)) {
      setState(() => error = buy ? 'Укажите стоимость в целых рублях' : 'Проверьте сумму');
      return;
    }
    Navigator.pop(context, (amount: amount, buy: buy));
  }

  @override
  Widget build(BuildContext context) {
    final price = ((widget.item.price ?? 0) * 100).round();
    final remaining = price - (parseMoneyCents(input.text) ?? 0);
    return AlertDialog(
      title: Text(buy ? 'Покупка' : 'Моя цель'),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.item.title, maxLines: 3, overflow: TextOverflow.ellipsis),
            if (price > 0) Text('Цена · ${formatCents(price)}', style: TextStyle(color: AppColors.gold)),
            const SizedBox(height: 14),
            TextField(
              controller: input,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [LengthLimitingTextInputFormatter(14)],
              onChanged: (_) => setState(() => error = null),
              decoration: InputDecoration(
                labelText: buy ? 'Стоимость покупки' : 'Отложено всего',
                suffixText: '₽',
                errorText: error,
              ),
            ),
            if (!buy && price > 0)
              Text(remaining > 0 ? 'Осталось · ${formatCents(remaining)}' : 'Цель достигнута'),
            const SizedBox(height: 12),
            Text(
              buy
                  ? 'Перед записью в бюджет проверьте покупку.'
                  : 'Накопления видны только в вашем аккаунте. Сохранение цели не меняет бюджет.',
            ),
            if (!buy)
              TextButton.icon(
                onPressed: () => setState(() {
                  buy = true;
                  error = null;
                  input.text = price > 0 ? editableMoney(price) : '';
                }),
                icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                label: const Text('Я купил это'),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
        FilledButton(onPressed: submit, child: Text(buy ? 'Проверить' : 'Сохранить цель')),
      ],
    );
  }
}

class _GroupLabel extends StatelessWidget {
  final String text;
  const _GroupLabel(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
    child: Text(text, style: TextStyle(color: AppColors.textDim, fontSize: 12)),
  );
}

class _Avatar extends StatelessWidget {
  final String name;
  const _Avatar({required this.name});

  @override
  Widget build(BuildContext context) {
    final letter = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return CircleAvatar(
      radius: 18,
      backgroundColor: AppColors.goldDim.withValues(alpha: 0.25),
      child: Text(
        letter,
        style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _PriorityChip extends StatelessWidget {
  final int priority;
  const _PriorityChip({required this.priority});

  static Map<int, Color> get _colors => {
    1: AppColors.red,
    2: AppColors.gold,
    3: AppColors.blue,
    4: AppColors.textDim,
  };

  @override
  Widget build(BuildContext context) {
    final color = _colors[priority] ?? AppColors.textDim;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(7)),
      child: Text(
        WishItem.priorityLabels[priority] ?? '',
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _WishImage extends StatelessWidget {
  final String? url;
  const _WishImage({this.url});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.small),
      child: SizedBox(
        height: 64,
        width: 64,
        child: url == null || url!.isEmpty
            ? Container(
                color: AppColors.bg,
                alignment: Alignment.center,
                child: Icon(Icons.card_giftcard_rounded, color: AppColors.gold),
              )
            : CachedNetworkImage(
                imageUrl: url!,
                fit: BoxFit.cover,
                placeholder: (_, _) => Container(color: AppColors.bg),
                errorWidget: (_, _, _) => Container(
                  color: AppColors.bg,
                  alignment: Alignment.center,
                  child: Icon(Icons.card_giftcard_rounded, color: AppColors.gold),
                ),
              ),
      ),
    );
  }
}

/// Черновик желания, возвращаемый диалогом.
class _WishDraft {
  final String title;
  final String? url;
  final String? image;
  final double? price;
  final String? note;
  final int priority;

  const _WishDraft({required this.title, this.url, this.image, this.price, this.note, this.priority = 2});
}

/// Форма желания. Ссылку можно вставить и попробовать подтянуть данные
/// автоматически, но многие магазины закрыты антиботом — тогда поля
/// заполняются руками, и это нормальный путь, а не запасной.
bool _isShopLink(String input) {
  final url = Uri.tryParse(input);
  return url != null &&
      (url.scheme == 'https' || url.scheme == 'http') &&
      url.host.isNotEmpty &&
      url.userInfo.isEmpty;
}

class _WishDialog extends StatefulWidget {
  final WishItem? item;
  final String pasted;
  final bool focusLink;
  const _WishDialog({this.item, this.pasted = '', this.focusLink = false});

  @override
  State<_WishDialog> createState() => _WishDialogState();
}

class _WishDialogState extends State<_WishDialog> {
  late final _title = TextEditingController(text: widget.item?.title ?? '');
  late final _url = TextEditingController(text: widget.item?.url ?? widget.pasted);
  late final _image = TextEditingController(text: widget.item?.image ?? '');
  late final _price = TextEditingController(
    text: widget.item?.price == null ? '' : editableMoney((widget.item!.price! * 100).round()),
  );
  late final _note = TextEditingController(text: widget.item?.note ?? '');

  late int _priority = widget.item?.priority ?? 2;
  bool _loadingPreview = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _url.dispose();
    _image.dispose();
    _price.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _fetchPreview() async {
    final url = _url.text.trim();
    if (!_isShopLink(url)) {
      setState(() => _error = 'Вставьте ссылку на магазин или заполните название вручную.');
      return;
    }

    setState(() => _loadingPreview = true);
    final data = await context.read<WishlistRepository>().preview(url);
    if (!mounted) return;
    setState(() => _loadingPreview = false);
    if (_url.text.trim() != url) return;

    if (data == null || data['title'] == null && data['image'] == null) {
      setState(() => _error = 'Магазин не отдал данные. Заполните поля вручную.');
      return;
    }
    setState(() {
      _error = null;
      if (_title.text.trim().isEmpty && data['title'] != null) _title.text = '${data['title']}';
      if (_image.text.trim().isEmpty && data['image'] != null) _image.text = '${data['image']}';
      if (_price.text.trim().isEmpty && data['price'] != null) {
        final price = double.tryParse('${data['price']}'.replaceAll(',', '.'));
        if (price != null && price.isFinite && price > 0) _price.text = editableMoney((price * 100).round());
      }
    });
  }

  void _submit() {
    final title = _title.text.trim();
    if (title.isEmpty ||
        (_url.text.trim().isNotEmpty && !_isShopLink(_url.text.trim())) ||
        _price.text.trim().isNotEmpty && parseMoneyCents(_price.text) == null) {
      setState(() => _error = title.isEmpty ? 'Введите название желания' : 'Проверьте ссылку и цену.');
      return;
    }
    Navigator.pop(
      context,
      _WishDraft(
        title: title,
        url: _url.text.trim().isEmpty ? null : _url.text.trim(),
        image: _image.text.trim().isEmpty ? null : _image.text.trim(),
        price: _price.text.trim().isEmpty ? null : parseMoneyCents(_price.text)! / 100,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
        priority: _priority,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.sheet,
      title: Text(
        widget.item == null ? 'Новое желание' : 'Желание',
        style: TextStyle(color: AppColors.text, fontSize: 17),
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _title,
                autofocus: widget.item == null && !widget.focusLink,
                decoration: const InputDecoration(hintText: 'Что хочется'),
                style: TextStyle(color: AppColors.text),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _url,
                      autofocus: widget.focusLink,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(hintText: 'Ссылка на товар'),
                      style: TextStyle(color: AppColors.text),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _loadingPreview
                      ? SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.goldDim),
                        )
                      : IconButton(
                          tooltip: 'Подтянуть название и фото',
                          icon: Icon(Icons.download_outlined, color: AppColors.textDim),
                          onPressed: _fetchPreview,
                        ),
                ],
              ),
              if (widget.focusLink)
                TextButton(
                  onPressed: _loadingPreview ? null : _fetchPreview,
                  child: const Text('Найти название и фото'),
                ),
              if (_error != null) Text(_error!, style: TextStyle(color: AppColors.red)),
              const SizedBox(height: 10),
              TextField(
                controller: _image,
                decoration: const InputDecoration(hintText: 'Ссылка на картинку'),
                style: TextStyle(color: AppColors.text),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _price,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(hintText: 'Цена, ₽'),
                style: TextStyle(color: AppColors.text),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _note,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(hintText: 'Комментарий: размер, цвет, ссылка на аналог'),
                style: TextStyle(color: AppColors.text),
              ),
              const SizedBox(height: 14),
              Text('Насколько хочется', style: TextStyle(color: AppColors.textDim, fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: WishItem.priorityLabels.entries.map((e) {
                  final selected = _priority == e.key;
                  return GestureDetector(
                    onTap: () => setState(() => _priority = e.key),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: selected ? AppColors.gold : AppColors.bg,
                        border: Border.all(color: selected ? AppColors.gold : AppColors.border),
                        borderRadius: BorderRadius.circular(AppRadius.small),
                      ),
                      child: Text(
                        e.value,
                        style: TextStyle(
                          color: selected ? AppColors.bg : AppColors.text,
                          fontSize: 12,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Отмена', style: TextStyle(color: AppColors.textDim)),
        ),
        FilledButton(onPressed: _submit, child: const Text('Сохранить')),
      ],
    );
  }
}
