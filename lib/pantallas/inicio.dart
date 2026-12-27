import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../estado.dart';
import '../estilo.dart';
import '../marco.dart';
import '../modelos.dart';
import '../piezas.dart';
import 'nosotros.dart';

class Inicio extends ConsumerWidget {
  const Inicio({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Marco(
    child: RefreshIndicator(
      onRefresh: () {
        refrescar(ref.invalidate);
        return ref.read(funcionesProvider.future).then((_) {}, onError: (_) {});
      },
      child: ListView(
        children: [
          const _Portada(),
          Cargado(peliculasProvider, (peliculas) => Cargado(funcionesProvider, (funciones) => Cargado(salasProvider, (salas) => _Cartelera(peliculas, funciones, salas)))),
          const Pie(),
        ],
      ),
    ),
  );
}

class _Portada extends StatelessWidget {
  const _Portada();

  @override
  Widget build(BuildContext context) {
    final grande = esAncha(context);
    return SizedBox(
      height: grande ? 460 : 280,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset('datos/imagenes/sherlock-fondo.jpg', fit: BoxFit.cover, alignment: const Alignment(0, .1), excludeFromSemantics: true),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x991C1C27), Color(0xB31C1C27), noche], stops: [0, .6, 1]),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Semantics(
                  header: true,
                  child: Text(
                    'Donde las historias cobran vida...',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: grande ? 68 : 38, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, height: 1.1, letterSpacing: -.5),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Seccion extends StatelessWidget {
  const _Seccion(this.titulo);
  final String titulo;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 32, 16, 14),
    child: Semantics(
      header: true,
      child: Text(titulo, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
    ),
  );
}

class _Cartelera extends ConsumerWidget {
  const _Cartelera(this.peliculas, this.funciones, this.salas);
  final List<Pelicula> peliculas;
  final List<Funcion> funciones;
  final List<Sala> salas;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final por = {for (final p in peliculas) p.id: p}, sala = {for (final s in salas) s.id: s}, ahora = ref.watch(relojProvider)();
    // La próxima función de cada película.
    final proximas = <int, Funcion>{};
    for (final f in funciones) {
      if (por.containsKey(f.pelicula) && sala.containsKey(f.sala)) proximas.putIfAbsent(f.pelicula, () => f);
    }
    final estrenos = peliculas.where((p) => p.estado == Estado.enCartelera).toList(), pronto = peliculas.where((p) => p.estado == Estado.pronto).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Seccion('Funciones en cartelera'),
        if (proximas.isEmpty)
          const Center(child: Vacio('Todavía no hay funciones programadas. Vuelve pronto.'))
        else
          _Carrusel([
            for (final f in proximas.values) (por[f.pelicula]!, '${cuando(f.inicio, ahora)} ${hora(f.inicio)} · ${sala[f.sala]!.nombre} · ${f.tipo}', () => context.push('/funcion/${f.id}')),
          ]),
        if (estrenos.isNotEmpty) ...[
          const _Seccion('Películas en estreno'),
          _Fila([for (final p in estrenos) _Ficha(p, '${p.generos.first} · ${duracion(p.minutos)}', () => context.push('/pelicula/${p.id}'))]),
        ],
        for (final tipo in precios.keys)
          if (funciones.where((f) => f.tipo == tipo && por.containsKey(f.pelicula) && sala.containsKey(f.sala)).take(12).toList() case final suyas when suyas.isNotEmpty) ...[
            _Seccion('Funciones $tipo'),
            _Fila([for (final f in suyas) _Ficha(por[f.pelicula]!, '${cuando(f.inicio, ahora)} ${hora(f.inicio)} · ${bs(f.precio)}', () => context.push('/funcion/${f.id}'))]),
          ],
        if (pronto.isNotEmpty) ...[
          const _Seccion('Próximas películas a estrenarse'),
          _Fila([for (final p in pronto) _Ficha(p, '${p.generos.first} · ${duracion(p.minutos)}', () => context.push('/pelicula/${p.id}'))]),
        ],
        const SizedBox(height: 48),
      ],
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila(this.fichas);
  final List<Widget> fichas;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 14, children: fichas),
  );
}

class _Ficha extends StatelessWidget {
  const _Ficha(this.pelicula, this.detalle, this.alTocar);
  final Pelicula pelicula;
  final String detalle;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final ancho = esAncha(context) ? 176.0 : 138.0;
    return SizedBox(
      width: ancho,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: alTocar,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Afiche(pelicula),
            const SizedBox(height: 8),
            Text(
              pelicula.titulo,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, height: 1.25),
            ),
            Text(detalle, style: const TextStyle(color: grisClaro, fontSize: 13, height: 1.5)),
          ],
        ),
      ),
    );
  }
}

/// El afiche del medio va más grande que los del costado, como en el diseño original.
class _Carrusel extends StatefulWidget {
  const _Carrusel(this.paginas);
  final List<(Pelicula, String, VoidCallback)> paginas;

  @override
  State<_Carrusel> createState() => _EstadoCarrusel();
}

class _EstadoCarrusel extends State<_Carrusel> {
  PageController? _control;
  double _parte = 0;

  @override
  void dispose() {
    _control?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ancho = MediaQuery.sizeOf(context).width, afiche = esAncha(context) ? 280.0 : (ancho * .56).clamp(170.0, 260.0), parte = afiche / ancho, n = widget.paginas.length;
    if (_control == null || (parte - _parte).abs() > .001) {
      _control?.dispose();
      _parte = parte;
      // Da la vuelta: se empieza lejos del principio para poder ir hacia los dos lados.
      _control = PageController(viewportFraction: parte, initialPage: n * 500);
    }
    final control = _control!;
    void mover(int d) => control.animateToPage((control.page ?? 0).round() + d, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
    return SizedBox(
      height: afiche * 1.5 + 84,
      child: Stack(
        children: [
          PageView.builder(
            controller: control,
            itemBuilder: (_, i) {
              final (pelicula, detalle, abrir) = widget.paginas[i % n];
              return AnimatedBuilder(
                animation: control,
                builder: (_, hijo) {
                  final lejos = ((control.position.haveDimensions ? control.page! : control.initialPage.toDouble()) - i).abs().clamp(0.0, 1.0);
                  return Opacity(
                    opacity: 1 - lejos * .45,
                    child: Transform.scale(scale: 1 - lejos * .2, child: hijo),
                  );
                },
                child: InkWell(
                  onTap: () => (control.page ?? 0).round() == i ? abrir() : mover(i - (control.page ?? 0).round()),
                  child: Column(
                    children: [
                      Expanded(child: Afiche(pelicula, radio: 14)),
                      const SizedBox(height: 10),
                      Text(
                        pelicula.titulo,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, height: 1.2),
                      ),
                      Text(
                        detalle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: oro, fontSize: 14, height: 1.5),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          if (esAncha(context))
            for (final (lado, d, icono, nombre) in [(Alignment.centerLeft, -1, Icons.chevron_left, 'Anterior'), (Alignment.centerRight, 1, Icons.chevron_right, 'Siguiente')])
              Align(
                alignment: lado,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: IconButton.filled(tooltip: nombre, iconSize: 32, onPressed: () => mover(d), icon: Icon(icono)),
                ),
              ),
        ],
      ),
    );
  }
}
