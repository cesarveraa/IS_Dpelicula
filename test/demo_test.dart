import 'package:dpelicula/modelos.dart';
import 'package:flutter_test/flutter_test.dart';

import 'comun.dart';
import 'contrato.dart';

void main() {
  final reloj = Reloj();
  setUp(() => reloj.ahora = DateTime(2026, 3, 2, 9));

  test('la demo cumple lo mismo que el servidor', () async {
    final c = await demo(reloj);
    await recorrido(c, (_) async => codigo(c));
  });

  test('lo hecho sigue ahí al volver a abrir', () async {
    final c = await demo(reloj);
    await c.entrar('ana@example.com', claveEjemplo);
    final f = (await c.funciones()).last;
    await c.comprar(f.id, const [(fila: 1, asiento: 1)]);
    final otra = await demo(reloj, limpio: false);
    expect((await otra.abrir())!.correo, 'ana@example.com');
    expect(await otra.ocupadas(f.id), {(fila: 1, asiento: 1)});
    // Cuando ya no quedan funciones, el cine de ejemplo empieza de nuevo.
    reloj.ahora = DateTime(2026, 3, 20, 9);
    final despues = await demo(reloj, limpio: false);
    expect(await despues.abrir(), isNull);
    expect((await despues.funciones()).first.inicio, DateTime(2026, 3, 20, 10));
  });

  test('los tres intentos esperan quince minutos', () async {
    final c = await demo(reloj);
    for (var i = 0; i < 3; i++) {
      reloj.ahora = reloj.ahora.add(const Duration(minutes: 2));
      await expectLater(c.entrar('ana@example.com', 'x'), falla(403));
    }
    await expectLater(c.entrar('ana@example.com', claveEjemplo), throwsA(isA<Falla>().having((f) => f.espera, 'espera', const Duration(minutes: 11))));
    reloj.ahora = reloj.ahora.add(const Duration(minutes: 11));
    expect((await c.entrar('ana@example.com', claveEjemplo)).nombre, 'Ana Rojas');
  });

  test('un código vence y se prueba cinco veces', () async {
    final c = await demo(reloj);
    await c.registrar('a@example.com', clave);
    final uno = codigo(c);
    for (var i = 1; i <= 5; i++) {
      await expectLater(c.confirmar('a@example.com', '${(int.parse(uno) + i) % 1000000}'.padLeft(6, '0')), falla(422));
    }
    await expectLater(c.confirmar('a@example.com', uno), falla(422));
    reloj.ahora = reloj.ahora.add(const Duration(minutes: 2));
    await c.reenviar('a@example.com');
    final dos = codigo(c);
    reloj.ahora = reloj.ahora.add(const Duration(minutes: 15));
    await expectLater(c.confirmar('a@example.com', dos), falla(422));
  });

  test('no se compra una función que ya empezó', () async {
    final c = await demo(reloj);
    await c.entrar('ana@example.com', claveEjemplo);
    final f = (await c.funciones()).first;
    reloj.ahora = f.inicio;
    await expectLater(c.comprar(f.id, const [(fila: 1, asiento: 1)]), falla(409));
    expect((await c.funciones()).any((x) => x.id == f.id), false);
  });

  test('las reglas de la contraseña', () {
    expect(faltaEnClave('Corta*1'), contains('8'));
    expect(faltaEnClave('sinmayus*1'), contains('mayúscula'));
    expect(faltaEnClave('SINMINUS*1'), contains('minúscula'));
    expect(faltaEnClave('SinNumero*'), contains('número'));
    expect(faltaEnClave('SinEspecial1'), contains('especial'));
    expect(faltaEnClave(clave), isNull);
    expect(faltaEnClave(claveEjemplo), isNull);
  });
}
