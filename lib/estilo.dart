import 'package:flutter/material.dart';

const noche = Color(0xFF1C1C27), nocheClara = Color(0xFF2A2A39), oro = Color(0xFFF4B33C), tinta = Color(0xFF222222);
const papel = Color(0xFFF7F6FA), gris = Color(0xFF5C5C6B), grisClaro = Color(0xFFB9B9C6), naranja = Color(0xFFF59300);
const verde = Color(0xFF2FA35F), rojo = Color(0xFFD0433B), rojoClaro = Color(0xFFFF8A80), azul = Color(0xFF1F77C9);

/// Desde este ancho entra el menú al costado.
const ancha = 900.0;
bool esAncha(BuildContext c) => MediaQuery.sizeOf(c).width >= ancha;

ThemeData tema() {
  final base = ThemeData(
    brightness: Brightness.dark,
    fontFamily: 'Schibsted',
    colorScheme: const ColorScheme.dark(
      primary: oro,
      onPrimary: tinta,
      secondary: oro,
      onSecondary: tinta,
      surface: noche,
      onSurface: Colors.white,
      onSurfaceVariant: grisClaro,
      error: rojoClaro,
      onError: tinta,
      outline: Color(0xFF77778A),
      surfaceContainerHigh: nocheClara,
      surfaceContainer: nocheClara,
    ),
    scaffoldBackgroundColor: noche,
  );
  const redondo = BorderRadius.all(Radius.circular(16));
  OutlineInputBorder borde(Color c, [double ancho = 1]) => OutlineInputBorder(
    borderRadius: redondo,
    borderSide: BorderSide(color: c, width: ancho),
  );
  return base.copyWith(
    appBarTheme: const AppBarTheme(backgroundColor: noche, foregroundColor: Colors.white, elevation: 0, scrolledUnderElevation: 0, toolbarHeight: 64),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: oro,
        foregroundColor: tinta,
        disabledBackgroundColor: const Color(0xFF4A4A59),
        disabledForegroundColor: grisClaro,
        minimumSize: const Size(120, 48),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontFamily: 'Schibsted', fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: oro,
        side: const BorderSide(color: oro),
        minimumSize: const Size(64, 44),
        shape: const StadiumBorder(),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: oro)),
    inputDecorationTheme: InputDecorationTheme(
      border: borde(const Color(0xFF77778A)),
      enabledBorder: borde(const Color(0xFF77778A)),
      focusedBorder: borde(oro, 2),
      errorBorder: borde(rojoClaro),
      focusedErrorBorder: borde(rojoClaro, 2),
      floatingLabelStyle: const TextStyle(color: oro),
      labelStyle: const TextStyle(color: grisClaro),
      helperMaxLines: 2,
      errorMaxLines: 3,
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: noche,
      selectedColor: oro,
      side: BorderSide(color: Color(0xFF77778A)),
      shape: StadiumBorder(),
      showCheckmark: false,
      labelStyle: TextStyle(fontFamily: 'Schibsted', color: Colors.white),
      secondaryLabelStyle: TextStyle(fontFamily: 'Schibsted', color: tinta, fontWeight: FontWeight.w700),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: nocheClara,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(20))),
      titleTextStyle: TextStyle(fontFamily: 'Schibsted', fontSize: 21, fontWeight: FontWeight.w700, color: Colors.white),
    ),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: nocheClara, showDragHandle: true),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: papel,
      contentTextStyle: TextStyle(fontFamily: 'Schibsted', color: tinta, fontSize: 15),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
    ),
    dividerTheme: const DividerThemeData(color: Color(0xFF3A3A4B), space: 1),
  );
}

const _dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];

String hora(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
String fecha(DateTime d) => '${_dias[d.weekday - 1]} ${d.day} de ${_meses[d.month - 1]}';
String fechaCorta(DateTime d) => '${_dias[d.weekday - 1].substring(0, 3)} ${d.day} ${_meses[d.month - 1].substring(0, 3)}';
bool mismoDia(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

String cuando(DateTime d, DateTime ahora) => mismoDia(d, ahora)
    ? 'Hoy'
    : mismoDia(d, DateTime(ahora.year, ahora.month, ahora.day + 1))
    ? 'Mañana'
    : fechaCorta(d);

String inicial(String t) => t[0].toUpperCase() + t.substring(1);
String bs(num n) => 'Bs ${n == n.roundToDouble() ? n.toInt() : n.toStringAsFixed(2).replaceAll('.', ',')}';
String duracion(int minutos) => minutos < 60 ? '$minutos min' : '${minutos ~/ 60} h${minutos % 60 == 0 ? '' : ' ${minutos % 60} min'}';
String miles(int n) => '$n'.replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+$)'), (_) => '.');
