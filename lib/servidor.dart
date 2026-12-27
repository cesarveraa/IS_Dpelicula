import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import 'cine.dart';
import 'modelos.dart';

/// La API de `servidor/`.
class Servidor extends Conexion {
  Servidor(super.guardado, this.direccion, [http.Client? cliente]) : _cliente = cliente ?? http.Client();

  /// Se da al compilar: --dart-define=SERVIDOR=https://...
  static const deCompilacion = String.fromEnvironment('SERVIDOR');
  static const _sinConexion = Falla('No se pudo conectar con el cine. Revisa tu conexión y vuelve a probar.');

  final String direccion;
  final http.Client _cliente;

  @override
  bool get esDemo => false;

  @override
  final buzon = ValueNotifier(null);

  @override
  Future<dynamic> pedir(String metodo, String ruta, {Json? cuerpo, Uint8List? bytes}) async {
    final pedido = http.Request(metodo, Uri.parse('$direccion$ruta'));
    if (sesion case final s?) pedido.headers['Authorization'] = 'Bearer $s';
    if (bytes != null) {
      pedido.headers['Content-Type'] = 'application/octet-stream';
      pedido.bodyBytes = bytes;
    } else if (cuerpo != null) {
      pedido.headers['Content-Type'] = 'application/json';
      pedido.body = jsonEncode(cuerpo);
    }
    final http.Response r;
    final Object? datos;
    try {
      r = await _cliente.send(pedido).then(http.Response.fromStream).timeout(Duration(seconds: bytes == null ? 15 : 60));
      datos = r.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(r.bodyBytes));
    } on Exception {
      throw _sinConexion;
    }
    if (r.statusCode < 400) return datos;
    if (r.statusCode >= 500) throw _sinConexion;
    final espera = int.tryParse(r.headers['retry-after'] ?? '');
    throw Falla(datos is Json && datos['detail'] is String ? datos['detail'] : 'No se pudo hacer. Vuelve a probar.', r.statusCode, espera == null ? null : Duration(seconds: espera));
  }

  @override
  ImageProvider imagen(String ruta) => NetworkImage('$direccion$ruta');
}
