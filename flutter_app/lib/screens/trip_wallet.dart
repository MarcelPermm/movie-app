import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../core/life_store.dart';
import '../core/local_store.dart';
import '../theme.dart';
import 'trip_wallet_store.dart';

class TripWalletButton extends StatelessWidget {
  const TripWalletButton({super.key, required this.tripId, required this.compact});
  final int tripId;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    void open() {
      final user = LocalStore.activeOwner;
      if (user == null || !LocalStore.ready) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Для билетов нужен профиль на этом устройстве.')));
        return;
      }
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _WalletView(TripWallet(user, tripId))));
    }

    const icon = Icon(Icons.confirmation_number_outlined, size: 21);
    const key = ValueKey('trip-wallet');
    const tooltip = 'Билеты, брони и места';
    if (compact) {
      return IconButton.outlined(
        key: key,
        tooltip: tooltip,
        onPressed: open,
        constraints: const BoxConstraints.tightFor(width: 50, height: 50),
        icon: icon,
      );
    }
    return Tooltip(
      message: tooltip,
      child: OutlinedButton.icon(
        key: key,
        onPressed: open,
        icon: icon,
        label: const Text('Билеты'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        ),
      ),
    );
  }
}

class _WalletView extends StatefulWidget {
  const _WalletView(this.store);
  final TripWallet store;
  @override
  State<_WalletView> createState() => _WalletViewState();
}

class _WalletViewState extends State<_WalletView> with WidgetsBindingObserver {
  final _title = TextEditingController(), _note = TextEditingController();
  late List<WalletItem> _items;
  WalletItem? _item;
  WalletKind _kind = WalletKind.ticket;
  String? _image, _error;
  bool _pinned = false, _editing = false, _covered = false, _closed = false, _busy = false;
  late final int _session;

  @override
  void initState() {
    super.initState();
    _session = LocalStore.ownerChanged.value;
    WidgetsBinding.instance.addObserver(this);
    LocalStore.ownerChanged.addListener(_closeSession);
    _items = widget.store.items();
  }

  @override
  void dispose() {
    LocalStore.ownerChanged.removeListener(_closeSession);
    WidgetsBinding.instance.removeObserver(this);
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  bool get _active => mounted && !_closed && _session == LocalStore.ownerChanged.value && widget.store.available;

  void _closeSession() {
    if (!mounted) return;
    setState(() {
      _closed = true;
      _items = [];
      _image = null;
      _item = null;
      _title.clear();
      _note.clear();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed || _covered || !_active) return;
    FocusScope.of(context).unfocus();
    setState(() => _covered = true);
  }

  void _back() {
    if (_busy) return;
    if (_item == null || _covered || _closed) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      if (!_editing || !_items.any((row) => row.id == _item!.id)) _item = null;
      _editing = false;
      _error = null;
      _image = null;
      _title.clear();
      _note.clear();
    });
  }

  void _edit([WalletItem? item]) {
    setState(() {
      final value = _item = item ?? WalletItem(LifeStore.newId(), '');
      _image = value.image;
      _title.text = value.title;
      _note.text = value.note;
      _kind = value.kind;
      _pinned = value.pinned;
      _editing = true;
      _error = null;
    });
  }

  Future<void> _chooseImage() async {
    if (!_active || _busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Снимок',
            extensions: ['png', 'jpg', 'jpeg'],
            mimeTypes: ['image/jpeg', 'image/png'],
            uniformTypeIdentifiers: ['public.png', 'public.jpeg'],
          ),
        ],
      );
      if (!_active || file == null) return;
      final value = await widget.store.readImage(_item!.id, file);
      if (_active) setState(() => _image = value);
    } catch (e) {
      if (_active) {
        setState(
          () => _error = e is FormatException ? e.message : 'Не удалось прочитать снимок. Выбери другой PNG или JPEG.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save({bool delete = false}) async {
    if (!_active || _busy) return;
    FocusScope.of(context).unfocus();
    if (delete) {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          scrollable: true,
          title: const Text('Удалить запись?'),
          content: const Text('Копия в поездке исчезнет. Исходный файл останется на устройстве.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Отмена')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Удалить')),
          ],
        ),
      );
      if (!_active || accepted != true || _covered) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final item = delete
          ? _item!
          : WalletItem(
              _item!.id,
              _title.text.trim(),
              kind: _kind,
              note: _note.text.trim(),
              image: _image,
              pinned: _pinned,
            );
      await widget.store.save(item, delete: delete);
      if (!_active) return;
      setState(() {
        _items = widget.store.items();
        _editing = false;
        _item = null;
        _image = null;
        _title.clear();
        _note.clear();
      });
    } catch (e) {
      if (_active) {
        setState(
          () => _error = e is FormatException
              ? e.message
              : delete
              ? 'Удалить не удалось. Попробуй ещё раз.'
              : 'Не удалось сохранить. Проверь свободное место или убери снимок.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static const _storage = kIsWeb
      ? 'Только в этом браузере. Очистка данных сайта удалит копии.'
      : 'Копии доступны без сети только на этом устройстве.';

  Widget _list() {
    return ListView.builder(
      shrinkWrap: _items.length < 10,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
      itemCount: _items.length + 1,
      itemBuilder: (_, i) {
        if (i == _items.length) {
          return Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_items.isEmpty) ...[
                  Icon(Icons.confirmation_number_outlined, color: AppColors.goldDim, size: 44),
                  const SizedBox(height: 20),
                  Text('Всё под рукой', style: AppText.display(26, height: 1.22)),
                  const SizedBox(height: 10),
                  const Text('Добавь снимок билета, номер брони или адрес. Закрепи то, что понадобится первым.'),
                  const SizedBox(height: 16),
                ],
                Text(_storage, style: TextStyle(color: AppColors.textDim, height: 1.45)),
              ],
            ),
          );
        }
        final item = _items[i];
        return ListTile(
          key: ValueKey('wallet-item-${item.id}'),
          contentPadding: EdgeInsets.zero,
          leading: Icon(switch (item.kind) {
            WalletKind.ticket => Icons.confirmation_number_outlined,
            WalletKind.reservation => Icons.hotel_outlined,
            WalletKind.place => Icons.place_outlined,
          }, color: item.pinned ? AppColors.goldDim : AppColors.textDim),
          title: Text(
            item.title,
            style: const TextStyle(fontWeight: FontWeight.w600),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            [
              item.kind.label,
              if (item.pinned) 'Закреплено',
              if (item.image != null) 'Есть снимок' else if (item.kind != WalletKind.place) 'Без снимка',
            ].join(' · '),
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => setState(() => _item = item),
        );
      },
    );
  }

  Widget _editor() => SingleChildScrollView(
    key: const ValueKey('wallet-editor'),
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final k in WalletKind.values)
              ChoiceChip(
                label: Text(k.label),
                selected: k == _kind,
                onSelected: _busy ? null : (_) => setState(() => _kind = k),
              ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _title,
          key: const ValueKey('wallet-title'),
          enabled: !_busy,
          maxLength: 72,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Название',
            helperText: 'Видно в списке билетов',
            helperMaxLines: 3,
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _note,
          key: const ValueKey('wallet-note'),
          enabled: !_busy,
          maxLength: 512,
          minLines: 2,
          maxLines: 5,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(labelText: 'Детали или адрес', alignLabelWithHint: true),
        ),
        const SizedBox(height: 8),
        if (_image != null) ...[
          _imageView(_image!, preview: true),
          TextButton(onPressed: _busy ? null : () => setState(() => _image = null), child: const Text('Убрать снимок')),
        ],
        OutlinedButton.icon(
          onPressed: _busy ? null : _chooseImage,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(_image == null ? 'Выбрать снимок' : 'Заменить снимок'),
        ),
        const SizedBox(height: 8),
        Text(
          'PNG или JPEG до 1 МБ. Для меняющегося кода понадобится оригинал билета.',
          style: TextStyle(color: AppColors.textDim, height: 1.4),
        ),
        const SizedBox(height: 10),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Закрепить вверху'),
          value: _pinned,
          onChanged: _busy ? null : (v) => setState(() => _pinned = v),
        ),
        Text(
          '$_storage Без шифрования. Не добавляй паспорт и банковские данные.',
          style: TextStyle(color: AppColors.textDim, height: 1.4),
        ),
      ],
    ),
  );

  Widget _imageView(String encoded, {bool preview = false}) {
    final failed = ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: const Text('Снимок не открывается. Можно заменить его в редакторе.'),
    );
    try {
      final image = Image.memory(
        base64Decode(encoded),
        semanticLabel: 'Сохранённый снимок',
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => failed,
      );
      if (preview) return SizedBox(height: 138, child: image);
      return ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.small),
        child: ColoredBox(
          color: Colors.white,
          child: SizedBox(
            height: (MediaQuery.sizeOf(context).height * .55).clamp(220, 600),
            child: InteractiveViewer(maxScale: 6, child: image),
          ),
        ),
      );
    } catch (_) {
      return failed;
    }
  }

  Widget _detail(WalletItem item) {
    final hasImage = item.image != null;
    return SingleChildScrollView(
      key: ValueKey('wallet-detail-${item.id}'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: AppColors.surface,
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(AppRadius.medium),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasImage)
                  Padding(padding: const EdgeInsets.all(10), child: _imageView(item.image!))
                else
                  Container(
                    alignment: Alignment.centerLeft,
                    color: AppColors.goldWash(.085),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    child: Row(
                      children: [
                        Icon(switch (item.kind) {
                          WalletKind.ticket => Icons.confirmation_number_outlined,
                          WalletKind.reservation => Icons.hotel_outlined,
                          WalletKind.place => Icons.place_outlined,
                        }, color: AppColors.goldDim),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            item.pinned ? 'Закреплено' : 'На устройстве',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.goldDim),
                          ),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
                  child: Text(item.title, style: AppText.display(27, height: 1.2)),
                ),
                if (item.note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    child: SelectableText(
                      item.note,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        height: 1.45,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                CustomPaint(
                  size: const Size(double.infinity, 20),
                  painter: _Perforation(Theme.of(context).scaffoldBackgroundColor, AppColors.textDim),
                ),
                if (!hasImage)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                    child: TextButton.icon(
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: const Text('Добавить снимок'),
                      onPressed: _busy
                          ? null
                          : () {
                              _edit(item);
                              _chooseImage();
                            },
                    ),
                  ),
                if (hasImage)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
                    child: Text('Снимок на устройстве', style: TextStyle(color: AppColors.textDim)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            !hasImage && item.kind == WalletKind.ticket
                ? 'Это заметка без снимка. Для посадки открой оригинал билета.'
                : _storage,
            style: TextStyle(color: AppColors.textDim, height: 1.45),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hidden = _closed || _covered;
    final list = _item == null;
    final title = hidden || list
        ? 'Билеты и места'
        : _editing
        ? 'Запись'
        : _item!.kind.label;
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final content = _closed
        ? const Text('Профиль изменился. Открой поездку заново.')
        : _covered
        ? Center(
            child: FilledButton.icon(
              icon: const Icon(Icons.visibility_outlined),
              onPressed: () => setState(() => _covered = false),
              label: Text(list ? 'Показать список' : 'Показать запись'),
            ),
          )
        : _editing
        ? _editor()
        : list
        ? _list()
        : _detail(_item!);
    final controls = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          ),
        FilledButton.icon(
          key: ValueKey(
            _editing
                ? 'wallet-save'
                : list
                ? 'wallet-add'
                : 'wallet-edit',
          ),
          onPressed: _busy
              ? null
              : _editing
              ? () => _save()
              : () => _edit(_item),
          icon: Icon(
            _editing
                ? Icons.check_rounded
                : list
                ? Icons.add
                : Icons.edit_outlined,
          ),
          label: Text(
            _editing
                ? 'Сохранить'
                : list
                ? 'Добавить'
                : 'Изменить',
          ),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
        ),
      ],
    );
    return PopScope(
      canPop: !_busy && (hidden || list),
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: Scaffold(
              appBar: AppBar(
                leading: BackButton(onPressed: _back),
                title: Text(title, style: AppText.display(20, height: 1.25), overflow: TextOverflow.ellipsis),
                actions: [
                  if (!hidden && !list && !_editing)
                    IconButton(
                      tooltip: 'Удалить запись',
                      key: const ValueKey('wallet-delete'),
                      onPressed: _busy ? null : () => _save(delete: true),
                      icon: const Icon(Icons.delete_outline),
                    ),
                ],
              ),
              body: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.max,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (wide && !hidden) const SizedBox(height: 18),
                    if (wide && !hidden) Flexible(child: content) else Expanded(child: content),
                    if (!hidden) Padding(padding: const EdgeInsets.fromLTRB(18, 6, 18, 12), child: controls),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A cut line on the private pass. Decorative only, never simulates a QR or barcode.
class _Perforation extends CustomPainter {
  const _Perforation(this.background, this.line);
  final Color background, line;
  @override
  void paint(Canvas canvas, Size size) {
    final hole = Paint()..color = background;
    final y = size.height / 2;
    canvas.drawCircle(Offset(0, y), y, hole);
    canvas.drawCircle(Offset(size.width, y), y, hole);
    final rule = Paint()
      ..color = line.withValues(alpha: .48)
      ..strokeWidth = 1;
    for (double x = 20; x < size.width - 22; x += 10) {
      canvas.drawLine(Offset(x, y), Offset(x + 5, y), rule);
    }
  }

  @override
  bool shouldRepaint(_Perforation old) => old.background != background || old.line != line;
}
