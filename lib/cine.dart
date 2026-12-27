import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'modelos.dart';

/// Por dónde van los pedidos: al servidor o, en la demo, a los datos guardados en el mismo teléfono.
abstract class Conexion {
  Conexion(this.guardado);

  final SharedPreferences guardado;

  String? get sesion => guardado.getString('sesion');
  Future<void> recordar(String? sesion) => sesion == null ? guardado.remove('sesion') : guardado.setString('sesion', sesion);

  bool get esDemo;

  /// Los correos que habría recibido la persona. Solo en la demo.
  ValueNotifier<String?> get buzon;
  Future<dynamic> pedir(String metodo, String ruta, {Json? cuerpo, Uint8List? bytes});
  ImageProvider imagen(String ruta);
}

/// Todo lo que se puede hacer en el cine.
class Cine {
  Cine(this.conexion);

  final Conexion conexion;

  /// Avisa cuando el servidor ya no reconoce la sesión.
  void Function()? alCerrarse;

  Future<dynamic> _pedir(String metodo, String ruta, [Json? cuerpo, Uint8List? bytes]) async {
    try {
      return await conexion.pedir(metodo, ruta, cuerpo: cuerpo, bytes: bytes);
    } on Falla catch (e) {
      if (e.estado == 401 && conexion.sesion != null) {
        await conexion.recordar(null);
        alCerrarse?.call();
      }
      rethrow;
    }
  }

  Future<List<T>> _lista<T>(String ruta, T Function(Json) leer) async => [for (final j in await _pedir('GET', ruta) as List) leer(j as Json)];

  // Cuenta

  Future<Cuenta> _abierta(dynamic j) async {
    await conexion.recordar(j['sesion'] as String);
    return Cuenta.deJson(j['cuenta']);
  }

  /// La cuenta con la que se entró la última vez.
  Future<Cuenta?> abrir() async {
    if (conexion.sesion == null) return null;
    try {
      return Cuenta.deJson(await _pedir('GET', '/cuenta'));
    } on Falla catch (e) {
      if (e.estado == 401) return null;
      rethrow;
    }
  }

  Future<void> registrar(String correo, String clave) => _pedir('POST', '/cuentas', {'correo': correo, 'clave': clave});
  Future<Cuenta> confirmar(String correo, String codigo) async => _abierta(await _pedir('POST', '/cuentas/verificar', {'correo': correo, 'codigo': codigo}));
  Future<void> reenviar(String correo) => _pedir('POST', '/cuentas/reenviar', {'correo': correo});
  Future<Cuenta> entrar(String correo, String clave) async => _abierta(await _pedir('POST', '/sesiones', {'correo': correo, 'clave': clave}));
  Future<void> olvidada(String correo) => _pedir('POST', '/clave/olvidada', {'correo': correo});
  Future<Cuenta> claveNueva(String correo, String codigo, String clave) async => _abierta(await _pedir('POST', '/clave/nueva', {'correo': correo, 'codigo': codigo, 'clave': clave}));
  Future<Cuenta> cambiarClave(String actual, String nueva) async => _abierta(await _pedir('PUT', '/cuenta/clave', {'actual': actual, 'nueva': nueva}));

  Future<void> salir() async {
    try {
      await _pedir('DELETE', '/sesiones');
    } on Falla {
      // Sin conexión, la sesión queda en el servidor hasta que vence.
    }
    await conexion.recordar(null);
  }

  Future<Cuenta> cambiarPerfil(String nombre, String telefono, String direccion) async =>
      Cuenta.deJson(await _pedir('PUT', '/cuenta', {'nombre': nombre, 'telefono': telefono, 'direccion': direccion}));
  Future<Cuenta> ponerFoto(Uint8List bytes) async => Cuenta.deJson(await _pedir('PUT', '/cuenta/foto', null, bytes));

  // Cartelera y entradas

  Future<List<Pelicula>> peliculas() => _lista('/peliculas', Pelicula.deJson);
  Future<List<Sala>> salas() => _lista('/salas', Sala.deJson);
  Future<List<Funcion>> funciones() => _lista('/funciones', Funcion.deJson);
  Future<Set<Butaca>> ocupadas(int funcion) async => {...await _lista('/funciones/$funcion/ocupadas', (j) => (fila: j['fila'] as int, asiento: j['asiento'] as int))};
  Future<void> comprar(int funcion, Iterable<Butaca> butacas) => _pedir('POST', '/funciones/$funcion/entradas', {
    'butacas': [
      for (final b in butacas) {'fila': b.fila, 'asiento': b.asiento},
    ],
  });
  Future<List<Entrada>> misEntradas() => _lista('/entradas/mias', Entrada.deJson);
  Future<void> opinar(int pelicula, int puntos) => _pedir('PUT', '/peliculas/$pelicula/opinion/mia', {'puntos': puntos});

  // Personal

  Future<Pelicula> guardarPelicula(Pelicula p, {Uint8List? afiche, Uint8List? fondo}) async {
    var j = await (p.id == 0 ? _pedir('POST', '/peliculas', p.aJson()) : _pedir('PUT', '/peliculas/${p.id}', p.aJson()));
    for (final (cual, bytes) in [('afiche', afiche), ('fondo', fondo)]) {
      if (bytes != null) j = await _pedir('PUT', '/peliculas/${j['id']}/$cual', null, bytes);
    }
    return Pelicula.deJson(j);
  }

  Future<void> borrarPelicula(int id) => _pedir('DELETE', '/peliculas/$id');
  Future<List<Entrada>> entradas() => _lista('/entradas', Entrada.deJson);
  Future<void> cambiarEntrada(int id, Butaca b, double precio) => _pedir('PUT', '/entradas/$id', {'fila': b.fila, 'asiento': b.asiento, 'precio': precio});
  Future<void> anularEntrada(int id) => _pedir('DELETE', '/entradas/$id');

  // Administración

  Future<List<Cuenta>> cuentas() => _lista('/cuentas', Cuenta.deJson);
  Future<void> registrarEmpleado({required String correo, required String nombre, required String ci, required String telefono, required String direccion, required Rol rol}) =>
      _pedir('POST', '/empleados', {'correo': correo, 'nombre': nombre, 'ci': ci, 'telefono': telefono, 'direccion': direccion, 'rol': rol.name});
  Future<void> cambiarCuenta(int id, {required String nombre, required String telefono, required String direccion, required Rol rol}) =>
      _pedir('PUT', '/cuentas/$id', {'nombre': nombre, 'telefono': telefono, 'direccion': direccion, 'rol': rol.name});
  Future<void> borrarCuenta(int id) => _pedir('DELETE', '/cuentas/$id');
  Future<void> guardarSala(Sala s) => s.id == 0 ? _pedir('POST', '/salas', s.aJson()) : _pedir('PUT', '/salas/${s.id}', s.aJson());
  Future<void> borrarSala(int id) => _pedir('DELETE', '/salas/$id');

  /// Repite [celdas] durante [dias] días. Las funciones que ya vendieron se quedan, y lo que se cruza con ellas se salta.
  Future<({int creadas, int saltadas})> guardarCartelera(DateTime desde, int dias, List<Celda> celdas) async {
    final j = await _pedir('PUT', '/cartelera', {
      'desde': soloDia(desde),
      'dias': dias,
      'celdas': [for (final c in celdas) c.aJson()],
    });
    return (creadas: j['creadas'] as int, saltadas: j['saltadas'] as int);
  }

  Future<List<Opinion>> opiniones() => _lista('/opiniones', Opinion.deJson);
  Future<Panel> panel() async => Panel.deJson(await _pedir('GET', '/panel'));
}

String soloDia(DateTime d) => d.toIso8601String().substring(0, 10);
