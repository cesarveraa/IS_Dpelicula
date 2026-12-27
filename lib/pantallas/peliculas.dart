import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../estado.dart';
import '../estilo.dart';
import '../marco.dart';
import '../modelos.dart';
import '../piezas.dart';

/// Registrar o editar una película, en cuatro pasos.
class FormularioPelicula extends ConsumerStatefulWidget {
  const FormularioPelicula({super.key, this.antes});
  final Pelicula? antes;

  @override
  ConsumerState<FormularioPelicula> createState() => _FormularioPelicula();
}

class _FormularioPelicula extends ConsumerState<FormularioPelicula> with Enviar {
  late final p = widget.antes;
  final _forms = List.generate(4, (_) => GlobalKey<FormState>());
  late final _titulo = TextEditingController(text: p?.titulo), _resumen = TextEditingController(text: p?.resumen);
  late final _directores = TextEditingController(text: p?.directores.join(', ')), _actores = TextEditingController(text: p?.actores.join(', '));
  late final _minutos = TextEditingController(text: p == null ? '' : '${p!.minutos}'), _taquilla = TextEditingController(text: p == null ? '' : '${p!.taquilla}');
  late double _calificacion = p?.calificacion ?? 7;
  late Estado _estado = p?.estado ?? Estado.enCartelera;
  late final _generos = {...?p?.generos};
  Uint8List? _afiche, _fondo;
  bool _sinGenero = false;
  int _paso = 0;

  @override
  void dispose() {
    for (final c in [_titulo, _resumen, _directores, _actores, _minutos, _taquilla]) {
      c.dispose();
    }
    super.dispose();
  }

  static List<String> _nombres(String t) => [
    for (final n in t.split(','))
      if (n.trim().isNotEmpty) n.trim(),
  ];
  static String? _revisarNombres(String t) => _nombres(t).isEmpty
      ? 'Escribe por lo menos un nombre.'
      : _nombres(t).length > 12
      ? 'Hasta 12 nombres.'
      : _nombres(t).any((n) => n.length > 60)
      ? 'Separa los nombres con comas.'
      : null;

  bool _bien(int paso) {
    final si = _forms[paso].currentState?.validate() ?? true;
    if (paso == 1) setState(() => _sinGenero = _generos.isEmpty);
    return si && (paso != 1 || _generos.isNotEmpty);
  }

  Future<void> _seguir() async {
    if (!_bien(_paso)) return;
    if (_paso < 3) return setState(() => _paso++);
    for (var i = 0; i < 3; i++) {
      if (!_bien(i)) return setState(() => _paso = i);
    }
    final nueva = Pelicula(
      id: p?.id ?? 0,
      titulo: _titulo.text.trim(),
      resumen: _resumen.text.trim(),
      calificacion: _calificacion,
      estado: _estado,
      generos: _generos.toList(),
      directores: _nombres(_directores.text),
      actores: _nombres(_actores.text),
      minutos: int.parse(_minutos.text),
      taquilla: int.parse(_taquilla.text),
    );
    final bien = await enviar(() => ref.read(cineProvider).guardarPelicula(nueva, afiche: _afiche, fondo: _fondo));
    refrescar(ref.invalidate);
    if (bien && mounted) {
      avisar(context, 'La película quedó guardada.');
      context.go('/opciones/peliculas');
    }
  }

  @override
  Widget build(BuildContext context) => Pagina(
    titulo: p == null ? 'Registrar Película' : 'Editar Película',
    children: [
      Stepper(
        physics: const NeverScrollableScrollPhysics(),
        margin: const EdgeInsets.only(left: 36),
        currentStep: _paso,
        onStepTapped: (i) {
          if (i < _paso || _bien(_paso)) setState(() => _paso = i);
        },
        controlsBuilder: (_, _) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            spacing: 12,
            children: [
              BotonEnviar(
                _paso < 3
                    ? 'Siguiente'
                    : p == null
                    ? 'Registrar'
                    : 'Guardar',
                _seguir,
                ocupado: ocupado,
              ),
              if (_paso > 0) TextButton(onPressed: ocupado ? null : () => setState(() => _paso--), child: const Text('Atrás')),
            ],
          ),
        ),
        steps: [
          _uno(0, 'Detalles Básicos', [Campo('Título', _titulo, maximo: 50), Campo('Descripción', _resumen, maximo: 400, lineas: 5)]),
          _uno(1, 'Calificación y Estado', [
            Text('Calificación: ${_calificacion.toStringAsFixed(1).replaceAll('.', ',')} de 10'),
            Slider(value: _calificacion, min: 1, max: 10, divisions: 90, label: _calificacion.toStringAsFixed(1), onChanged: (v) => setState(() => _calificacion = (v * 10).round() / 10)),
            const SizedBox(height: 8),
            DropdownButtonFormField(
              initialValue: _estado,
              decoration: const InputDecoration(labelText: 'Estado'),
              items: [for (final e in Estado.values) DropdownMenuItem(value: e, child: Text(e.valor))],
              onChanged: (e) => _estado = e!,
            ),
            const SizedBox(height: 16),
            const Text('Géneros'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final g in {...generosConocidos, ..._generos})
                  FilterChip(label: Text(g), selected: _generos.contains(g), onSelected: (si) => setState(() => si ? _generos.add(g) : _generos.remove(g))),
              ],
            ),
            if (_sinGenero && _generos.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Elige por lo menos un género.', style: TextStyle(color: rojoClaro)),
              ),
            const SizedBox(height: 8),
          ]),
          _uno(2, 'Subir Imágenes', [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 16,
              children: [
                Flexible(child: _imagen('Afiche', 2 / 3, _afiche, p?.afiche, 900, (b) => _afiche = b)),
                Flexible(flex: 2, child: _imagen('Imagen ancha', 16 / 9, _fondo, p?.fondo, 1400, (b) => _fondo = b)),
              ],
            ),
            const SizedBox(height: 12),
            const Text('Puedes dejarlas para después. Sin afiche se muestra el título.', style: TextStyle(color: grisClaro)),
          ]),
          _uno(3, 'Detalles de Producción', [
            Campo('Directores', _directores, ayuda: 'Separados por comas', revisar: _revisarNombres),
            Campo('Actores principales', _actores, ayuda: 'Separados por comas', revisar: _revisarNombres),
            Campo('Duración en minutos', _minutos, teclado: TextInputType.number, solo: RegExp(r'\d'), revisar: numeroEntre(1, 400)),
            Campo(
              'Taquilla en dólares',
              _taquilla,
              teclado: TextInputType.number,
              solo: RegExp(r'\d'),
              maximo: 12,
              revisar: numeroEntre(0, 1000000000000),
              ayuda: 'Lo que recaudó en otros cines. Decide cuántas funciones le tocan al armar la cartelera.',
            ),
          ]),
        ],
      ),
    ],
  );

  Step _uno(int i, String titulo, List<Widget> children) => Step(
    title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
    isActive: i <= _paso,
    state: i < _paso ? StepState.complete : StepState.indexed,
    content: Form(
      key: _forms[i],
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      ),
    ),
  );

  Widget _imagen(String nombre, double forma, Uint8List? nueva, String? guardada, double lado, ValueChanged<Uint8List> poner) {
    final ImageProvider? vista = nueva != null
        ? MemoryImage(nueva)
        : guardada != null
        ? ref.watch(cineProvider).conexion.imagen(guardada)
        : null;
    return Semantics(
      button: true,
      label: vista == null ? 'Elegir $nombre' : 'Cambiar $nombre',
      excludeSemantics: true,
      child: AspectRatio(
        aspectRatio: forma,
        child: Material(
          color: nocheClara,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFF77778A)),
          ),
          child: InkWell(
            onTap: () async {
              final b = await elegirImagen(context, lado);
              if (b != null && mounted) setState(() => poner(b));
            },
            child: vista != null
                ? Ink.image(image: vista, fit: BoxFit.cover)
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 6,
                    children: [
                      const Icon(Icons.add_photo_alternate, color: oro, size: 30),
                      Text(nombre, textAlign: TextAlign.center),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// La edición, con la película ya cargada.
class EditarPelicula extends StatelessWidget {
  const EditarPelicula(this.id, {super.key});
  final int id;

  @override
  Widget build(BuildContext context) => Marco(
    opcion: Opcion.peliculas,
    conMenu: true,
    child: Cargado(peliculasProvider, (lista) {
      final p = lista.where((p) => p.id == id).firstOrNull;
      return p == null ? const Vacio('Esa película ya no está.') : FormularioPelicula(key: ValueKey(id), antes: p);
    }),
  );
}

class ListaPeliculas extends ConsumerStatefulWidget {
  const ListaPeliculas({super.key});

  @override
  ConsumerState<ListaPeliculas> createState() => _ListaPeliculas();
}

class _ListaPeliculas extends ConsumerState<ListaPeliculas> with Enviar {
  List<String> _f = ['', '', ''];

  Future<void> _eliminar(Pelicula p) async {
    if (!await preguntar(context, 'Eliminar película', 'Se borra «${p.titulo}» con las funciones que tenga en la cartelera.', 'Eliminar')) return;
    if (await enviar(() => ref.read(cineProvider).borrarPelicula(p.id)) && mounted) avisar(context, 'Se eliminó «${p.titulo}».');
    refrescar(ref.invalidate);
  }

  @override
  Widget build(BuildContext context) => Pagina(
    titulo: 'Películas Registradas',
    children: [
      Filtros(const ['Título', 'Calificación', 'Estado'], (f) => setState(() => _f = f)),
      Cargado(peliculasProvider, (todas) {
        final lista = [
          for (final p in todas)
            if (p.titulo.toLowerCase().contains(_f[0]) && p.calificacion.toStringAsFixed(1).startsWith(_f[1].replaceAll(',', '.')) && p.estado.valor.contains(_f[2])) p,
        ];
        if (lista.isEmpty) return const Vacio('No hay películas con esa búsqueda.');
        return Column(
          spacing: 14,
          children: [
            for (final p in lista)
              Tarjeta(
                relleno: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 14,
                  children: [
                    Afiche(p, ancho: 84, radio: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Nombre(p.titulo),
                          Text('Calificación: ${p.calificacion.toStringAsFixed(1).replaceAll('.', ',')}\nEstado: ${p.estado.valor}\nTaquilla: \$ ${miles(p.taquilla)}'),
                          Text(p.resumen, maxLines: 2, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                    Column(
                      children: [
                        IconButton(
                          tooltip: 'Editar ${p.titulo}',
                          onPressed: () => context.push('/editar/${p.id}'),
                          icon: const Icon(Icons.edit, color: azul),
                        ),
                        IconButton(
                          tooltip: 'Eliminar ${p.titulo}',
                          onPressed: ocupado ? null : () => _eliminar(p),
                          icon: const Icon(Icons.delete, color: rojo),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        );
      }),
    ],
  );
}
