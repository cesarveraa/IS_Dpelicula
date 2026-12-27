import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cine.dart';
import 'modelos.dart';
import 'reparto.dart';

final cineProvider = Provider<Cine>((_) => throw UnimplementedError());
final relojProvider = Provider<DateTime Function()>((_) => DateTime.now);

final sesionProvider = AsyncNotifierProvider<Sesion, Cuenta?>(Sesion.new);

/// La cuenta abierta. Se cierra sola después de una hora sin tocar la app.
class Sesion extends AsyncNotifier<Cuenta?> {
  static const quieta = Duration(hours: 1);
  static const _ultima = 'ultima_vez';
  DateTime? _anotada;

  Cine get _cine => ref.read(cineProvider);
  DateTime get _ahora => ref.read(relojProvider)();

  @override
  Future<Cuenta?> build() async {
    final revisar = Timer.periodic(const Duration(seconds: 30), (_) => vencer());
    ref.onDispose(revisar.cancel);
    _cine.alCerrarse = () => state = const AsyncData(null);
    if (_vencida) await _cine.conexion.recordar(null);
    return _cine.abrir();
  }

  bool get _vencida {
    final t = _cine.conexion.guardado.getInt(_ultima);
    return t != null && _ahora.difference(DateTime.fromMillisecondsSinceEpoch(t)) >= quieta;
  }

  /// Alguien está usando la app. Se anota cada tanto, no en cada toque.
  void tocar() {
    if (_anotada != null && _ahora.difference(_anotada!) < const Duration(seconds: 20)) return;
    if (_vencida && state.valueOrNull != null) {
      vencer();
      return;
    }
    _anotada = _ahora;
    unawaited(_cine.conexion.guardado.setInt(_ultima, _anotada!.millisecondsSinceEpoch));
  }

  void vencer() {
    if (state.valueOrNull != null && _vencida) unawaited(salir());
  }

  /// Deja abierta la cuenta que devuelve [hacer].
  Future<Cuenta> abrir(Future<Cuenta> Function(Cine) hacer) async {
    final c = await hacer(_cine);
    _anotada = null;
    await _cine.conexion.guardado.remove(_ultima);
    tocar();
    state = AsyncData(c);
    return c;
  }

  /// Cambia los datos de la cuenta abierta.
  Future<void> cambiar(Future<Cuenta> Function(Cine) hacer) async => state = AsyncData(await hacer(_cine));

  Future<void> salir() async {
    await _cine.salir();
    state = const AsyncData(null);
  }
}

/// Quién soy. Lo que depende de la cuenta se vuelve a pedir cuando cambia.
final yoProvider = Provider<Cuenta?>((ref) => ref.watch(sesionProvider).valueOrNull);
final _miId = Provider<int?>((ref) => ref.watch(yoProvider)?.id);

final peliculasProvider = FutureProvider<List<Pelicula>>((ref) => ref.watch(cineProvider).peliculas());
final salasProvider = FutureProvider<List<Sala>>((ref) => ref.watch(cineProvider).salas());
final funcionesProvider = FutureProvider<List<Funcion>>((ref) => ref.watch(cineProvider).funciones());
final ocupadasProvider = FutureProvider.autoDispose.family<Set<Butaca>, int>((ref, funcion) => ref.watch(cineProvider).ocupadas(funcion));

FutureProvider<T> _mio<T>(Future<T> Function(Cine) pedir) => FutureProvider<T>((ref) {
  ref.watch(_miId);
  return pedir(ref.watch(cineProvider));
});
final misEntradasProvider = _mio((c) => c.misEntradas());
final entradasProvider = _mio((c) => c.entradas());
final cuentasProvider = _mio((c) => c.cuentas());
final opinionesProvider = _mio((c) => c.opiniones());
final panelProvider = _mio((c) => c.panel());

/// Después de un cambio, lo que se vea de la cartelera se pide de nuevo.
void refrescar(void Function(ProviderOrFamily) invalidar) {
  for (final p in <ProviderOrFamily>[peliculasProvider, salasProvider, funcionesProvider, ocupadasProvider, misEntradasProvider, entradasProvider, cuentasProvider, opinionesProvider, panelProvider]) {
    invalidar(p);
  }
}

/// La cartelera que se está armando: qué película va en cada sala y hora.
class Borrador extends ChangeNotifier {
  final Map<(String, int), int> celdas = {};

  void poner(String hora, int sala, int? pelicula) {
    pelicula == null ? celdas.remove((hora, sala)) : celdas[(hora, sala)] = pelicula;
    notifyListeners();
  }

  void todo(Iterable<Celda> cuales) {
    celdas
      ..clear()
      ..addEntries(cuales.map((c) => MapEntry((c.hora, c.sala), c.pelicula)));
    notifyListeners();
  }

  List<Celda> get lista => [for (final MapEntry(key: (hora, sala), value: p) in celdas.entries) Celda(p, sala, hora)];
}

final borradorProvider = ChangeNotifierProvider<Borrador>((ref) {
  ref.watch(_miId);
  return Borrador();
});

/// El reparto de las películas en cartelera entre las salas. Null si falta alguna de las dos cosas.
final repartoProvider = FutureProvider<Reparto?>((ref) async {
  final peliculas = (await ref.watch(peliculasProvider.future)).where((p) => p.estado == Estado.enCartelera).toList(), salas = await ref.watch(salasProvider.future);
  if (peliculas.isEmpty || salas.isEmpty) return null;
  return Reparto(peliculas, salas, horarios(peliculas.map((p) => p.minutos)));
});
