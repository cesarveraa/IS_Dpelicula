import 'dart:math';

import 'package:dpelicula/modelos.dart';
import 'package:dpelicula/reparto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'comun.dart';

/// El mejor total posible, probando todos los repartos.
int fuerzaBruta(List<int> oferta, List<List<int>> valor, [int j = 0]) {
  if (j == valor.first.length) return 0;
  var mejor = -1;
  for (var i = 0; i < oferta.length; i++) {
    if (oferta[i] == 0) continue;
    oferta[i]--;
    mejor = max(mejor, valor[i][j] + fuerzaBruta(oferta, valor, j + 1));
    oferta[i]++;
  }
  return mejor;
}

int valorDe(List<List<int>> x, List<List<int>> v) => [
  for (var i = 0; i < x.length; i++)
    for (var j = 0; j < x[i].length; j++) x[i][j] * v[i][j],
].fold(0, (a, b) => a + b);

void main() {
  test('repartir da lo justo, con uno por lo menos', () {
    expect(repartir([4000, 2500, 2000, 1500, 700, 450], 24), [8, 5, 4, 3, 2, 2]);
    expect(repartir([0, 0, 0], 7), [3, 2, 2]);
    expect(repartir([1000000, 1], 4), [3, 1]);
    expect(repartir([5, 9, 1], 2), [1, 1, 0]);
    final azar = Random(1);
    for (var k = 0; k < 300; k++) {
      final pesos = List.generate(1 + azar.nextInt(8), (_) => azar.nextInt(1000)), total = azar.nextInt(40), r = repartir(pesos, total);
      expect(r.fold(0, (a, b) => a + b), total);
      if (total >= pesos.length) expect(r.every((n) => n >= 1), true);
    }
  });

  test('la esquina noroeste del ejemplo de clase', () {
    final (:cantidades, :base) = esquinaNoroeste([300, 400, 500], [250, 350, 400, 200]);
    expect(cantidades, [
      [250, 50, 0, 0],
      [0, 300, 100, 0],
      [0, 0, 300, 200],
    ]);
    expect(base.length, 6);
    // Cuando una fila y una columna se agotan a la vez, la base conserva su tamaño.
    expect(esquinaNoroeste([2, 2], [2, 2]).base.length, 3);
  });

  test('la mejor solución es la misma que probando todas', () {
    final azar = Random(5);
    var mejoras = 0;
    for (var k = 0; k < 250; k++) {
      final m = 1 + azar.nextInt(4), n = m + azar.nextInt(8 - m);
      final oferta = repartir(List.generate(m, (_) => 1 + azar.nextInt(9)), n);
      // Pocos valores distintos: así salen muchos empates.
      final valor = List.generate(m, (_) => List.generate(n, (_) => azar.nextInt(k.isEven ? 4 : 100)));
      final inicial = esquinaNoroeste(oferta, List.filled(n, 1));
      final (x, pasos) = mejorar(inicial, valor);
      expect(valorDe(x, valor), fuerzaBruta([...oferta], valor), reason: '$oferta $valor');
      expect([for (final f in x) f.fold(0, (a, b) => a + b)], oferta);
      expect([for (var j = 0; j < n; j++) x.fold(0, (s, f) => s + f[j])], List.filled(n, 1));
      expect(x.expand((f) => f).every((c) => c >= 0), true);
      mejoras += pasos;
    }
    expect(mejoras, greaterThan(100));
  });

  test('con cantidades mayores que uno', () {
    // Costos 3 1 7 4 / 2 6 5 9 / 8 3 3 2: el mínimo conocido es 2850.
    final costos = [
      [3, 1, 7, 4],
      [2, 6, 5, 9],
      [8, 3, 3, 2],
    ];
    final (x, _) = mejorar(esquinaNoroeste([300, 400, 500], [250, 350, 400, 200]), [
      for (final f in costos) [for (final c in f) -c],
    ]);
    expect(valorDe(x, costos), 2850);
  });

  test('la cartelera completa', () {
    const salas = [
      Sala(id: 1, nombre: 'A', tipo: '2D', filas: 8, columnas: 10),
      Sala(id: 2, nombre: 'B', tipo: '3D', filas: 5, columnas: 8),
      Sala(id: 3, nombre: 'C', tipo: 'VIP', filas: 10, columnas: 12),
    ];
    final r = Reparto([peli(10, 900), peli(11, 300), peli(12, 100)], salas, horarios([95, 45]));
    expect(r.horas, ['10:00', '12:00', '14:00', '16:00', '18:00', '20:00']);
    expect(r.celdas.length, 18);
    expect({for (final c in r.celdas) (c.sala, c.hora)}.length, 18);
    for (final (i, id) in [10, 11, 12].indexed) {
      expect(r.celdas.where((c) => c.pelicula == id).length, r.funciones[i]);
    }
    expect(r.publicoDe(r.mejor), greaterThan(r.publicoDe(r.inicial)));
    // La sala más grande a la mejor hora es para la más taquillera.
    expect(r.celdas.firstWhere((c) => c.sala == 3 && c.hora == '18:00').pelicula, 10);
  });

  test('entre dos funciones entra la película más larga y la limpieza', () {
    expect(horarios([105]), ['10:00', '12:00', '14:00', '16:00', '18:00', '20:00']);
    expect(horarios([106]), ['10:00', '12:30', '15:00', '17:30', '20:00']);
    expect(horarios([400]), ['10:00', '17:00']);
  });

  test('un caso grande termina', () {
    final azar = Random(3);
    final r = Reparto(
      [for (var i = 0; i < 20; i++) peli(i + 1, azar.nextInt(100000))],
      [for (var i = 0; i < 12; i++) Sala(id: i + 1, nombre: '$i', tipo: '2D', filas: 5 + azar.nextInt(10), columnas: 10)],
      horarios([90]),
    );
    expect(r.celdas.length, 72);
  });
}
