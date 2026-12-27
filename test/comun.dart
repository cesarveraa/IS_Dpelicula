import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dpelicula/cine.dart';
import 'package:dpelicula/local.dart';
import 'package:dpelicula/modelos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const clave = 'Butaca*7', claveEjemplo = 'Cine*2024';
final ejemplos = File('datos/ejemplos.json').readAsStringSync();
final datos = jsonDecode(ejemplos) as Json;

/// Un reloj que se mueve a mano.
class Reloj {
  DateTime ahora = DateTime(2026, 3, 2, 9);
  DateTime call() => ahora;
}

Future<Cine> demo(Reloj reloj, {bool limpio = true}) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (limpio) SharedPreferences.setMockInitialValues({});
  return Cine(Local(await SharedPreferences.getInstance(), ejemplos, reloj.call, Random(7)));
}

String codigo(Cine c) => RegExp(r'\d{6}$').stringMatch(c.conexion.buzon.value!)!;
Matcher falla(int estado) => throwsA(isA<Falla>().having((f) => f.estado, 'estado', estado));
Pelicula peli(int id, int taquilla, {int minutos = 90}) => Pelicula(
  id: id,
  titulo: 'Película $id',
  resumen: 'x',
  calificacion: 7,
  estado: Estado.enCartelera,
  generos: const ['Drama'],
  directores: const ['A'],
  actores: const ['B'],
  minutos: minutos,
  taquilla: taquilla,
);
