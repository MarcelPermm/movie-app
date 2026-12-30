import 'package:flutter/material.dart';

import '../theme.dart';
import 'net_image.dart';

/// Карточка с обложкой — общая для фильмов и книг.
///
/// Изображения кэшируются на устройстве, поэтому при повторном открытии
/// список появляется мгновенно, без единой загрузки.
///
/// При наведении карточка чуть поднимается и подсвечивается: без реакции
/// на курсор интерфейс кажется картинкой, а не приложением.
class PosterCard extends StatefulWidget {
  final String? imageUrl;
  final String title;
  final String? subtitle;

  /// Оценка в углу обложки, если она есть.
  final int? badge;
  final int? rank;
  final double? score;
  final bool bookmarked;
  final VoidCallback? onBookmark;

  /// Заглушка, когда обложки нет.
  final String fallbackEmoji;

  /// Отметка «уже смотрел / читал» — галочка поверх обложки.
  final bool seen;

  /// Кнопка, всплывающая по центру обложки при наведении.
  final IconData? hoverAction;
  final VoidCallback? onHoverAction;

  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const PosterCard({
    super.key,
    required this.title,
    this.imageUrl,
    this.subtitle,
    this.badge,
    this.rank,
    this.score,
    this.bookmarked = false,
    this.onBookmark,
    this.fallbackEmoji = '🎬',
    this.seen = false,
    this.hoverAction,
    this.onHoverAction,
    this.onTap,
    this.onLongPress,
  });

  @override
  State<PosterCard> createState() => _PosterCardState();
}

class _PosterCardState extends State<PosterCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: AnimatedSlide(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          offset: Offset(0, _hover ? -0.012 : 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.medium),
                    boxShadow: _hover ? AppShadow.raised : AppShadow.card,
                    border: Border.all(
                      color: _hover ? AppColors.goldWash(0.55) : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.medium - 1.5),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _Image(url: widget.imageUrl, fallbackEmoji: widget.fallbackEmoji),

                        // Лёгкое затемнение по низу: постеры бывают светлыми,
                        // и на них тонут значки поверх обложки.
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.center,
                              colors: [Color(0x77000000), Colors.transparent],
                            ),
                          ),
                        ),

                        // Затемнение под кнопку — только при наведении.
                        AnimatedOpacity(
                          opacity: _hover && widget.hoverAction != null ? 1 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: const DecoratedBox(decoration: BoxDecoration(color: Color(0x66000000))),
                        ),

                        if (widget.rank != null)
                          Positioned(
                            left: 7,
                            bottom: 5,
                            child: Text(
                              '${widget.rank}',
                              style: AppText.number(
                                44,
                                color: Colors.white,
                              ).copyWith(shadows: const [Shadow(color: Colors.black, blurRadius: 12)]),
                            ),
                          ),
                        if ((widget.score ?? 0) > 0)
                          Positioned(
                            top: 8,
                            left: 8,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: const Color(0xc511141a),
                                borderRadius: BorderRadius.circular(AppRadius.small),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.star_rounded, size: 14, color: Color(0xffffcd76)),
                                    const SizedBox(width: 2),
                                    Text(
                                      widget.score!.toStringAsFixed(1),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        if (widget.onBookmark != null)
                          Positioned(
                            top: 1,
                            right: 1,
                            child: IconButton(
                              tooltip: widget.bookmarked ? 'Убрать из списка' : 'В список',
                              onPressed: widget.onBookmark,
                              style: IconButton.styleFrom(
                                backgroundColor: const Color(0xc511141a),
                                foregroundColor: widget.bookmarked ? const Color(0xffffcd76) : Colors.white,
                                minimumSize: const Size.square(34),
                              ),
                              icon: Icon(
                                widget.bookmarked ? Icons.bookmark : Icons.bookmark_outline_rounded,
                                size: 19,
                              ),
                            ),
                          ),
                        if (widget.badge != null)
                          Positioned(top: 8, right: 8, child: _Badge(value: widget.badge!)),

                        if (widget.onLongPress != null)
                          Positioned(
                            bottom: 4,
                            right: 4,
                            child: IconButton(
                              tooltip: 'Действия',
                              onPressed: widget.onLongPress,
                              style: IconButton.styleFrom(
                                backgroundColor: const Color(0xBF101016),
                                foregroundColor: Colors.white,
                                minimumSize: const Size(38, 38),
                              ),
                              icon: const Icon(Icons.more_horiz_rounded, size: 21),
                            ),
                          ),
                        if (widget.seen)
                          Positioned(
                            top: widget.score == null ? 8 : null,
                            bottom: widget.score != null ? 8 : null,
                            left: widget.rank == null ? 8 : null,
                            right: widget.rank != null ? 8 : null,
                            child: const _SeenMark(),
                          ),

                        if (widget.hoverAction != null)
                          Center(
                            child: AnimatedScale(
                              scale: _hover ? 1 : 0.6,
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeOutBack,
                              child: AnimatedOpacity(
                                opacity: _hover ? 1 : 0,
                                duration: const Duration(milliseconds: 160),
                                child: _HoverButton(
                                  icon: widget.hoverAction!,
                                  onTap: widget.onHoverAction ?? widget.onTap,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                style: TextStyle(
                  color: _hover ? AppColors.gold : AppColors.text,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                  letterSpacing: -0.2,
                ),
                child: Text(
                  widget.title,
                  maxLines: widget.score == null ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (widget.subtitle != null && widget.subtitle!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    widget.subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.textDim, fontSize: 11.5),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HoverButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;

  const _HoverButton({required this.icon, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 46,
        width: 46,
        decoration: BoxDecoration(
          gradient: AppColors.goldGradient,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: Color(0x88000000), blurRadius: 14, offset: Offset(0, 5))],
        ),
        child: Icon(icon, color: AppColors.onGold, size: 24),
      ),
    );
  }
}

class _Image extends StatelessWidget {
  final String? url;
  final String fallbackEmoji;

  const _Image({this.url, required this.fallbackEmoji});

  @override
  Widget build(BuildContext context) {
    if (url == null || url!.isEmpty) return _Fallback(emoji: fallbackEmoji);
    return NetImage(
      imageUrl: url!,
      placeholder: (_, _) => const _Skeleton(),
      errorWidget: (_, _, _) => _Fallback(emoji: fallbackEmoji),
    );
  }
}

/// Пульсирующая заглушка вместо серого прямоугольника: пока грузится обложка,
/// сетка выглядит живой, а не поломанной.
class _Skeleton extends StatefulWidget {
  const _Skeleton();

  @override
  State<_Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<_Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => DecoratedBox(
        decoration: BoxDecoration(
          color: Color.lerp(AppColors.surface, AppColors.surfaceTop, _controller.value),
        ),
      ),
    );
  }
}

class _Fallback extends StatelessWidget {
  final String emoji;
  const _Fallback({required this.emoji});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.surfaceHigh, AppColors.surface],
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        switch (emoji) {
          '📖' || '📚' => Icons.menu_book_rounded,
          '🎭' || '👤' => Icons.person_outline_rounded,
          '📺' => Icons.tv_rounded,
          _ => Icons.movie_outlined,
        },
        size: 30,
        color: AppColors.textDim,
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final int value;
  const _Badge({required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        gradient: AppColors.goldGradient,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        boxShadow: const [BoxShadow(color: Color(0x77000000), blurRadius: 8, offset: Offset(0, 3))],
      ),
      child: Text(
        '$value',
        style: TextStyle(color: AppColors.onGold, fontSize: 12, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _SeenMark extends StatelessWidget {
  const _SeenMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 24,
      width: 24,
      decoration: BoxDecoration(
        color: AppColors.green,
        shape: BoxShape.circle,
        boxShadow: const [BoxShadow(color: Color(0x77000000), blurRadius: 8, offset: Offset(0, 3))],
      ),
      child: Icon(Icons.check, size: 15, color: AppColors.bg),
    );
  }
}

/// Сетка обложек, подстраивающаяся под ширину окна.
class PosterGrid extends StatelessWidget {
  final int itemCount;
  final Widget Function(BuildContext, int) itemBuilder;

  /// Минимальная ширина карточки. Крупнее — меньше колонок, но каждая
  /// обложка читается; так каталог выглядит дороже плотной мозаики.
  final double minTileWidth;

  final double aspectRatio;

  const PosterGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.minTileWidth = 190,
    this.aspectRatio = 0.54,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = (constraints.maxWidth / minTileWidth).floor().clamp(2, 10);
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            childAspectRatio: aspectRatio,
            crossAxisSpacing: 18,
            mainAxisSpacing: 24,
          ),
          itemCount: itemCount,
          itemBuilder: itemBuilder,
        );
      },
    );
  }
}
