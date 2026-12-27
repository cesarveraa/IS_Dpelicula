import 'dart:math';

import 'modelos.dart';

/// Reparte las películas entre las salas y las horas como un problema de transporte.
///
/// Las películas son los orígenes: cada una ofrece tantas funciones como le tocan por su taquilla.
/// Cada sala a cada hora es un destino que pide una función. Lo que se busca es el mayor público esperado.
class Reparto {
  Reparto._(this.peliculas, this.salas, this.horas, this.funciones, this.publico, this.inicial, this.mejor, this.pasos);

  factory Reparto(List<Pelicula> peliculas, List<Sala> salas, List<String> horas) {
    final destinos = horas.length * salas.length;
    final funciones = repartir([for (final p in peliculas) p.taquilla], destinos);
    final total = peliculas.fold(0, (s, p) => s + p.taquilla), butacas = salas.fold(0, (s, x) => s + x.butacas) / max(1, salas.length);
    final publico = [
      for (final p in peliculas)
        [
          for (final h in horas)
            for (final s in salas)
              // Una película con el doble de taquilla que el promedio atrae al doble de gente, hasta llenar la sala.
              min(s.butacas, ((total == 0 ? 1 : p.taquilla * peliculas.length / total) * butacas * afluencia(h)).round()),
        ],
    ];
    final demanda = List.filled(destinos, 1);
    final inicial = esquinaNoroeste(funciones, demanda);
    final (mejor, pasos) = mejorar(inicial, publico);
    return Reparto._(peliculas, salas, horas, funciones, publico, inicial.cantidades, mejor, pasos);
  }

  final List<Pelicula> peliculas;
  final List<Sala> salas;
  final List<String> horas;

  /// Cuántas funciones le tocan a cada película.
  final List<int> funciones;

  /// El público esperado de cada película en cada destino. Los destinos van por hora y, en cada hora, por sala.
  final List<List<int>> publico;

  /// La solución de la esquina noroeste y la mejor.
  final List<List<int>> inicial, mejor;

  /// Cuántas veces se cambió la solución inicial para llegar a la mejor.
  final int pasos;

  int publicoDe(List<List<int>> x) {
    var s = 0;
    for (var i = 0; i < x.length; i++) {
      for (var j = 0; j < x[i].length; j++) {
        s += x[i][j] * publico[i][j];
      }
    }
    return s;
  }

  List<Celda> get celdas => [for (var j = 0; j < horas.length * salas.length; j++) Celda(peliculas[mejor.indexWhere((f) => f[j] > 0)].id, salas[j % salas.length].id, horas[j ~/ salas.length])];
}

/// Qué parte del público del día quiere ir a esa hora: poco en la mañana y más hacia la noche.
double afluencia(String hora) {
  final h = int.parse(hora.substring(0, 2));
  return switch (h) {
    < 12 => .2,
    < 14 => .3,
    < 16 => .55,
    < 18 => .75,
    < 20 => 1,
    _ => .95,
  };
}

/// Las horas de inicio, de 10:00 a 20:00. Entre dos funciones entra la película más larga y la limpieza de la sala.
List<String> horarios(Iterable<int> minutos) {
  final paso = max(120, ((minutos.fold(0, max) + 15) / 30).ceil() * 30);
  return [for (var m = 600; m <= 1200; m += paso) '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}'];
}

/// Reparte [total] en proporción a los [pesos], con uno por lo menos si alcanza. Lo que sobra va a los restos más grandes.
List<int> repartir(List<int> pesos, int total) {
  if (pesos.isEmpty) return [];
  final minimo = total >= pesos.length ? 1 : 0, resto = total - minimo * pesos.length;
  final suma = pesos.fold(0, (s, p) => s + p);
  final cuotas = [for (final p in pesos) suma == 0 ? resto / pesos.length : p * resto / suma];
  final r = [for (final c in cuotas) c.floor() + minimo];
  final orden = List.generate(pesos.length, (i) => i)
    ..sort((a, b) {
      final d = (cuotas[b] % 1).compareTo(cuotas[a] % 1);
      return d != 0 ? d : a.compareTo(b);
    });
  for (var k = 0, falta = total - r.fold(0, (s, x) => s + x); k < falta; k++) {
    r[orden[k]]++;
  }
  return r;
}

/// Una solución con su base: las m + n − 1 casillas que la sostienen, aunque alguna valga cero.
typedef Solucion = ({List<List<int>> cantidades, Set<(int, int)> base});

/// La solución inicial: desde la esquina de arriba a la izquierda, se da todo lo posible y se avanza.
Solucion esquinaNoroeste(List<int> oferta, List<int> demanda) {
  final o = [...oferta], d = [...demanda];
  final x = [for (final _ in o) List.filled(d.length, 0)], base = <(int, int)>{};
  var i = 0, j = 0;
  while (i < o.length && j < d.length) {
    final q = min(o[i], d[j]);
    x[i][j] = q;
    base.add((i, j));
    o[i] -= q;
    d[j] -= q;
    // Si se agotan los dos a la vez se avanza uno solo: la base conserva su tamaño con una casilla en cero.
    (o[i] == 0 && i < o.length - 1) || j == d.length - 1 ? i++ : j++;
  }
  return (cantidades: x, base: base);
}

/// Mejora la solución hasta que ningún cambio aumente el [valor], con multiplicadores (MODI). Devuelve también cuántos cambios hizo.
(List<List<int>>, int) mejorar(Solucion inicial, List<List<int>> valor) {
  final x = [
    for (final f in inicial.cantidades) [...f],
  ];
  final base = {...inicial.base}, m = x.length, n = m == 0 ? 0 : x.first.length;
  var pasos = 0;
  while (true) {
    // Los nodos 0…m−1 son filas y m…m+n−1, columnas. La base es un árbol que los une a todos.
    final vecinos = List.generate(m + n, (_) => <int>[]);
    for (final (i, j) in base) {
      vecinos[i].add(m + j);
      vecinos[m + j].add(i);
    }
    // u + v = valor en cada casilla de la base.
    final precio = List<int?>.filled(m + n, null);
    if (m > 0) precio[0] = 0;
    for (final cola = [if (m > 0) 0]; cola.isNotEmpty;) {
      final a = cola.removeLast();
      for (final b in vecinos[a]) {
        if (precio[b] == null) {
          precio[b] = (a < m ? valor[a][b - m] : valor[b][a - m]) - precio[a]!;
          cola.add(b);
        }
      }
    }
    // Entra la primera casilla que mejora. Con la regla de Bland no se vuelve a una base anterior.
    final entra = _primera(m, n, (i, j) => !base.contains((i, j)) && valor[i][j] > precio[i]! + precio[m + j]!);
    if (entra == null) return (x, pasos);

    // El ciclo: de la columna a la fila de la casilla que entra, por el árbol.
    final camino = _camino(vecinos, m + entra.$2, entra.$1);
    final ciclo = [for (var k = 0; k + 1 < camino.length; k++) camino[k] < m ? (camino[k], camino[k + 1] - m) : (camino[k + 1], camino[k] - m)];
    final bajan = [for (var k = 0; k < ciclo.length; k += 2) ciclo[k]]..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
    final q = bajan.map((c) => x[c.$1][c.$2]).reduce(min);
    final sale = bajan.firstWhere((c) => x[c.$1][c.$2] == q);
    x[entra.$1][entra.$2] += q;
    for (var k = 0; k < ciclo.length; k++) {
      x[ciclo[k].$1][ciclo[k].$2] += k.isEven ? -q : q;
    }
    base
      ..remove(sale)
      ..add(entra);
    // Con q en cero solo cambia la base, no el reparto.
    if (q > 0) pasos++;
  }
}

(int, int)? _primera(int m, int n, bool Function(int, int) cumple) {
  for (var i = 0; i < m; i++) {
    for (var j = 0; j < n; j++) {
      if (cumple(i, j)) return (i, j);
    }
  }
  return null;
}

List<int> _camino(List<List<int>> vecinos, int desde, int hasta) {
  final antes = {desde: desde}, cola = [desde];
  while (!antes.containsKey(hasta)) {
    final a = cola.removeLast();
    for (final b in vecinos[a]) {
      if (!antes.containsKey(b)) {
        antes[b] = a;
        cola.add(b);
      }
    }
  }
  final r = [hasta];
  while (r.last != desde) {
    r.add(antes[r.last]!);
  }
  return r.reversed.toList();
}
