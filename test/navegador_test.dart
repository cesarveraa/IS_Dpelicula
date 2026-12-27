// La demo dentro de un navegador, donde los números y el guardado son otros: flutter test --platform chrome test/navegador_test.dart
@TestOn('browser')
library;

import 'dart:convert';

import 'package:dpelicula/cine.dart';
import 'package:dpelicula/local.dart';
import 'package:dpelicula/reparto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Un cine chico: las pruebas en el navegador no pueden leer los archivos de la app.
final _ejemplos = jsonEncode({
  'clave': 'Cine*2024',
  'cuentas': [
    {'correo': 'admin@example.com', 'rol': 'admin', 'nombre': 'Marta', 'ci': '1', 'telefono': '', 'direccion': ''},
  ],
  'peliculas': [
    for (final (i, taquilla) in [1500000, 2500000, 2000000, 450000, 700000, 4000000].indexed)
      {
        'titulo': 'P$i',
        'imagen': 'p$i',
        'resumen': 'x',
        'calificacion': 8.1,
        'estado': 'en cartelera',
        'generos': ['Drama'],
        'directores': ['A'],
        'actores': ['B'],
        'minutos': 95,
        'taquilla': taquilla,
      },
  ],
  'salas': [
    for (final (i, (tipo, filas, columnas)) in [('2D', 8, 10), ('2D', 10, 12), ('3D', 9, 12), ('VIP', 5, 8)].indexed) {'nombre': 'Sala ${i + 1}', 'tipo': tipo, 'filas': filas, 'columnas': columnas},
  ],
  'dias': [-1, 2],
  'horario': {
    '18:00': [0, 1, 2, 3],
  },
  'entradas': [
    [
      -1,
      '18:00',
      0,
      'admin@example.com',
      1,
      [1, 2],
    ],
  ],
  'opiniones': [
    [0, '00:00', 'admin@example.com', 0, 4],
  ],
  'accesos': [
    [-1, '10:00', 'admin@example.com', true],
  ],
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('la demo arranca, vende y arma la cartelera', () async {
    SharedPreferences.setMockInitialValues({});
    final c = Cine(Local(await SharedPreferences.getInstance(), _ejemplos, DateTime.now));
    await c.registrar('a@example.com', 'Butaca*7');
    await c.confirmar('a@example.com', RegExp(r'\d{6}$').stringMatch(c.conexion.buzon.value!)!);
    final f = (await c.funciones()).last;
    await c.comprar(f.id, const [(fila: 1, asiento: 1)]);
    expect((await c.misEntradas()).single.butaca, (fila: 1, asiento: 1));
    await c.entrar('admin@example.com', 'Cine*2024');
    final pelis = await c.peliculas(), r = Reparto(pelis, await c.salas(), horarios(pelis.map((p) => p.minutos)));
    expect((r.publicoDe(r.inicial), r.publicoDe(r.mejor), r.celdas.length), (1176, 1580, 24));
    final manana = DateTime.now().add(const Duration(days: 1));
    expect((await c.guardarCartelera(manana, 1, r.celdas)).creadas, 24);
    final panel = await c.panel();
    expect((panel.porDia.length, panel.ventas.length, panel.promedios.single.n), (14, 2, 8.1));
  });
}
