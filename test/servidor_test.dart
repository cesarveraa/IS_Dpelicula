// La app contra el servidor de verdad: SERVIDOR=http://127.0.0.1:8000 BUZON=http://127.0.0.1:8025 flutter test test/servidor_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:dpelicula/cine.dart';
import 'package:dpelicula/modelos.dart';
import 'package:dpelicula/servidor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'comun.dart';
import 'contrato.dart';

void main() {
  final servidor = Platform.environment['SERVIDOR'], buzon = Platform.environment['BUZON'];
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('el servidor cumple lo mismo que la demo', () async {
    final leidos = <String>{};

    /// Espera el correo en Mailpit y saca el código.
    Future<String> leer(String correo) async {
      for (var i = 0; i < 40; i++) {
        final lista = jsonDecode((await http.get(Uri.parse('$buzon/api/v1/search?query=${Uri.encodeQueryComponent('to:$correo')}'))).body)['messages'] as List;
        for (final m in lista.where((m) => !leidos.contains(m['ID']))) {
          leidos.add(m['ID']);
          final texto = jsonDecode((await http.get(Uri.parse('$buzon/api/v1/message/${m['ID']}'))).body)['Text'] as String;
          return RegExp(r'\b\d{6}\b').stringMatch(texto)!;
        }
        await Future.delayed(const Duration(milliseconds: 250));
      }
      throw StateError('No llegó el correo a $correo');
    }

    await recorrido(Cine(Servidor(await SharedPreferences.getInstance(), servidor!)), leer);
  }, skip: servidor == null ? 'Falta SERVIDOR' : false);

  test('sin conexión o con una respuesta rara avisa sin caerse', () async {
    for (final r in [http.Response('<html>', 200), http.Response('x', 502)]) {
      final c = Cine(Servidor(await SharedPreferences.getInstance(), 'http://x', MockClient((_) async => r)));
      await expectLater(c.peliculas(), falla(0));
    }
    final c = Cine(Servidor(await SharedPreferences.getInstance(), 'http://x', MockClient((_) async => throw http.ClientException('x'))));
    await expectLater(c.salas(), falla(0));
  });

  test('una sesión vencida se olvida y avisa', () async {
    final c = Cine(
      Servidor(
        await SharedPreferences.getInstance(),
        'http://x',
        MockClient((_) async => http.Response('{"detail":"Vuelve a iniciar sesión."}', 401, headers: {'content-type': 'application/json; charset=utf-8'})),
      ),
    );
    var avisos = 0;
    c.alCerrarse = () => avisos++;
    await c.conexion.recordar('vieja');
    await expectLater(c.misEntradas(), throwsA(isA<Falla>().having((f) => f.mensaje, 'mensaje', 'Vuelve a iniciar sesión.')));
    expect((c.conexion.sesion, avisos), (null, 1));
  });
}
