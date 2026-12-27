import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../estado.dart';
import '../estilo.dart';
import '../marco.dart';
import '../modelos.dart';
import '../piezas.dart';
import 'pelicula.dart';

/// Los detalles de una función y sus butacas.
class VerFuncion extends ConsumerStatefulWidget {
  const VerFuncion(this.id, {super.key});
  final int id;

  @override
  ConsumerState<VerFuncion> createState() => _VerFuncion();
}

class _VerFuncion extends ConsumerState<VerFuncion> with Enviar {
  static const _maximo = 10;
  final _elegidas = <Butaca>{};

  void _tocar(Butaca b) {
    if (!_elegidas.remove(b)) {
      if (_elegidas.length == _maximo) return avisar(context, 'Se pueden comprar hasta $_maximo butacas a la vez.', mal: true);
      _elegidas.add(b);
    }
    setState(() {});
  }

  Future<void> _comprar(Funcion f, Pelicula p, Sala s) async {
    if (ref.read(yoProvider) == null) {
      await context.push('/entrar');
      if (!mounted || ref.read(yoProvider) == null) return;
    }
    final orden = _elegidas.toList()..sort((a, b) => a.fila != b.fila ? a.fila - b.fila : a.asiento - b.asiento), n = orden.length;
    final total = bs(f.precio * n);
    final si = await preguntar(
      context,
      'Confirmar la compra',
      '${p.titulo}\n${inicial(fecha(f.inicio))}, ${hora(f.inicio)}\n${s.nombre} · ${f.tipo}\n\n${orden.map((b) => 'Fila ${b.fila}, asiento ${b.asiento}').join('\n')}\n\nTotal: $total',
      n == 1 ? 'Comprar ticket' : 'Comprar $n tickets',
    );
    if (!si || !mounted) return;
    final bien = await enviar(() => ref.read(cineProvider).comprar(f.id, orden));
    refrescar(ref.invalidate);
    if (!mounted) return;
    if (bien) {
      avisar(context, n == 1 ? 'Listo. Tu ticket está aquí.' : 'Listo. Tus $n tickets están aquí.');
      context.go('/opciones/historial');
    }
  }

  @override
  Widget build(BuildContext context) {
    final funciones = ref.watch(funcionesProvider).valueOrNull, f = funciones?.where((f) => f.id == widget.id).firstOrNull;
    final p = ref.watch(peliculasProvider).valueOrNull?.where((p) => p.id == f?.pelicula).firstOrNull;
    final s = ref.watch(salasProvider).valueOrNull?.where((s) => s.id == f?.sala).firstOrNull;
    final ocupadas = ref.watch(ocupadasProvider(widget.id)).valueOrNull;
    // Si alguien compró una de las elegidas, deja de estar elegida.
    if (ocupadas != null) _elegidas.removeAll(ocupadas);

    return Marco(
      abajo: f == null || p == null || s == null ? null : _Barra(_elegidas.length, f.precio, ocupado, _elegidas.isEmpty ? null : () => _comprar(f, p, s)),
      child: Cargado(
        funcionesProvider,
        (_) => Cargado(
          peliculasProvider,
          (_) => Cargado(salasProvider, (_) {
            if (f == null || p == null || s == null) return Vacio('Esa función ya empezó o ya no está en la cartelera.', accion: ('Ver cartelera', () => context.go('/')));
            return Pagina(
              ancho: 1000,
              children: [
                const SizedBox(height: 16),
                Presentacion(
                  p,
                  child: Informacion(
                    p,
                    abajo: Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 6),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: oro.withValues(alpha: .25), borderRadius: BorderRadius.circular(12)),
                      child: Text(
                        '${inicial(fecha(f.inicio))}, de ${hora(f.inicio)} a ${hora(f.fin)}\n${s.nombre} · ${f.tipo} · ${bs(f.precio)}',
                        style: const TextStyle(color: noche, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                Semantics(
                  header: true,
                  child: const Text(
                    'Elige tus butacas',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 16),
                Cargado(ocupadasProvider(widget.id), (o) => PlanoSala(s.filas, s.columnas, ocupadas: o, elegidas: _elegidas, alTocar: ocupado ? null : _tocar)),
                const SizedBox(height: 16),
                const Wrap(alignment: WrapAlignment.center, spacing: 20, runSpacing: 8, children: [_Clave(grisClaro, 'Libre'), _Clave(verde, 'Elegida'), _Clave(rojo, 'Vendida')]),
              ],
            );
          }),
        ),
      ),
    );
  }
}

class _Clave extends StatelessWidget {
  const _Clave(this.color, this.texto);
  final Color color;
  final String texto;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      Icon(Icons.event_seat, color: color, size: 20),
      Text(texto),
    ],
  );
}

class _Barra extends StatelessWidget {
  const _Barra(this.cuantas, this.precio, this.ocupado, this.comprar);
  final int cuantas;
  final double precio;
  final bool ocupado;
  final VoidCallback? comprar;

  @override
  Widget build(BuildContext context) => Material(
    color: nocheClara,
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 24,
          children: [
            Flexible(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  cuantas == 0 ? 'Toca las butacas que quieres' : '$cuantas ${cuantas == 1 ? 'butaca' : 'butacas'} · ${bs(precio * cuantas)}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            BotonEnviar('Comprar Ticket', comprar, ocupado: ocupado),
          ],
        ),
      ),
    ),
  );
}

/// La sala vista desde arriba, con la pantalla adelante. Sin [alTocar] es solo un dibujo.
class PlanoSala extends StatelessWidget {
  const PlanoSala(this.filas, this.columnas, {super.key, this.ocupadas = const {}, this.elegidas = const {}, this.alTocar, this.libre = grisClaro, this.enPapel = false, this.lado});
  final int filas, columnas;
  final Set<Butaca> ocupadas, elegidas;
  final ValueChanged<Butaca>? alTocar;
  final Color libre;
  final bool enPapel;

  /// El lado de cada butaca. Si no se da, es el que entre, y en salas anchas el plano se desplaza.
  final double? lado;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      final numero = lado == null ? 17.0 : 0.0, l = lado ?? ((c.maxWidth - numero * 2) / columnas).clamp(26.0, 44.0), ancho = l * columnas + numero * 2;
      final plano = SizedBox(
        width: ancho,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(size: Size(ancho * .86, max(6, l * .5)), painter: _Pantalla(enPapel ? gris : oro)),
            if (lado == null)
              const Padding(
                padding: EdgeInsets.only(bottom: 14),
                child: Text('Pantalla', style: TextStyle(color: grisClaro, fontSize: 13)),
              )
            else
              SizedBox(height: l * .5),
            for (var f = 1; f <= filas; f++)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [if (lado == null) _numero(f, numero), for (var a = 1; a <= columnas; a++) _butaca((fila: f, asiento: a), l), if (lado == null) _numero(f, numero)],
              ),
          ],
        ),
      );
      if (ancho <= c.maxWidth) return Center(child: plano);
      return SingleChildScrollView(scrollDirection: Axis.horizontal, child: plano);
    },
  );

  Widget _numero(int f, double ancho) => ExcludeSemantics(
    child: SizedBox(
      width: ancho,
      child: Text(
        '$f',
        textAlign: TextAlign.center,
        style: const TextStyle(color: grisClaro, fontSize: 12),
      ),
    ),
  );

  Widget _butaca(Butaca b, double l) {
    final vendida = ocupadas.contains(b), elegida = elegidas.contains(b);
    final icono = SizedBox.square(
      dimension: l,
      child: Icon(
        Icons.event_seat,
        size: l * .82,
        color: vendida
            ? rojo
            : elegida
            ? verde
            : libre,
      ),
    );
    if (alTocar == null && lado != null) return ExcludeSemantics(child: icono);
    return Semantics(
      button: !vendida,
      selected: elegida,
      enabled: !vendida && alTocar != null,
      label:
          'Fila ${b.fila}, asiento ${b.asiento}, ${vendida
              ? 'vendida'
              : elegida
              ? 'elegida'
              : 'libre'}',
      child: InkResponse(key: ValueKey(b), radius: l * .6, onTap: vendida || alTocar == null ? null : () => alTocar!(b), child: icono),
    );
  }
}

class _Pantalla extends CustomPainter {
  const _Pantalla(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size s) => canvas.drawPath(
    Path()
      ..moveTo(0, s.height)
      ..quadraticBezierTo(s.width / 2, -s.height * .7, s.width, s.height),
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(2, s.height * .22)
      ..strokeCap = StrokeCap.round,
  );

  @override
  bool shouldRepaint(_Pantalla o) => o.color != color;
}
