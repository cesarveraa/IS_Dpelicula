import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../estado.dart';
import '../estilo.dart';
import '../marco.dart';
import '../modelos.dart';
import '../piezas.dart';

/// La información de una película, sobre la tarjeta blanca.
class Informacion extends StatelessWidget {
  const Informacion(this.p, {super.key, this.abajo});
  final Pelicula p;
  final Widget? abajo;

  @override
  Widget build(BuildContext context) {
    Widget dato(String nombre, String valor) => Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$nombre: ',
            style: const TextStyle(color: noche, fontWeight: FontWeight.w700),
          ),
          TextSpan(text: valor),
        ],
      ),
    );
    return Tarjeta(
      relleno: const EdgeInsets.all(20),
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontSize: 15.5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Semantics(
              header: true,
              child: Text(
                p.titulo,
                style: const TextStyle(color: noche, fontSize: 26, fontWeight: FontWeight.w700, height: 1.15),
              ),
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                const Icon(Icons.star_rounded, color: naranja, size: 22),
                Text(
                  p.calificacion.toStringAsFixed(1).replaceAll('.', ','),
                  style: const TextStyle(color: noche, fontWeight: FontWeight.w700),
                ),
                Text('de 10  ·  ${duracion(p.minutos)}'),
              ],
            ),
            Text(p.resumen),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final g in p.generos)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: ShapeDecoration(
                      shape: StadiumBorder(side: BorderSide(color: gris.withValues(alpha: .5))),
                    ),
                    child: Text(g, style: const TextStyle(fontSize: 13.5, color: noche)),
                  ),
              ],
            ),
            dato(p.directores.length == 1 ? 'Dirección' : 'Directores', p.directores.join(', ')),
            dato('Actores principales', p.actores.join(', ')),
            ?abajo,
          ],
        ),
      ),
    );
  }
}

/// El afiche al lado de la tarjeta, o encima en el teléfono.
class Presentacion extends StatelessWidget {
  const Presentacion(this.pelicula, {super.key, required this.child});
  final Pelicula pelicula;
  final Widget child;

  @override
  Widget build(BuildContext context) => esAncha(context)
      ? Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 28,
          children: [
            Afiche(pelicula, ancho: 280),
            Expanded(child: child),
          ],
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 20,
          children: [
            Center(child: Afiche(pelicula, ancho: 210)),
            child,
          ],
        );
}

class VerPelicula extends StatelessWidget {
  const VerPelicula(this.id, {super.key});
  final int id;

  @override
  Widget build(BuildContext context) => Marco(
    child: Cargado(peliculasProvider, (lista) {
      final p = lista.where((p) => p.id == id).firstOrNull;
      if (p == null) return Vacio('Esa película ya no está.', accion: ('Ver cartelera', () => context.go('/')));
      return Pagina(
        ancho: 1000,
        children: [
          const SizedBox(height: 16),
          Presentacion(
            p,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Informacion(p),
                const SizedBox(height: 28),
                p.estado == Estado.pronto ? const Text('Muy pronto en cartelera.', style: TextStyle(fontSize: 17, color: oro)) : _Horarios(p.id),
              ],
            ),
          ),
          if (p.fondo != null) ...[
            const SizedBox(height: 32),
            Consumer(
              builder: (_, ref, _) => ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Image(
                    image: ref.watch(cineProvider).conexion.imagen(p.fondo!),
                    fit: BoxFit.cover,
                    alignment: const Alignment(0, -.4),
                    semanticLabel: 'Una escena de ${p.titulo}',
                    errorBuilder: (_, _, _) => const ColoredBox(color: nocheClara),
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    }),
  );
}

class _Horarios extends ConsumerStatefulWidget {
  const _Horarios(this.pelicula);
  final int pelicula;

  @override
  ConsumerState<_Horarios> createState() => _EstadoHorarios();
}

class _EstadoHorarios extends ConsumerState<_Horarios> {
  String? _dia;

  @override
  Widget build(BuildContext context) => Cargado(
    funcionesProvider,
    (todas) => Cargado(salasProvider, (salas) {
      final suyas = todas.where((f) => f.pelicula == widget.pelicula).toList(), ahora = ref.watch(relojProvider)();
      if (suyas.isEmpty) return const Text('No tiene funciones programadas.', style: TextStyle(fontSize: 17, color: grisClaro));
      final dias = {for (final f in suyas) f.inicio.toIso8601String().substring(0, 10): f.inicio};
      final dia = dias.containsKey(_dia) ? _dia! : dias.keys.first;
      final hoy = suyas.where((f) => f.inicio.toIso8601String().startsWith(dia));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: const Text('Funciones', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 8,
              children: [for (final MapEntry(key: d, value: f) in dias.entries) ChoiceChip(label: Text(cuando(f, ahora)), selected: d == dia, onSelected: (_) => setState(() => _dia = d))],
            ),
          ),
          for (final s in salas)
            if (hoy.where((f) => f.sala == s.id).toList() case final aqui when aqui.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 8),
                child: Text('${s.nombre} · ${s.tipo} · ${bs(aqui.first.precio)}', style: const TextStyle(color: grisClaro, fontSize: 15)),
              ),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final f in aqui)
                    OutlinedButton(
                      onPressed: f.libres == 0 ? null : () => context.push('/funcion/${f.id}'),
                      child: Text(f.libres == 0 ? '${hora(f.inicio)} · llena' : hora(f.inicio), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    ),
                ],
              ),
            ],
        ],
      );
    }),
  );
}
