import 'dart:convert';
import 'dart:typed_data';

import 'package:dpelicula/cine.dart';
import 'package:dpelicula/modelos.dart';
import 'package:flutter_test/flutter_test.dart';

import 'comun.dart';

final punto = Uint8List.fromList(base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=='));

/// Lo que el cine de ejemplo tiene que cumplir, con el servidor o en la demo.
Future<void> recorrido(Cine c, Future<String> Function(String correo) leerCodigo) async {
  final marca = DateTime.now().microsecondsSinceEpoch, ana = 'ana@example.com';

  // Lo público.
  final pelis = await c.peliculas(), salas = await c.salas();
  var funciones = await c.funciones();
  expect(pelis.length, 8);
  expect(salas.map((s) => s.nombre), ['Sala 1', 'Sala 2', 'Sala 3', 'Sala 4']);
  expect(funciones.length, greaterThan(6 * 24));
  expect([for (final f in funciones) f.inicio], [for (final f in funciones) f.inicio]..sort());
  await expectLater(c.misEntradas(), falla(401));

  // Registrarse, confirmar y comprar.
  final correo = 'nueva$marca@example.com';
  await expectLater(c.registrar(correo, 'floja'), falla(422));
  await c.registrar(correo, clave);
  await expectLater(c.registrar(correo, clave), falla(409));
  await expectLater(c.entrar(correo, clave), falla(409));
  final yo = await c.confirmar(correo, await leerCodigo(correo));
  expect((yo.rol, yo.nombre, yo.cambiarClave), (Rol.cliente, '', false));
  expect((await c.cambiarPerfil(' Nora ', '777', '')).nombre, 'Nora');
  expect((await c.ponerFoto(punto)).foto, isNotNull);
  await expectLater(c.panel(), falla(403));
  await expectLater(c.entradas(), falla(403));

  final f = funciones.last, sala = salas.firstWhere((s) => s.id == f.sala);
  final libres = f.libres;
  await c.comprar(f.id, const [(fila: 1, asiento: 1), (fila: 1, asiento: 2)]);
  await expectLater(c.comprar(f.id, const [(fila: 2, asiento: 1), (fila: 1, asiento: 2)]), falla(409));
  await expectLater(c.comprar(f.id, [(fila: sala.filas + 1, asiento: 1)]), falla(422));
  await expectLater(c.comprar(0, const [(fila: 1, asiento: 1)]), falla(404));
  expect(await c.ocupadas(f.id), {(fila: 1, asiento: 1), (fila: 1, asiento: 2)});
  funciones = await c.funciones();
  expect(funciones.firstWhere((x) => x.id == f.id).libres, libres - 2);
  final mias = await c.misEntradas();
  expect(mias.length, 2);
  expect((mias.first.precio, mias.first.sala, mias.first.vista, mias.first.puntos), (precios[sala.tipo], sala.nombre, false, null));
  await expectLater(c.opinar(f.pelicula, 5), falla(403));
  final nueva = await c.cambiarClave(clave, 'Otra*1234');
  expect(nueva.id, yo.id);
  await c.salir();
  expect(await c.abrir(), isNull);
  await expectLater(c.entrar(correo, clave), falla(403));

  // Ana ya vio películas y puede calificarlas.
  await c.entrar(ana, claveEjemplo);
  final vista = (await c.misEntradas()).firstWhere((e) => e.vista), puntos = vista.puntos == 3 ? 2 : 3;
  await c.opinar(vista.pelicula, puntos);
  expect((await c.misEntradas()).firstWhere((e) => e.pelicula == vista.pelicula).puntos, puntos);

  // La administración.
  final jefa = await c.entrar('admin@example.com', claveEjemplo);
  expect((await c.abrir())!.id, jefa.id);
  final panel = await c.panel();
  expect(panel.porDia.length, 14);
  expect(panel.bien + panel.mal, panel.porDia.fold(0, (s, d) => s + d.n));
  expect((await c.opiniones()).any((o) => o.pelicula == vista.pelicula && o.puntos == puntos), true);

  final p = await c.guardarPelicula(peli(0, 5000), afiche: punto);
  expect((p.id > 0, p.afiche != null, p.fondo), (true, true, null));
  await c.guardarSala(Sala(nombre: 'Prueba $marca', tipo: 'VIP', filas: 2, columnas: 3));
  await expectLater(c.guardarSala(Sala(nombre: 'Prueba $marca', tipo: '2D', filas: 2, columnas: 3)), falla(409));
  final s = (await c.salas()).firstWhere((s) => s.nombre == 'Prueba $marca');
  final dia = funciones.last.inicio.add(const Duration(days: 20)), desde = DateTime(dia.year, dia.month, dia.day);
  await expectLater(c.guardarCartelera(desde, 1, [Celda(p.id, s.id, '10:00'), Celda(p.id, s.id, '11:00')]), falla(409));
  expect(await c.guardarCartelera(desde, 2, [Celda(p.id, s.id, '10:00'), Celda(p.id, s.id, '12:00')]), (creadas: 4, saltadas: 0));
  final g = (await c.funciones()).firstWhere((x) => x.pelicula == p.id);
  expect((g.inicio, g.fin, g.precio, g.libres), (desde.add(const Duration(hours: 10)), desde.add(const Duration(hours: 11, minutes: 30)), 60, 6));
  await c.comprar(g.id, const [(fila: 1, asiento: 1)]);
  expect(await c.guardarCartelera(desde, 2, [Celda(p.id, s.id, '11:00')]), (creadas: 1, saltadas: 1));
  await expectLater(c.borrarPelicula(p.id), falla(409));
  await expectLater(c.borrarSala(s.id), falla(409));
  final e = (await c.entradas()).firstWhere((e) => e.funcion == g.id);
  expect(e.cliente, jefa.nombre);
  await c.cambiarEntrada(e.id, (fila: 2, asiento: 3), 10.5);
  expect((await c.misEntradas()).firstWhere((x) => x.id == e.id).precio, 10.5);
  await expectLater(c.cambiarEntrada(e.id, (fila: 3, asiento: 3), 10), falla(422));
  await c.anularEntrada(e.id);
  await c.borrarPelicula(p.id);
  await c.borrarSala(s.id);
  expect((await c.funciones()).length, funciones.length);

  // Un empleado nuevo cambia su clave al entrar.
  final empleado = 'personal$marca@example.com';
  await c.registrarEmpleado(correo: empleado, nombre: 'Pepe', ci: '123456 LP', telefono: '', direccion: '', rol: Rol.empleado);
  final cuentas = await c.cuentas(), el = cuentas.firstWhere((x) => x.correo == empleado);
  expect(el.cambiarClave, true);
  await expectLater(c.borrarCuenta(jefa.id), falla(409));
  await expectLater(c.borrarCuenta(cuentas.firstWhere((x) => x.correo == correo).id), falla(409));
  await c.cambiarCuenta(el.id, nombre: 'Pepe Luna', telefono: '1', direccion: 'x', rol: Rol.admin);
  expect((await c.cuentas()).firstWhere((x) => x.id == el.id).rol, Rol.admin);
  await c.borrarCuenta(el.id);
  await expectLater(c.cambiarCuenta(el.id, nombre: 'Pepe', telefono: '', direccion: '', rol: Rol.cliente), falla(404));

  // Se deja como estaba.
  for (final e in (await c.entradas()).where((e) => e.funcion == f.id && e.cliente == 'Nora')) {
    await c.anularEntrada(e.id);
  }
  await c.borrarCuenta(cuentas.firstWhere((x) => x.correo == correo).id);
  await c.salir();

  // La clave olvidada y los tres intentos.
  final otro = 'otro$marca@example.com';
  await c.registrar(otro, clave);
  await leerCodigo(otro);
  await c.olvidada(otro);
  await c.claveNueva(otro, await leerCodigo(otro), 'Nueva*123');
  await c.salir();
  for (var i = 0; i < 3; i++) {
    await expectLater(c.entrar(otro, clave), falla(403));
  }
  await expectLater(c.entrar(otro, 'Nueva*123'), throwsA(isA<Falla>().having((f) => f.espera!.inMinutes, 'espera', inInclusiveRange(14, 15))));
}
