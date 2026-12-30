import 'package:flutter/material.dart';

import 'core/local_store.dart';

// ─── Темы ─────────────────────────────────────────────────────────────
//
// Каждая тема — это набор токенов: цвета, шрифты, скругления, вид карточек
// и навигации. Экраны берут значения только отсюда (AppColors, AppRadius,
// AppText, cardDecoration), поэтому одна и та же раскладка выглядит
// по-разному в каждой теме, а логика у всех тем общая.

enum AppThemeId { glass, bento, paper, classic }

/// Как выглядит карточка: заливка, полупрозрачное стекло или газетная линейка.
enum CardStyle { filled, tile, glass, ruled }

/// Навигация на широком экране.
enum NavStyle { rail, pills, masthead }

class ThemeSpec {
  final AppThemeId id;
  final String name;
  final String hint;
  final Brightness brightness;

  final Color bg;
  final Color surface;
  final Color surfaceHigh;
  final Color surfaceTop;
  final Color border;
  final Color text;
  final Color textDim;
  final Color accent;
  final Color accentDim;
  final Color onAccent;
  final Color red;
  final Color green;
  final Color blue;

  /// Непрозрачная поверхность для диалогов, шторок и меню.
  final Color sheet;

  /// Главная кнопка.
  final Color buttonBg;
  final Color buttonFg;

  final List<Color> accentGradient;

  /// Шрифт текста и шрифт заголовков/крупных цифр. null — системный.
  final String? bodyFont;
  final String? displayFont;
  final FontWeight displayWeight;

  /// Трекинг крупного кегля в долях размера (−0.04 = −4 %).
  final double displayTracking;

  final double radiusSmall;
  final double radiusMedium;
  final double radiusLarge;
  final double radiusPill;

  final CardStyle cardStyle;
  final NavStyle navStyle;

  /// Рубрики над блоками: цвет и разрядка.
  final Color eyebrowColor;
  final double eyebrowSpacing;

  const ThemeSpec({
    required this.id,
    required this.name,
    required this.hint,
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.surfaceHigh,
    required this.surfaceTop,
    required this.border,
    required this.text,
    required this.textDim,
    required this.accent,
    required this.accentDim,
    required this.onAccent,
    required this.red,
    required this.green,
    required this.blue,
    required this.sheet,
    required this.buttonBg,
    required this.buttonFg,
    required this.accentGradient,
    required this.bodyFont,
    required this.displayFont,
    required this.displayWeight,
    required this.displayTracking,
    required this.radiusSmall,
    required this.radiusMedium,
    required this.radiusLarge,
    required this.radiusPill,
    required this.cardStyle,
    required this.navStyle,
    required this.eyebrowColor,
    required this.eyebrowSpacing,
  });

  bool get isDark => brightness == Brightness.dark;
}

// Сохраняем идентификаторы профилей, которыми пользуются предыдущие версии.
const _classic = ThemeSpec(
  id: AppThemeId.classic,
  name: 'Кадр',
  hint: 'Кинематографичный фон и золотые акценты',
  brightness: Brightness.dark,
  bg: Color(0xFF0E131A),
  surface: Color(0xFF191F28),
  surfaceHigh: Color(0xFF262E39),
  surfaceTop: Color(0xFF36404D),
  border: Color(0xFF303944),
  text: Color(0xFFFCFCF8),
  textDim: Color(0xFFB0BBC7),
  accent: Color(0xFFFFD28A),
  accentDim: Color(0xFFEEB567),
  onAccent: Color(0xFF1D180F),
  red: Color(0xFFFF9588),
  green: Color(0xFF89DBBD),
  blue: Color(0xFF94C7FF),
  sheet: Color(0xFF191F28),
  buttonBg: Color(0xFFFFD28A),
  buttonFg: Color(0xFF1D180F),
  accentGradient: [Color(0xFFFFD28A), Color(0xFFEEB567)],
  bodyFont: 'Manrope',
  displayFont: 'Prata',
  displayWeight: FontWeight.w400,
  displayTracking: -0.023,
  radiusSmall: 12,
  radiusMedium: 18,
  radiusLarge: 22,
  radiusPill: 40,
  cardStyle: CardStyle.filled,
  navStyle: NavStyle.rail,
  eyebrowColor: Color(0xFFFFD28A),
  eyebrowSpacing: 1.45,
);

const _paper = ThemeSpec(
  id: AppThemeId.paper,
  name: 'Бумага',
  hint: 'Светлая страница и книжный набор',
  brightness: Brightness.light,
  bg: Color(0xFFFAF6EA),
  surface: Color(0xFFF3EEDF),
  surfaceHigh: Color(0xFFEAE4D4),
  surfaceTop: Color(0xFFE1DBC9),
  border: Color(0xFFC9C6B9),
  text: Color(0xFF1C211E),
  textDim: Color(0xFF5B6059),
  accent: Color(0xFFB9341C),
  accentDim: Color(0xFF972E1C),
  onAccent: Color(0xFFFFFDF6),
  red: Color(0xFFA62612),
  green: Color(0xFF176454),
  blue: Color(0xFF244F92),
  sheet: Color(0xFFFAF6EA),
  buttonBg: Color(0xFFB9341C),
  buttonFg: Color(0xFFFFFDF6),
  accentGradient: [Color(0xFFB9341C), Color(0xFF972E1C)],
  bodyFont: 'Plex Sans',
  displayFont: 'Prata',
  displayWeight: FontWeight.w400,
  displayTracking: -0.022,
  radiusSmall: 4,
  radiusMedium: 4,
  radiusLarge: 4,
  radiusPill: 4,
  cardStyle: CardStyle.ruled,
  navStyle: NavStyle.masthead,
  eyebrowColor: Color(0xFFB9341C),
  eyebrowSpacing: 1.8,
);

const _bento = ThemeSpec(
  id: AppThemeId.bento,
  name: 'Пульс',
  hint: 'Контрастные плитки и яркая типографика',
  brightness: Brightness.dark,
  bg: Color(0xFF0B0E19),
  surface: Color(0xFF141929),
  surfaceHigh: Color(0xFF21293E),
  surfaceTop: Color(0xFF2B3652),
  border: Color(0xFF333C55),
  text: Color(0xFFF3F6FF),
  textDim: Color(0xFFA5B2CD),
  accent: Color(0xFFD2FF50),
  accentDim: Color(0xFFB1E330),
  onAccent: Color(0xFF0B1019),
  red: Color(0xFFFF8F96),
  green: Color(0xFF55EED8),
  blue: Color(0xFF9DB9FF),
  sheet: Color(0xFF141929),
  buttonBg: Color(0xFFD2FF50),
  buttonFg: Color(0xFF0B1019),
  accentGradient: [Color(0xFFD2FF50), Color(0xFFB1E330)],
  bodyFont: 'Plex Sans',
  displayFont: 'Jost',
  displayWeight: FontWeight.w700,
  displayTracking: -0.032,
  radiusSmall: 8,
  radiusMedium: 12,
  radiusLarge: 14,
  radiusPill: 12,
  cardStyle: CardStyle.tile,
  navStyle: NavStyle.pills,
  eyebrowColor: Color(0xFFD2FF50),
  eyebrowSpacing: 1.45,
);

class AppTheme {
  static const specs = {AppThemeId.classic: _classic, AppThemeId.paper: _paper, AppThemeId.bento: _bento};

  static const _storeKey = 'app::theme';

  /// Меняется — перерисовывается всё приложение (см. MonkeyApp).
  static final notifier = ValueNotifier<AppThemeId>(AppThemeId.classic);
  static ThemeSpec get spec => specs[notifier.value] ?? _classic;

  static void restore() {
    final saved = LocalStore.readMap(_storeKey)?['id'];
    notifier.value = specs.keys.firstWhere((id) => id.name == saved, orElse: () => AppThemeId.classic);
  }

  static Future<void> select(AppThemeId value) async {
    final id = specs.containsKey(value) ? value : AppThemeId.classic;
    if (notifier.value == id) return;
    notifier.value = id;
    await LocalStore.writeMap(_storeKey, {'id': id.name});
  }
}

ThemeSpec get _t => AppTheme.spec;

// ─── Токены ───────────────────────────────────────────────────────────
//
// Имена остались прежними (gold — это теперь «акцент темы»), чтобы сотни
// мест в экранах не переписывать. Значения — геттеры: читаются при каждой
// отрисовке и меняются вместе с темой.

class AppColors {
  static Color get bg => _t.bg;
  static Color get surface => _t.surface;
  static Color get border => _t.border;
  static Color get gold => _t.accent;
  static Color get goldDim => _t.accentDim;
  static Color get text => _t.text;
  static Color get textDim => _t.textDim;
  static Color get red => _t.red;
  static Color get green => _t.green;
  static Color get blue => _t.blue;

  /// Чуть светлее поверхности — для вложенных блоков внутри карточек.
  static Color get surfaceHigh => _t.surfaceHigh;

  /// Верхний слой: всплывающие панели, карточки при наведении.
  static Color get surfaceTop => _t.surfaceTop;

  /// Непрозрачный фон шторок, диалогов и меню.
  static Color get sheet => _t.sheet;

  /// Текст и значки поверх акцентной заливки.
  static Color get onGold => _t.onAccent;

  /// Мягкая подсветка акцентом: подложка активных элементов.
  static Color goldWash(double alpha) => gold.withValues(alpha: alpha);

  static LinearGradient get goldGradient =>
      LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: _t.accentGradient);

  /// Затемнение (в светлой теме — высветление) поверх кадра, чтобы текст
  /// читался на любой обложке.
  static LinearGradient get scrim => LinearGradient(
    begin: Alignment.bottomCenter,
    end: Alignment.topCenter,
    stops: const [0.0, 0.5, 1.0],
    colors: [_t.bg.withValues(alpha: 0.95), _t.bg.withValues(alpha: 0.6), _t.bg.withValues(alpha: 0.1)],
  );
}

/// Скругления — свои у каждой темы: от газетных прямых углов до мягких плиток.
class AppRadius {
  static double get small => _t.radiusSmall;
  static double get medium => _t.radiusMedium;
  static double get large => _t.radiusLarge;
  static double get pill => _t.radiusPill;
}

class AppShadow {
  static List<BoxShadow> get card => _t.isDark
      ? const [BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 8))]
      : const [BoxShadow(color: Color(0x14111318), blurRadius: 14, offset: Offset(0, 4))];

  static List<BoxShadow> get raised => _t.isDark
      ? const [BoxShadow(color: Color(0x99000000), blurRadius: 28, offset: Offset(0, 14))]
      : const [BoxShadow(color: Color(0x1F111318), blurRadius: 24, offset: Offset(0, 10))];

  /// Свечение под активной карточкой.
  static List<BoxShadow> glow(Color color) => [
    BoxShadow(color: color.withValues(alpha: 0.28), blurRadius: 26, offset: const Offset(0, 10)),
  ];
}

/// Стили заголовков и крупных цифр — шрифт и насечка темы.
class AppText {
  static TextStyle display(double size, {Color? color, double height = 1.05}) => TextStyle(
    fontFamily: _t.displayFont,
    fontWeight: _t.displayWeight,
    fontSize: size,
    height: height,
    letterSpacing: size * _t.displayTracking,
    color: color ?? AppColors.text,
  );

  /// Цифры: отдельный набор, цифры одной ширины — суммы не «пляшут».
  static TextStyle number(double size, {Color? color}) => display(size, color: color).copyWith(
    fontFamily: _t.id == AppThemeId.classic ? 'Manrope' : _t.displayFont,
    fontWeight: _t.id == AppThemeId.classic ? FontWeight.w800 : _t.displayWeight,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

/// Надпись-рубрика над блоком: мелкая, разрежённая, приглушённая.
TextStyle get kEyebrowStyle => TextStyle(
  color: _t.eyebrowColor,
  fontSize: _t.id == AppThemeId.classic ? 10.5 : 11.5,
  letterSpacing: _t.eyebrowSpacing,
  fontWeight: _t.id == AppThemeId.bento ? FontWeight.w700 : FontWeight.w600,
);

/// Рамка карточки — по-своему в каждой теме.
BoxDecoration cardDecoration({bool highlighted = false, bool raised = false}) {
  final t = _t;
  switch (t.cardStyle) {
    case CardStyle.ruled:
      return BoxDecoration(
        color: raised ? t.surfaceHigh : t.surface,
        border: Border.all(color: highlighted ? t.accent : t.border, width: highlighted ? 1.5 : 1),
        borderRadius: BorderRadius.circular(t.radiusMedium),
      );
    case CardStyle.tile:
      return BoxDecoration(
        color: raised ? t.surfaceHigh : t.surface,
        border: highlighted ? Border.all(color: t.accent, width: 1.5) : null,
        borderRadius: BorderRadius.circular(t.radiusMedium),
        boxShadow: raised
            ? AppShadow.card
            : const [BoxShadow(color: Color(0x0A111318), blurRadius: 2, offset: Offset(0, 1))],
      );
    case CardStyle.glass:
      return BoxDecoration(
        color: raised ? t.surfaceHigh : t.surface,
        border: Border.all(
          color: highlighted ? t.accent.withValues(alpha: 0.7) : t.border,
          width: highlighted ? 1.5 : 1,
        ),
        borderRadius: BorderRadius.circular(t.radiusMedium),
      );
    case CardStyle.filled:
      return BoxDecoration(
        color: raised ? t.surfaceHigh : t.surface,
        border: Border.all(color: highlighted ? t.accentDim : t.border, width: highlighted ? 1.5 : 1),
        borderRadius: BorderRadius.circular(t.radiusMedium),
        boxShadow: raised ? AppShadow.card : null,
      );
  }
}

class AppBackdrop extends StatelessWidget {
  const AppBackdrop({super.key});
  @override
  Widget build(BuildContext context) => ColoredBox(color: AppColors.bg);
}

ThemeData buildAppTheme() {
  final t = _t;
  final dark = t.isDark;

  final scheme = (dark ? const ColorScheme.dark() : const ColorScheme.light()).copyWith(
    primary: t.accent,
    onPrimary: t.onAccent,
    secondary: t.accentDim,
    onSecondary: t.onAccent,
    surface: t.sheet,
    onSurface: t.text,
    surfaceContainer: t.surface,
    surfaceContainerHigh: t.surfaceHigh,
    surfaceContainerHighest: t.surfaceTop,
    onSurfaceVariant: t.textDim,
    outlineVariant: t.border,
    primaryContainer: Color.alphaBlend(t.accent.withValues(alpha: .15), t.surface),
    onPrimaryContainer: t.accent,
    secondaryContainer: t.surfaceHigh,
    onSecondaryContainer: t.text,
    error: t.red,
    onError: Colors.white,
    outline: t.border,
  );

  // Заголовки — шрифтом темы для крупного кегля, остальное — текстовым.
  final textTheme = TextTheme(
    displaySmall: AppText.display(34),
    headlineMedium: AppText.display(26, height: 1.12),
    titleLarge: AppText.display(20, height: 1.2),
    titleMedium: TextStyle(color: t.text, fontSize: 16, fontWeight: FontWeight.w700),
    titleSmall: TextStyle(color: t.text, fontSize: 14, fontWeight: FontWeight.w600),
    bodyLarge: TextStyle(color: t.text, fontSize: 15, height: 1.5),
    bodyMedium: TextStyle(color: t.text, fontSize: 14, height: 1.5),
    bodySmall: TextStyle(color: t.textDim, fontSize: 12, height: 1.45),
    labelLarge: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
    labelSmall: TextStyle(color: t.textDim, fontSize: 10, letterSpacing: 0.9, fontWeight: FontWeight.w700),
  );

  OutlineInputBorder inputBorder(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(t.radiusSmall),
    borderSide: BorderSide(color: color),
  );

  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.radiusPill));

  return ThemeData(
    useMaterial3: true,
    brightness: t.brightness,
    colorScheme: scheme,
    fontFamily: t.bodyFont,
    scaffoldBackgroundColor: t.bg,
    canvasColor: t.bg,
    dividerColor: t.border,
    textTheme: textTheme,
    splashFactory: InkSparkle.splashFactory,

    appBarTheme: AppBarTheme(
      backgroundColor: t.bg,
      foregroundColor: t.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: AppText.display(18, height: 1.2),
    ),

    cardTheme: CardThemeData(
      color: t.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radiusMedium),
        side: BorderSide(color: t.border),
      ),
    ),

    dividerTheme: DividerThemeData(color: t.border, thickness: 1, space: 1),

    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? t.bg : t.surfaceHigh,
      hintStyle: TextStyle(color: t.textDim, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: inputBorder(t.border),
      enabledBorder: inputBorder(t.border),
      focusedBorder: inputBorder(t.accentDim),
      errorBorder: inputBorder(t.red),
    ),

    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: t.buttonBg,
        foregroundColor: t.buttonFg,
        disabledBackgroundColor: t.surfaceHigh,
        disabledForegroundColor: t.textDim,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        shape: shape,
        textStyle: TextStyle(
          fontFamily: t.bodyFont,
          fontSize: 14,
          fontWeight: FontWeight.w700,
          letterSpacing: t.id == AppThemeId.paper ? 0.8 : -0.1,
        ),
        elevation: 0,
      ),
    ),

    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: t.id == AppThemeId.paper ? t.accent : t.text,
        side: BorderSide(color: t.id == AppThemeId.paper ? t.accent : t.border),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
        shape: shape,
        textStyle: TextStyle(fontFamily: t.bodyFont, fontSize: 13.5, fontWeight: FontWeight.w600),
      ),
    ),

    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: dark ? t.accent : t.blue,
        textStyle: TextStyle(fontFamily: t.bodyFont, fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),

    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: t.textDim)),

    // Всплывающие поверхности не должны светлеть от tint Material 3.
    dialogTheme: DialogThemeData(
      backgroundColor: t.sheet,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.radiusLarge)),
      titleTextStyle: AppText.display(18, height: 1.2),
      contentTextStyle: TextStyle(fontFamily: t.bodyFont, color: t.textDim, fontSize: 14, height: 1.5),
    ),

    popupMenuTheme: PopupMenuThemeData(
      color: t.sheet,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radiusMedium),
        side: BorderSide(color: t.border),
      ),
      textStyle: TextStyle(fontFamily: t.bodyFont, color: t.text, fontSize: 14),
    ),

    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: t.sheet,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(t.radiusLarge))),
    ),

    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(t.sheet),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),

    listTileTheme: ListTileThemeData(
      textColor: t.text,
      iconColor: t.textDim,
      titleTextStyle: TextStyle(color: t.text, fontSize: 15, fontFamily: t.bodyFont),
      subtitleTextStyle: TextStyle(color: t.textDim, fontSize: 12, fontFamily: t.bodyFont),
    ),

    snackBarTheme: SnackBarThemeData(
      backgroundColor: dark ? t.surfaceTop : t.text,
      contentTextStyle: TextStyle(color: dark ? t.text : t.bg, fontSize: 14, fontFamily: t.bodyFont),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.radiusSmall)),
    ),

    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: t.surface,
      indicatorColor: t.accent.withValues(alpha: 0.16),
      selectedLabelTextStyle: TextStyle(color: t.accent, fontSize: 12, fontWeight: FontWeight.w700),
      unselectedLabelTextStyle: TextStyle(color: t.textDim, fontSize: 12),
    ),

    drawerTheme: DrawerThemeData(backgroundColor: t.sheet, surfaceTintColor: Colors.transparent),

    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: t.accent,
      linearTrackColor: t.surfaceHigh,
      circularTrackColor: Colors.transparent,
    ),

    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: dark ? t.sheet : t.text,
        borderRadius: BorderRadius.circular(t.radiusSmall),
        border: Border.all(color: t.border),
      ),
      textStyle: TextStyle(color: dark ? t.text : t.bg, fontSize: 12),
    ),
  );
}
