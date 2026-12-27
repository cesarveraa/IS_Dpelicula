import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';

import 'cine.dart';
import 'modelos.dart';

/// La demo: el mismo cine sin servidor. Atiende las mismas rutas, con las mismas reglas, y guarda todo en el teléfono o el navegador.
class Local extends Conexion {
  Local(super.guardado, this._ejemplos, this._reloj, [Random? azar]) : _azar = azar ?? Random.secure() {
    final antes = guardado.getString(_lugar);
    if (antes != null) _d = jsonDecode(antes) as Json;
    // Cuando pasan los días y ya no quedan funciones, el cine de ejemplo empieza de nuevo.
    if (antes == null || !_lista('funciones').any((f) => _hora(f['inicio']).isAfter(_reloj()))) _sembrar();
  }

  static const _lugar = 'cine', _cuarto = Duration(minutes: 15);

  final String _ejemplos;
  final DateTime Function() _reloj;
  final Random _azar;
  Json _d = {};

  @override
  bool get esDemo => true;

  @override
  final buzon = ValueNotifier(null);

  @override
  ImageProvider imagen(String ruta) => ruta.startsWith('datos/') ? AssetImage(ruta) : MemoryImage(base64Decode(_d['imagenes'][ruta] ?? ''));

  List<Json> _lista(String cual) => (_d[cual] as List).cast<Json>();
  DateTime _hora(String s) => DateTime.parse(s);
  Json? _con(String cual, int id) => _lista(cual).where((x) => x['id'] == id).firstOrNull;
  int _nuevo() => _d['siguiente'] = (_d['siguiente'] as int) + 1;

  Json _poner(String cual, Json fila) {
    final j = {'id': _nuevo(), ...fila};
    (_d[cual] as List).add(j);
    return j;
  }

  // Datos de ejemplo

  void _sembrar() {
    final e = jsonDecode(_ejemplos) as Json, hoy = _reloj();
    DateTime cuando(int dia, String hora) => DateTime(hoy.year, hoy.month, hoy.day + dia, int.parse(hora.substring(0, 2)), int.parse(hora.substring(3)));
    _d = {
      'siguiente': 0,
      for (final t in ['cuentas', 'accesos', 'peliculas', 'salas', 'funciones', 'entradas', 'opiniones']) t: <Json>[],
      'codigos': <String, dynamic>{},
      'imagenes': <String, dynamic>{},
    };
    final cuentas = {
      for (final c in e['cuentas']) c['correo']: _poner('cuentas', {...c as Json, ..._cifrar(e['clave']), 'foto': null, 'verificada': true, 'cambiar_clave': false})['id'],
    };
    final pelis = [
      for (final p in e['peliculas']) _poner('peliculas', {...p as Json, 'afiche': 'datos/imagenes/${p['imagen']}-afiche.jpg', 'fondo': 'datos/imagenes/${p['imagen']}-fondo.jpg'}..remove('imagen')),
    ];
    final salas = [for (final s in e['salas']) _poner('salas', s as Json)];
    final funciones = <(int, String, int), Json>{};
    for (var dia = e['dias'][0] as int; dia <= (e['dias'][1] as int); dia++) {
      (e['horario'] as Json).forEach((hora, fila) {
        for (var s = 0; s < salas.length; s++) {
          funciones[(dia, hora, s)] = _ponerFuncion(pelis[fila[s]], salas[s], cuando(dia, hora));
        }
      });
    }
    for (final [int dia, String hora, int s, String correo, int fila, List asientos] in (e['entradas'] as List).cast<List>()) {
      final f = funciones[(dia, hora, s)]!;
      for (final a in asientos) {
        _poner('entradas', {'funcion': f['id'], 'cuenta': cuentas[correo], 'fila': fila, 'asiento': a, 'precio': f['precio']});
      }
    }
    for (final [int dia, String hora, String correo, int p, int puntos] in (e['opiniones'] as List).cast<List>()) {
      (_d['opiniones'] as List).add({'cuenta': cuentas[correo], 'pelicula': pelis[p]['id'], 'puntos': puntos, 'cuando': cuando(dia, hora).toIso8601String()});
    }
    for (final [int dia, String hora, String correo, bool bien] in (e['accesos'] as List).cast<List>()) {
      (_d['accesos'] as List).add({'correo': correo, 'bien': bien, 'cuando': cuando(dia, hora).toIso8601String(), 'ejemplo': true});
    }
    guardado.remove('sesion');
    guardado.setString(_lugar, jsonEncode(_d));
  }

  /// Borra lo que se hizo en la demo y vuelve a los datos de ejemplo.
  void empezarDeNuevo() {
    buzon.value = null;
    _sembrar();
  }

  Json _ponerFuncion(Json pelicula, Json sala, DateTime inicio) => _poner('funciones', {
    'pelicula': pelicula['id'],
    'sala': sala['id'],
    'inicio': inicio.toIso8601String(),
    'fin': inicio.add(Duration(minutes: pelicula['minutos'])).toIso8601String(),
    'precio': precios[sala['tipo']],
  });

  Json _cifrar(String clave) {
    final sal = '${_azar.nextInt(1 << 30)}';
    return {'sal': sal, 'clave': _huella(sal, clave)};
  }

  String _huella(String sal, String clave) => '${sha256.convert(utf8.encode('$sal:$clave'))}';
  bool _coincide(Json cuenta, String clave) => cuenta['clave'] == _huella(cuenta['sal'], clave);

  // Pedidos

  @override
  Future<dynamic> pedir(String metodo, String ruta, {Json? cuerpo, Uint8List? bytes}) async {
    final antes = metodo == 'GET' ? null : jsonEncode(_d);
    final dynamic r;
    try {
      r = _atender(metodo, ruta.substring(1).split('/'), cuerpo ?? const {}, bytes);
    } on Falla {
      // Lo único que se guarda de un rechazo son los intentos.
      if (antes != null) await guardado.setString(_lugar, jsonEncode(_d));
      rethrow;
    }
    if (antes != null) {
      var cabe = false;
      try {
        cabe = await guardado.setString(_lugar, jsonEncode(_d));
      } catch (_) {
        // El navegador da poco espacio y puede negarse.
      }
      if (!cabe) {
        _d = jsonDecode(antes) as Json;
        throw const Falla('No hay más espacio para guardar en este dispositivo. Prueba con una imagen más liviana.');
      }
    }
    // Una copia: quien pide no puede tocar lo guardado.
    return jsonDecode(jsonEncode(r));
  }

  Json get _quien => _con('cuentas', int.tryParse(sesion ?? '') ?? 0) ?? (throw const Falla('Vuelve a iniciar sesión.', 401));

  Json _persona([List<String> roles = const ['cliente', 'empleado', 'admin']]) {
    final yo = _quien;
    if (yo['cambiar_clave']) throw const Falla('Primero cambia tu contraseña.', 403);
    if (!roles.contains(yo['rol'])) throw const Falla('Tu cuenta no puede hacer eso.', 403);
    return yo;
  }

  void _personal() => _persona(const ['empleado', 'admin']);
  Json _admin() => _persona(const ['admin']);

  dynamic _atender(String metodo, List<String> ruta, Json d, Uint8List? bytes) => switch ((metodo, ruta)) {
    ('POST', ['cuentas']) => _registrar(d),
    ('POST', ['cuentas', 'verificar']) => _verificar(d),
    ('POST', ['cuentas', 'reenviar']) => _reenviar(d),
    ('POST', ['sesiones']) => _entrar(d),
    ('DELETE', ['sesiones']) => null,
    ('POST', ['clave', 'olvidada']) => _olvidada(d),
    ('POST', ['clave', 'nueva']) => _claveNueva(d),
    ('GET', ['cuenta']) => _verCuenta(_quien),
    ('PUT', ['cuenta']) => _verCuenta(_persona()..addAll(_perfil(d))),
    ('PUT', ['cuenta', 'clave']) => _cambiarClave(d),
    ('PUT', ['cuenta', 'foto']) => _verCuenta(_ponerImagen(_persona(), 'foto', bytes!)),
    ('GET', ['peliculas']) => _lista('peliculas'),
    ('POST', ['peliculas']) => _guardarPelicula(d),
    ('PUT', ['peliculas', final id]) => _guardarPelicula(d, id),
    ('PUT', ['peliculas', final id, final cual]) => _imagenDePelicula(id, cual, bytes!),
    ('PUT', ['peliculas', final id, 'opinion', 'mia']) => _opinar(int.parse(id), d['puntos']),
    ('DELETE', ['peliculas', final id]) => _borrar('peliculas', 'pelicula', int.parse(id)),
    ('GET', ['salas']) => [..._lista('salas')]..sort((a, b) => a['nombre'].compareTo(b['nombre'])),
    ('POST', ['salas']) => _guardarSala(d),
    ('PUT', ['salas', final id]) => _guardarSala(d, int.parse(id)),
    ('DELETE', ['salas', final id]) => _borrar('salas', 'sala', int.parse(id)),
    ('GET', ['funciones']) => _funciones(),
    ('GET', ['funciones', final id, 'ocupadas']) => _lista('entradas').where((e) => e['funcion'] == int.parse(id)).toList(),
    ('POST', ['funciones', final id, 'entradas']) => _comprar(int.parse(id), d['butacas']),
    ('PUT', ['cartelera']) => _guardarCartelera(d),
    ('GET', ['entradas', 'mias']) => _misEntradas(),
    ('GET', ['entradas']) => _todasLasEntradas(),
    ('PUT', ['entradas', final id]) => _cambiarEntrada(int.parse(id), d),
    ('DELETE', ['entradas', final id]) => _anular(int.parse(id)),
    ('GET', ['cuentas']) => _cuentas(),
    ('POST', ['empleados']) => _registrarEmpleado(d),
    ('PUT', ['cuentas', final id]) => _cambiarCuenta(int.parse(id), d),
    ('DELETE', ['cuentas', final id]) => _borrarCuenta(int.parse(id)),
    ('GET', ['opiniones']) => _opiniones(),
    ('GET', ['panel']) => _panel(),
    _ => throw ArgumentError('$metodo $ruta'),
  };

  // Cuentas

  Json _verCuenta(Json c) => {
    for (final k in ['id', 'correo', 'rol', 'nombre', 'ci', 'telefono', 'direccion', 'cambiar_clave', 'foto']) k: c[k],
  };
  Json _perfil(Json d) => {
    for (final k in ['nombre', 'telefono', 'direccion']) k: (d[k] as String).trim(),
  };
  String _correo(Json d) => (d['correo'] as String).trim().toLowerCase();
  Json? _deCorreo(String correo) => _lista('cuentas').where((c) => c['correo'] == correo).firstOrNull;
  Json _abrir(Json c) => {'sesion': '${c['id']}', 'cuenta': _verCuenta(c)};

  void _mandarCodigo(Json cuenta, String para) {
    final lugar = '$para ${cuenta['correo']}', anterior = _d['codigos'][lugar], ahora = _reloj();
    // Uno por minuto como mucho.
    if (anterior != null && _hora(anterior['vence']).isAfter(ahora.add(_cuarto - const Duration(minutes: 1)))) return;
    final codigo = '${_azar.nextInt(1000000)}'.padLeft(6, '0');
    _d['codigos'][lugar] = {'codigo': codigo, 'intentos': 0, 'vence': ahora.add(_cuarto).toIso8601String()};
    buzon.value = 'Para ${cuenta['correo']}: tu código es $codigo';
  }

  Json _usarCodigo(Json d, String para) {
    final correo = _correo(d), lugar = '$para $correo', c = _d['codigos'][lugar];
    if (c == null || c['intentos'] >= 5 || !_hora(c['vence']).isAfter(_reloj())) throw const Falla('El código no es correcto o ya venció.', 422);
    c['intentos']++;
    if (c['codigo'] != (d['codigo'] as String).trim()) throw const Falla('El código no es correcto o ya venció.', 422);
    (_d['codigos'] as Json).remove(lugar);
    buzon.value = null;
    return _deCorreo(correo)!..['verificada'] = true;
  }

  void _revisarClave(String clave) {
    if (faltaEnClave(clave) case final falta?) throw Falla(falta, 422);
  }

  Json _registrar(Json d) {
    _revisarClave(d['clave']);
    final correo = _correo(d);
    if (_deCorreo(correo) != null) throw const Falla('Ese correo ya tiene una cuenta. Inicia sesión.', 409);
    final c = _poner('cuentas', {
      'correo': correo,
      ..._cifrar(d['clave']),
      for (final k in ['nombre', 'ci', 'telefono', 'direccion']) k: '',
      'rol': 'cliente',
      'foto': null,
      'verificada': false,
      'cambiar_clave': false,
    });
    _mandarCodigo(c, 'verificar');
    return {'correo': correo};
  }

  Json _verificar(Json d) => _abrir(_usarCodigo(d, 'verificar'));

  void _reenviar(Json d) {
    final c = _deCorreo(_correo(d));
    if (c != null && !c['verificada']) _mandarCodigo(c, 'verificar');
  }

  Json _entrar(Json d) {
    final correo = _correo(d), ahora = _reloj();
    final suyos = _lista('accesos').where((a) => a['correo'] == correo && a['ejemplo'] != true).toList().reversed;
    final fallos = suyos.takeWhile((a) => !a['bien']).where((a) => _hora(a['cuando']).isAfter(ahora.subtract(_cuarto))).toList();
    if (fallos.length >= 3) throw Falla('Demasiados intentos. Espera antes de volver a probar.', 429, _hora(fallos[2]['cuando']).add(_cuarto).difference(ahora));
    final c = _deCorreo(correo), bien = c != null && _coincide(c, d['clave']);
    (_d['accesos'] as List).add({'correo': correo, 'bien': bien, 'cuando': ahora.toIso8601String()});
    if (!bien) throw const Falla('El correo o la contraseña no coinciden.', 403);
    if (!c['verificada']) {
      _mandarCodigo(c, 'verificar');
      throw const Falla('Falta confirmar tu correo. Te mandamos un código.', 409);
    }
    return _abrir(c);
  }

  void _olvidada(Json d) {
    if (_deCorreo(_correo(d)) case final c?) _mandarCodigo(c, 'clave');
  }

  Json _claveNueva(Json d) {
    _revisarClave(d['clave']);
    return _abrir(
      _usarCodigo(d, 'clave')
        ..addAll(_cifrar(d['clave']))
        ..['cambiar_clave'] = false,
    );
  }

  Json _cambiarClave(Json d) {
    final yo = _quien;
    if (!_coincide(yo, d['actual'])) throw const Falla('Esa no es tu contraseña actual.', 403);
    _revisarClave(d['nueva']);
    if (d['nueva'] == d['actual']) throw const Falla('La contraseña nueva es igual a la anterior.', 422);
    return _abrir(
      yo
        ..addAll(_cifrar(d['nueva']))
        ..['cambiar_clave'] = false,
    );
  }

  Json _ponerImagen(Json fila, String campo, Uint8List bytes) {
    final id = 'local-${_nuevo()}';
    (_d['imagenes'] as Json)
      ..remove(fila[campo])
      ..[id] = base64Encode(bytes);
    return fila..[campo] = id;
  }

  List<Json> _cuentas() {
    _admin();
    return [for (final c in _lista('cuentas')) _verCuenta(c)]..sort((a, b) => '${a['nombre']}${a['correo']}'.compareTo('${b['nombre']}${b['correo']}'));
  }

  Json _registrarEmpleado(Json d) {
    _admin();
    final correo = _correo(d);
    if (_deCorreo(correo) != null) throw const Falla('Ese correo ya tiene una cuenta.', 409);
    const letras = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final temporal = List.generate(12, (_) => letras[_azar.nextInt(letras.length)]).join();
    final c = _poner('cuentas', {'correo': correo, ..._cifrar(temporal), 'rol': d['rol'], ..._perfil(d), 'ci': d['ci'], 'foto': null, 'verificada': true, 'cambiar_clave': true});
    buzon.value = 'Para $correo: tu contraseña temporal es $temporal';
    return _verCuenta(c);
  }

  Json _cambiarCuenta(int id, Json d) {
    _admin();
    final c = _con('cuentas', id) ?? (throw const Falla('Esa cuenta ya no existe.', 404));
    if (d['rol'] != 'admin' && !_lista('cuentas').any((o) => o['rol'] == 'admin' && o['id'] != id)) {
      throw const Falla('Es la única cuenta de administración. Primero nombra a otra persona.', 409);
    }
    return _verCuenta(
      c
        ..addAll(_perfil(d))
        ..['rol'] = d['rol'],
    );
  }

  void _borrarCuenta(int id) {
    if (_admin()['id'] == id) throw const Falla('No puedes eliminar tu propia cuenta.', 409);
    if (_lista('entradas').any((e) => e['cuenta'] == id)) throw const Falla('Esa cuenta tiene entradas compradas y no se puede eliminar.', 409);
    final c = _con('cuentas', id);
    if (c == null) return;
    (_d['imagenes'] as Json).remove(c['foto']);
    (_d['cuentas'] as List).remove(c);
    (_d['opiniones'] as List).removeWhere((o) => o['cuenta'] == id);
  }

  // Películas y salas

  Json _guardarPelicula(Json d, [String? id]) {
    _personal();
    if (id == null) return _poner('peliculas', {...d, 'afiche': null, 'fondo': null});
    return (_con('peliculas', int.parse(id)) ?? (throw const Falla('Esa película ya no existe.', 404)))..addAll(d);
  }

  Json _imagenDePelicula(String id, String cual, Uint8List bytes) {
    _personal();
    return _ponerImagen(_con('peliculas', int.parse(id)) ?? (throw const Falla('Eso ya no existe.', 404)), cual, bytes);
  }

  void _borrar(String cual, String campo, int id) {
    cual == 'salas' ? _admin() : _personal();
    final fila = _con(cual, id) ?? (throw Falla(cual == 'salas' ? 'Esa sala ya no existe.' : 'Esa película ya no existe.', 404));
    final suyas = {for (final f in _lista('funciones').where((f) => f[campo] == id)) f['id']};
    if (_lista('entradas').any((e) => suyas.contains(e['funcion']))) {
      throw Falla(cual == 'salas' ? 'Esa sala tiene entradas vendidas y no se puede eliminar.' : 'Esa película ya vendió entradas. Cámbiala a «ya no disponible».', 409);
    }
    (_d['funciones'] as List).removeWhere((f) => suyas.contains(f['id']));
    (_d[cual] as List).remove(fila);
    if (cual == 'peliculas') {
      (_d['opiniones'] as List).removeWhere((o) => o['pelicula'] == id);
      (_d['imagenes'] as Json)
        ..remove(fila['afiche'])
        ..remove(fila['fondo']);
    }
  }

  Json _guardarSala(Json d, [int? id]) {
    _admin();
    final s = id == null ? null : _con('salas', id) ?? (throw const Falla('Esa sala ya no existe.', 404));
    if (_lista('salas').any((o) => o['nombre'] == d['nombre'] && o['id'] != id)) throw const Falla('Ya hay una sala con ese nombre.', 409);
    if (s == null) return _poner('salas', d);
    final ahora = _reloj(), vivas = {for (final f in _lista('funciones').where((f) => f['sala'] == id && _hora(f['fin']).isAfter(ahora))) f['id']};
    if (_lista('entradas').any((e) => vivas.contains(e['funcion']) && (e['fila'] > d['filas'] || e['asiento'] > d['columnas']))) {
      throw const Falla('Hay entradas vendidas para butacas que quedarían fuera de la sala.', 409);
    }
    return s..addAll(d);
  }

  // Funciones y entradas

  List<Json> _funciones() {
    final ahora = _reloj(), vendidas = <int, int>{};
    for (final e in _lista('entradas')) {
      vendidas.update(e['funcion'], (n) => n + 1, ifAbsent: () => 1);
    }
    final salas = {for (final s in _lista('salas')) s['id']: s};
    return [
      for (final f in _lista('funciones').where((f) => _hora(f['inicio']).isAfter(ahora)))
        {...f, 'tipo': salas[f['sala']]!['tipo'], 'libres': salas[f['sala']]!['filas'] * salas[f['sala']]!['columnas'] - (vendidas[f['id']] ?? 0)},
    ]..sort((a, b) {
      final d = (a['inicio'] as String).compareTo(b['inicio']);
      return d != 0 ? d : (salas[a['sala']]!['nombre'] as String).compareTo(salas[b['sala']]!['nombre']);
    });
  }

  Json _guardarCartelera(Json d) {
    _admin();
    final ahora = _reloj(), desde = DateTime.parse(d['desde']), dias = d['dias'] as int, celdas = (d['celdas'] as List).cast<Json>();
    if (desde.isBefore(DateTime(ahora.year, ahora.month, ahora.day))) throw const Falla('La cartelera no puede empezar en una fecha pasada.', 422);
    if (celdas.isEmpty) throw const Falla('Pon por lo menos una película en la cartelera.', 422);
    for (final x in celdas) {
      final p = _con('peliculas', x['pelicula']);
      if (p == null || _con('salas', x['sala']) == null) throw const Falla('Una película o una sala ya no existe. Vuelve a cargar la página.', 409);
      if (p['estado'] != Estado.enCartelera.valor) throw Falla('«${p['titulo']}» no está en cartelera.', 409);
    }
    (DateTime, DateTime) tramo(Json x, int dia) {
      final [h, m] = (x['hora'] as String).split(':').map(int.parse).toList();
      final inicio = DateTime(desde.year, desde.month, desde.day + dia, h, m);
      return (inicio, inicio.add(Duration(minutes: _con('peliculas', x['pelicula'])!['minutos'])));
    }

    for (final s in _lista('salas')) {
      final suyas = [
        for (final x in celdas)
          if (x['sala'] == s['id']) tramo(x, 0),
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      for (var k = 1; k < suyas.length; k++) {
        if (suyas[k].$1.isBefore(suyas[k - 1].$2)) throw Falla('En ${s['nombre']} hay dos funciones que se cruzan.', 409);
      }
      if (suyas.isNotEmpty && suyas.last.$2.isAfter(suyas.first.$1.add(const Duration(days: 1)))) throw Falla('En ${s['nombre']} hay dos funciones que se cruzan.', 409);
    }

    final hasta = DateTime(desde.year, desde.month, desde.day + dias), vendidas = {for (final e in _lista('entradas')) e['funcion']};
    (_d['funciones'] as List).removeWhere((f) {
      final i = _hora(f['inicio']);
      return !i.isBefore(desde) && i.isBefore(hasta) && i.isAfter(ahora) && !vendidas.contains(f['id']);
    });
    var creadas = 0, saltadas = 0;
    for (var dia = 0; dia < dias; dia++) {
      for (final x in celdas) {
        final (inicio, fin) = tramo(x, dia);
        if (!inicio.isAfter(ahora)) continue;
        if (_lista('funciones').any((f) => f['sala'] == x['sala'] && _hora(f['inicio']).isBefore(fin) && _hora(f['fin']).isAfter(inicio))) {
          saltadas++;
        } else {
          _ponerFuncion(_con('peliculas', x['pelicula'])!, _con('salas', x['sala'])!, inicio);
          creadas++;
        }
      }
    }
    return {'creadas': creadas, 'saltadas': saltadas};
  }

  bool _ocupada(int funcion, int fila, int asiento, [int? menos]) => _lista('entradas').any((e) => e['funcion'] == funcion && e['fila'] == fila && e['asiento'] == asiento && e['id'] != menos);

  void _existe(Json sala, int fila, int asiento) {
    if (fila < 1 || asiento < 1 || fila > sala['filas'] || asiento > sala['columnas']) throw const Falla('Esa butaca no existe en la sala.', 422);
  }

  void _comprar(int funcion, List butacas) {
    final yo = _persona(), f = _con('funciones', funcion) ?? (throw const Falla('Esa función ya no está en la cartelera.', 404));
    if (!_hora(f['inicio']).isAfter(_reloj())) throw const Falla('Esa función ya empezó.', 409);
    final pedidas = {for (final b in butacas) (b['fila'] as int, b['asiento'] as int)};
    for (final (fila, asiento) in pedidas) {
      _existe(_con('salas', f['sala'])!, fila, asiento);
      if (_ocupada(funcion, fila, asiento)) throw const Falla('Alguien acaba de comprar una de esas butacas. Elige otra.', 409);
    }
    for (final (fila, asiento) in pedidas) {
      _poner('entradas', {'funcion': funcion, 'cuenta': yo['id'], 'fila': fila, 'asiento': asiento, 'precio': f['precio']});
    }
  }

  List<Json> _verEntradas(Iterable<Json> cuales) {
    final f = {for (final x in _lista('funciones')) x['id']: x}, p = {for (final x in _lista('peliculas')) x['id']: x}, s = {for (final x in _lista('salas')) x['id']: x};
    return [
      for (final e in cuales)
        {
          ...e,
          'inicio': f[e['funcion']]!['inicio'],
          'fin': f[e['funcion']]!['fin'],
          'sala': s[f[e['funcion']]!['sala']]!['nombre'],
          'pelicula': f[e['funcion']]!['pelicula'],
          'titulo': p[f[e['funcion']]!['pelicula']]!['titulo'],
        },
    ]..sort((a, b) {
      for (final d in [b['inicio'].compareTo(a['inicio']), a['sala'].compareTo(b['sala']), a['fila'] - b['fila'], a['asiento'] - b['asiento']]) {
        if (d != 0) return d;
      }
      return 0;
    });
  }

  List<Json> _misEntradas() {
    final yo = _persona()['id'], ahora = _reloj();
    final puntos = {for (final o in _lista('opiniones').where((o) => o['cuenta'] == yo)) o['pelicula']: o['puntos']};
    return [
      for (final e in _verEntradas(_lista('entradas').where((e) => e['cuenta'] == yo))) {...e, 'vista': !_hora(e['fin']).isAfter(ahora), 'puntos': puntos[e['pelicula']]},
    ];
  }

  List<Json> _todasLasEntradas() {
    _personal();
    final c = {for (final x in _lista('cuentas')) x['id']: Cuenta.deJson(x).visible};
    return [
      for (final e in _verEntradas(_lista('entradas'))) {...e, 'cliente': c[e['cuenta']]},
    ];
  }

  void _cambiarEntrada(int id, Json d) {
    _personal();
    final e = _con('entradas', id) ?? (throw const Falla('Esa entrada ya no existe.', 404));
    _existe(_con('salas', _con('funciones', e['funcion'])!['sala'])!, d['fila'], d['asiento']);
    if (_ocupada(e['funcion'], d['fila'], d['asiento'], id)) throw const Falla('Esa butaca ya está vendida.', 409);
    e.addAll(d);
  }

  void _anular(int id) {
    _personal();
    (_d['entradas'] as List).removeWhere((e) => e['id'] == id);
  }

  // Opiniones y panel

  void _opinar(int pelicula, int puntos) {
    final yo = _persona()['id'], ahora = _reloj();
    final vistas = {for (final f in _lista('funciones').where((f) => f['pelicula'] == pelicula && !_hora(f['fin']).isAfter(ahora))) f['id']};
    if (!_lista('entradas').any((e) => e['cuenta'] == yo && vistas.contains(e['funcion']))) throw const Falla('Puedes calificar una película después de verla en el cine.', 403);
    (_d['opiniones'] as List)
      ..removeWhere((o) => o['cuenta'] == yo && o['pelicula'] == pelicula)
      ..add({'cuenta': yo, 'pelicula': pelicula, 'puntos': puntos, 'cuando': ahora.toIso8601String()});
  }

  List<Json> _opiniones() {
    _admin();
    return [
      for (final o in _lista('opiniones')) {...o, 'titulo': _con('peliculas', o['pelicula'])!['titulo']}..remove('cuenta'),
    ]..sort((a, b) => b['cuando'].compareTo(a['cuando']));
  }

  Json _panel() {
    _admin();
    final hoy = _reloj(), desde = DateTime(hoy.year, hoy.month, hoy.day - 13);
    final accesos = _lista('accesos').where((a) => !_hora(a['cuando']).isBefore(desde)).toList();
    Map<T, int> contar<T>(Iterable<T> que) {
      final r = <T, int>{};
      for (final x in que) {
        r.update(x, (n) => n + 1, ifAbsent: () => 1);
      }
      return r;
    }

    List<Json> mayores(Map<String, int> m, int tope) => [
      for (final e in (m.entries.toList()..sort((a, b) => a.value != b.value ? b.value - a.value : a.key.compareTo(b.key))).take(tope)) {'nombre': e.key, 'n': e.value},
    ];
    final dias = contar(accesos.map((a) => (a['cuando'] as String).substring(0, 10))), horas = contar(accesos.map((a) => _hora(a['cuando']).hour));
    final f = {for (final x in _lista('funciones')) x['id']: x['pelicula']}, titulos = {for (final p in _lista('peliculas')) p['id']: p['titulo'] as String};
    final generos = contar([for (final p in _lista('peliculas')) ...(p['generos'] as List).cast<String>()]);
    return {
      'bien': accesos.where((a) => a['bien']).length,
      'mal': accesos.where((a) => !a['bien']).length,
      'por_persona': mayores(contar(accesos.map((a) => a['correo'] as String)), 20),
      'por_dia': [
        for (var k = 0; k < 14; k++) {'dia': soloDia(DateTime(desde.year, desde.month, desde.day + k)), 'n': dias[soloDia(DateTime(desde.year, desde.month, desde.day + k))] ?? 0},
      ],
      'por_hora': [
        for (final h in horas.keys.toList()..sort()) {'hora': h, 'n': horas[h]},
      ],
      'ventas': mayores(contar(_lista('entradas').map((e) => titulos[f[e['funcion']]]!)), 10),
      'generos': [
        for (final g in mayores(generos, 100))
          {...g, 'promedio': (_lista('peliculas').where((p) => p['generos'].contains(g['nombre'])).fold<num>(0, (s, p) => s + p['calificacion']) / g['n'] * 10).round() / 10},
      ],
    };
  }
}
