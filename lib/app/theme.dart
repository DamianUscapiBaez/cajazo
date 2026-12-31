// Tema central: superficies, bordes, inputs y navegación de Cajita.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pos_pro/app/app_layout.dart';

// Color de ilustración y papel, independiente del modo oscuro.
const paper = Colors.white;
const paperInk = Color(0xff1b1d21);
const googleBlue = Color(0xff4285f4);
const colorSwatchOutline = Color(0x66858FA3);
const checkerLight = Color(0xffeef2f7), checkerDark = Color(0xffd5dce5);
const quoteColors = [0xff52619a, 0xff28796e, 0xff7952a0, 0xff263238];
const mint = Color(0xff82b8ff);
/// Logo: celeste y tinta; no cambia con el color del negocio.
const identitySky = Color(0xff3db9ff), identityInk = Color(0xff06263f);

/// Medidas únicas del diseño. Usa estos valores en lugar de números sueltos.
abstract final class AppRadius {
  static const double sm = 8; // etiquetas, imágenes pequeñas
  static const double md = 12; // botones, campos, chips
  static const double lg = 14; // tarjetas y paneles
  static const double xl = 20; // diálogos y hojas
  static const double pill = 999;
}

abstract final class AppSpace {
  static const double xs = 4, sm = 8, md = 12, lg = 16, xl = 24, xxl = 32;
  /// Ancho máximo del contenido en escritorio y Web.
  static const double page = 1680;

  /// Márgenes de una pantalla. El contenido empieza donde empieza el título y,
  /// en monitores muy anchos, el espacio sobrante queda a la derecha.
  static EdgeInsets margins(double width) {
    final gap = width >= 800 ? xl : lg;
    if (AppLayout.touchApp) {
      // Tablet: mismas fichas del celular, centradas y sin estirarse.
      return EdgeInsets.symmetric(vertical: gap, horizontal: width > 1080 ? (width - 1032) / 2 : gap);
    }
    return EdgeInsets.fromLTRB(gap, gap, width > page + gap * 2 ? width - page - gap : gap, gap);
  }
}

/// Tecla de cobrar. El amarillo se reserva para vender: no usarlo en otra acción.
const keyYellow = Color(0xffffc83d), keyEdge = Color(0xffdb9c0c);
const keyInk = Color(0xff101a38);

/// Fondos de los productos sin foto: (fondo, tinta). Todos claros y de la misma
/// intensidad, para que la vitrina se vea pareja junto al celeste.
const productTints = [
  (Color(0xffdcf1ff), Color(0xff0a5c97)), (Color(0xffddf5ea), Color(0xff0b6a48)),
  (Color(0xfffff1cf), Color(0xff7d5200)), (Color(0xffe9e8ff), Color(0xff4a47a8)),
  (Color(0xffffe9e1), Color(0xff9c4326)), (Color(0xffd9f4f4), Color(0xff0a6166)),
];

/// Visor de la caja: superficie oscura teñida con el color del negocio.
class RegisterColors extends ThemeExtension<RegisterColors> {
  final Color ink, onInk, muted, bar, selected;
  const RegisterColors({required this.ink, required this.onInk,
    required this.muted, required this.bar, required this.selected});

  factory RegisterColors.brand(Color fill, bool dark) {
    final ink = Color.lerp(fill, _night, dark ? .72 : .88)!;
    return RegisterColors(
      ink: ink,
      onInk: Colors.white,
      muted: Color.lerp(ink, Colors.white, .74)!,
      bar: Color.lerp(ink, fill, .55)!,
      selected: fill,
    );
  }

  static RegisterColors of(BuildContext context) =>
      Theme.of(context).extension<RegisterColors>() ??
      RegisterColors.brand(brandColors.values.first,
        Theme.of(context).brightness == Brightness.dark);

  @override
  RegisterColors copyWith({Color? ink, Color? onInk, Color? muted, Color? bar,
    Color? selected}) => RegisterColors(ink: ink ?? this.ink,
      onInk: onInk ?? this.onInk, muted: muted ?? this.muted,
      bar: bar ?? this.bar, selected: selected ?? this.selected);

  @override
  RegisterColors lerp(covariant RegisterColors? other, double t) => other == null
      ? this
      : RegisterColors(
          ink: Color.lerp(ink, other.ink, t)!,
          onInk: Color.lerp(onInk, other.onInk, t)!,
          muted: Color.lerp(muted, other.muted, t)!,
          bar: Color.lerp(bar, other.bar, t)!,
          selected: Color.lerp(selected, other.selected, t)!,
        );
}

/// Tipografía de títulos e importes: cifras del mismo ancho para que no bailen.
TextStyle displayType(double size, {Color? color, double? height}) => TextStyle(
  fontFamily: 'Bricolage', fontWeight: FontWeight.w800, fontSize: size,
  letterSpacing: size * -.02, height: height, color: color,
  fontFeatures: const [FontFeature.tabularFigures()],
);

// Colores de estado: (modo claro, modo oscuro).
const statusSuccess = (Color(0xff087a45), Color(0xff5fe0a0));
const statusWarning = (Color(0xffa35500), Color(0xffffc46b));

/// Azul noche con el que se mezclan las tintas y el visor.
const _night = Color(0xff04121f);

/// Un color de negocio: relleno claro y vivo, canto de la tecla, y el mismo
/// tono para textos sobre blanco y sobre fondo oscuro (contraste mínimo 4.5).
typedef _Brand = ({Color fill, Color edge, Color text, Color onDark});
const _brands = <String, _Brand>{
  'Azul cielo': (fill: Color(0xff3db9ff), edge: Color(0xff0b84d8),
    text: Color(0xff0068b3), onDark: Color(0xff74ceff)),
  'Turquesa': (fill: Color(0xff2ed6c6), edge: Color(0xff0a9a8f),
    text: Color(0xff00716a), onDark: Color(0xff5fe6d8)),
  'Violeta': (fill: Color(0xffb79bff), edge: Color(0xff7b52e0),
    text: Color(0xff6236c9), onDark: Color(0xffc9b4ff)),
  'Esmeralda': (fill: Color(0xff46d98a), edge: Color(0xff12a35a),
    text: Color(0xff00703c), onDark: Color(0xff6fe8a8)),
  'Coral': (fill: Color(0xffff937c), edge: Color(0xffdc4d33),
    text: Color(0xffb3301a), onDark: Color(0xffffab98)),
  'Índigo': (fill: Color(0xff8fa6ff), edge: Color(0xff4a60e0),
    text: Color(0xff3a4bc8), onDark: Color(0xffaebeff)),
};

final brandColors = <String, Color>{for (final e in _brands.entries) e.key: e.value.fill};

/// Nombre vigente; los guardados que ya no existen usan el primero.
String brandName(Object? name) => _brands.containsKey(name) ? '$name' : _brands.keys.first;

/// Tecla: cara plana con el canto de abajo más oscuro. Al presionar se hunde
/// porque el tema baja [depth]. La usan botones y tarjetas.
class KeyShape extends OutlinedBorder {
  final Color edge;
  final double radius, depth;
  const KeyShape({super.side, required this.edge, this.radius = AppRadius.md, this.depth = 4});

  RRect _box(Rect rect) => RRect.fromRectAndRadius(rect, Radius.circular(radius));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => Path()..addRRect(_box(rect));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_box(rect).deflate(side.width));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final box = _box(rect);
    if (side.style == BorderStyle.solid && side.width > 0) {
      canvas.drawRRect(box.deflate(side.width / 2), side.toPaint());
    }
    if (depth <= 0 || rect.height <= depth) return;
    final face = _box(Rect.fromLTRB(rect.left, rect.top, rect.right, rect.bottom - depth));
    canvas.drawDRRect(box, face, Paint()..color = edge);
  }

  @override
  KeyShape copyWith({BorderSide? side}) =>
      KeyShape(side: side ?? this.side, edge: edge, radius: radius, depth: depth);

  @override
  KeyShape scale(double t) => KeyShape(side: side.scale(t), edge: edge,
    radius: radius * t, depth: depth * t);

  static KeyShape _mix(KeyShape a, KeyShape b, double t) => KeyShape(
    side: BorderSide.lerp(a.side, b.side, t),
    edge: Color.lerp(a.edge, b.edge, t)!,
    radius: a.radius + (b.radius - a.radius) * t,
    depth: a.depth + (b.depth - a.depth) * t);

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) =>
      a is KeyShape ? _mix(a, this, t) : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) =>
      b is KeyShape ? _mix(this, b, t) : super.lerpTo(b, t);

  @override
  bool operator ==(Object other) => other is KeyShape && other.side == side &&
      other.edge == edge && other.radius == radius && other.depth == depth;

  @override
  int get hashCode => Object.hash(side, edge, radius, depth);
}

/// Toldo de la tienda bajo la barra celeste: flecos celestes y azul oscuro,
/// separados por blancos. Son los mismos tres colores de los interruptores.
class AwningShape extends ShapeBorder {
  final Color bright, deep, paper, line;
  const AwningShape({required this.bright, required this.deep,
    required this.paper, required this.line});

  factory AwningShape.of(BuildContext context) => AwningShape.scheme(Theme.of(context).colorScheme);
  factory AwningShape.scheme(ColorScheme cs) => AwningShape(
    bright: cs.primaryFixed,
    // De noche el azul oscuro no se vería: lo reemplaza el canto de la tecla.
    deep: cs.brightness == Brightness.dark ? cs.primaryFixedDim : cs.onPrimaryFixed,
    paper: cs.surface,
    line: cs.outlineVariant);

  static const double drop = 12;

  /// De cuatro en cuatro: dos barras juntas continúan la secuencia.
  static int _count(double width) => (width / 104).round().clamp(1, 100) * 4;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => Path()..addRect(rect);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => Path()..addRect(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final n = _count(rect.width), w = rect.width / n;
    final edge = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (var i = 0; i < n; i++) {
      final x = rect.left + w * i;
      final fringe = Path()
        ..moveTo(x, rect.bottom)
        ..lineTo(x, rect.bottom + drop * .35)
        ..arcToPoint(Offset(x + w, rect.bottom + drop * .35),
          radius: Radius.elliptical(w / 2, drop * .65), clockwise: false)
        ..lineTo(x + w, rect.bottom);
      final color = i.isOdd ? paper : i % 4 == 0 ? bright : deep;
      canvas.drawPath(fringe, Paint()..color = color);
      if (i.isOdd) canvas.drawPath(fringe, edge);
    }
  }

  @override
  ShapeBorder scale(double t) => this;

  @override
  bool operator ==(Object other) => other is AwningShape && other.bright == bright &&
      other.deep == deep && other.paper == paper && other.line == line;

  @override
  int get hashCode => Object.hash(bright, deep, paper, line);
}

/// Marco común de todas las pantallas y ventanas. Respeta la letra grande del
/// sistema hasta 1.5×: más allá los importes y botones no caben en un celular.
/// En la web, las ventanas y pantallas internas llevan barra blanca; el toldo
/// es de la pantalla principal.
Widget responsiveText(BuildContext context, Widget? child) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  return MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.5,
    child: Theme(
      data: !AppLayout.desk(context) ? theme : theme.copyWith(
        appBarTheme: theme.appBarTheme.copyWith(
          backgroundColor: cs.surface,
          foregroundColor: cs.onSurface,
          shape: Border(bottom: BorderSide(color: cs.outlineVariant)),
          titleTextStyle: displayType(19, height: 1.2, color: cs.onSurface),
        )),
      child: child ?? const SizedBox.shrink(),
    ),
  );
}

ThemeData style(bool dark, {Object? brand}) => AppTheme.build(dark, brand: brand);

abstract final class AppTheme {
  static ThemeData build(bool dark, {Object? brand}) {
    final color = _brands[brandName(brand)]!;
    final fill = color.fill;
    // De día manda el blanco, con apenas un aire del color. De noche, azul noche.
    Color tone(double day, double night) => dark
        ? Color.lerp(const Color(0xff0d1d2b), fill, night)!
        : Color.lerp(Colors.white, color.edge, day)!;
    final fixedInk = Color.lerp(fill, _night, .88)!;
    final tint = dark ? tone(0, .32) : Color.lerp(Colors.white, fill, .20)!;
    final onTint = dark ? const Color(0xffeef8ff) : color.text;
    final scheme = ColorScheme.fromSeed(
      seedColor: color.edge,
      brightness: dark ? Brightness.dark : Brightness.light,
      // primary es para textos e iconos; los rellenos usan primaryFixed.
      primary: dark ? color.onDark : color.text,
      onPrimary: dark ? _night : Colors.white,
      primaryFixed: fill,
      primaryFixedDim: color.edge,
      onPrimaryFixed: fixedInk,
      onPrimaryFixedVariant: fixedInk,
      primaryContainer: tint,
      onPrimaryContainer: onTint,
      secondaryContainer: tint,
      onSecondaryContainer: onTint,
      error: dark ? const Color(0xffff8a80) : const Color(0xffc62828),
      onError: dark ? const Color(0xff2a0505) : Colors.white,
      surface: tone(0, .06),
      surfaceContainerLowest: tone(0, .02),
      surfaceContainerLow: tone(.035, .10),
      surfaceContainer: tone(.075, .14),
      surfaceContainerHigh: tone(.11, .18),
      surfaceContainerHighest: tone(.16, .25),
      onSurface: dark ? const Color(0xffeef8ff) : const Color(0xff0b2236),
      onSurfaceVariant: dark ? const Color(0xff9fbdd3) : const Color(0xff46627a),
      outlineVariant: tone(.17, .22),
    );
    // Canto de las tarjetas y de los botones blancos.
    final brim = dark ? const Color(0xff081521) : tone(.30, 0);
    final register = RegisterColors.brand(fill, dark);
    final edge = scheme.outlineVariant;
    final control = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
    );
    OutlineInputBorder field(Color color, [double width = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: BorderSide(color: color, width: width),
    );
    const buttonText = TextStyle(
      fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 0,
    );
    const buttonPadding = EdgeInsets.fromLTRB(16, 10, 16, 14);
    // La tecla se hunde al presionar y queda plana si está desactivada.
    WidgetStateProperty<OutlinedBorder> key(Color edge) => WidgetStateProperty.resolveWith(
      (states) => KeyShape(edge: edge,
        depth: states.contains(WidgetState.disabled) ? 0
            : states.contains(WidgetState.pressed) ? 1 : 4));
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Inter',
      colorScheme: scheme,
      extensions: [register],
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: QuickPageTransitions(),
        TargetPlatform.linux: QuickPageTransitions(),
        TargetPlatform.windows: QuickPageTransitions(),
        TargetPlatform.macOS: QuickPageTransitions(),
        TargetPlatform.iOS: QuickPageTransitions(),
      }),
      scaffoldBackgroundColor: dark ? Color.lerp(const Color(0xff071420), fill, .03)!
          : Color.lerp(Colors.white, fill, .05)!,
      appBarTheme: AppBarTheme(
        backgroundColor: fill,
        foregroundColor: Colors.white,
        // La franja de gestos de Android toma el color de la app, no negro.
        systemOverlayStyle: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: scheme.surface,
          systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
        shape: AwningShape.scheme(scheme),
        titleTextStyle: displayType(19, height: 1.2, color: Colors.white),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.xl)),
      ),
      chipTheme: ChipThemeData(
        shape: control,
        side: WidgetStateBorderSide.resolveWith((states) =>
          states.contains(WidgetState.selected)
              ? BorderSide(color: scheme.primary, width: 1.6) : BorderSide(color: edge)),
        backgroundColor: scheme.surface,
        selectedColor: scheme.primaryContainer,
        labelStyle: TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w700,
          letterSpacing: 0, color: WidgetStateColor.resolveWith((states) =>
            states.contains(WidgetState.disabled) ? scheme.onSurface.withValues(alpha: .38)
              : states.contains(WidgetState.selected) ? scheme.onPrimaryContainer : scheme.onSurface)),
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: fill,
        foregroundColor: fixedInk,
        elevation: 0,
        highlightElevation: 0,
        hoverElevation: 0,
        focusElevation: 0,
        shape: KeyShape(edge: color.edge, radius: AppRadius.lg),
      ),
      dividerTheme: DividerThemeData(color: edge, space: 24, thickness: 1),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        iconColor: scheme.onSurfaceVariant,
        leadingAndTrailingTextStyle: TextStyle(fontFamily: 'Inter', fontSize: 14,
          fontWeight: FontWeight.w700, color: scheme.onSurface,
          fontFeatures: const [FontFeature.tabularFigures()]),
      ),
      // Sin las líneas dobles que Material dibuja al expandir dentro de una tarjeta.
      expansionTileTheme: const ExpansionTileThemeData(
        shape: Border(), collapsedShape: Border(),
      ),
      cardTheme: CardThemeData(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: KeyShape(side: BorderSide(color: edge), edge: brim,
          radius: AppRadius.lg, depth: 3),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) && !states.contains(WidgetState.disabled) ? fill : null),
        thumbColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) && !states.contains(WidgetState.disabled) ? fixedInk : null),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) && !states.contains(WidgetState.disabled) ? fill : null),
        checkColor: WidgetStatePropertyAll(fixedInk),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: BorderSide(color: edge),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: register.ink,
        contentTextStyle: const TextStyle(fontFamily: 'Inter', fontSize: 14, color: Colors.white),
        actionTextColor: keyYellow,
        shape: control,
      ),
      tooltipTheme: const TooltipThemeData(waitDuration: Duration(milliseconds: 400)),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHighest,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primaryContainer,
        elevation: 0,
        height: 72,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primaryContainer,
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(scheme.surface),
          shape: WidgetStatePropertyAll(control),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? scheme.surfaceContainerLow : scheme.surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        border: field(edge),
        enabledBorder: field(edge),
        disabledBorder: field(edge),
        focusedBorder: field(scheme.primary, 1.6),
        errorBorder: field(scheme.error),
        focusedErrorBorder: field(scheme.error, 1.6),
      ),
      // Bricolage para títulos e importes; Inter (400 y 700) para leer y operar.
      textTheme: TextTheme(
        displaySmall: displayType(38, height: 1.15),
        headlineMedium: displayType(28, height: 1.2),
        headlineSmall: displayType(24, height: 1.25),
        titleLarge: displayType(19, height: 1.3),
        titleMedium: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -.2),
        titleSmall: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 0),
        // Material separa las letras del texto; Inter se lee mejor sin eso.
        bodyLarge: const TextStyle(height: 1.45, fontSize: 15, letterSpacing: 0),
        bodyMedium: const TextStyle(height: 1.45, fontSize: 14, letterSpacing: 0),
        bodySmall: const TextStyle(height: 1.35, fontSize: 12.5, letterSpacing: 0),
        labelLarge: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 0),
        labelMedium: const TextStyle(fontSize: 12, letterSpacing: 0),
        labelSmall: const TextStyle(fontSize: 11, letterSpacing: 0),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 44),
          padding: buttonPadding,
          textStyle: buttonText,
          backgroundColor: scheme.surface,
          foregroundColor: scheme.primary,
          side: BorderSide(color: edge),
        ).copyWith(shape: key(brim)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(44, 44),
          padding: buttonPadding,
          textStyle: buttonText,
          backgroundColor: fill,
          foregroundColor: fixedInk,
        ).copyWith(shape: key(color.edge)),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(44, 44),
          textStyle: buttonText,
          shape: control,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
          shape: WidgetStatePropertyAll(control),
          side: WidgetStatePropertyAll(BorderSide(color: edge)),
        ),
      ),
    );
  }
}

/// Las preferencias anteriores de modo sistema/oscuro se conservan.
ThemeMode posThemeMode(Object? value) => switch (value) {
  'dark' => ThemeMode.dark,
  'system' => ThemeMode.system,
  _ => ThemeMode.light,
};

/// Hojas inferiores: suben y bajan rápido en toda la app.
const quickSheet = AnimationStyle(
  duration: Duration(milliseconds: 170), reverseDuration: Duration(milliseconds: 110));

/// Cambio de pantalla corto: entra desde la derecha con un desvanecido leve.
/// El que trae Flutter en Android dura 450 ms.
class QuickPageTransitions extends PageTransitionsBuilder {
  const QuickPageTransitions();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 170);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 120);

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context,
      Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return SlideTransition(
      position: animation.drive(Tween(begin: const Offset(.06, 0), end: Offset.zero)
          .chain(CurveTween(curve: Curves.easeOutCubic))),
      child: FadeTransition(
        opacity: animation.drive(CurveTween(curve: const Interval(0, .7))), child: child));
  }
}
