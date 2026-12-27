import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../estado.dart';
import '../estilo.dart';
import '../modelos.dart';
import '../piezas.dart';

/// Todos los tickets vendidos, para corregirlos o anularlos.
class Tickets extends ConsumerStatefulWidget {
  const Tickets({super.key});

  @override
  ConsumerState<Tickets> createState() => _Tickets();
}

class _Tickets extends ConsumerState<Tickets> with Enviar {
  List<String> _f = ['', '', ''];
  int _cuantos = 30;

  Future<void> _anular(Entrada e) async {
    final b = e.butaca;
    if (!await preguntar(context, 'Anular ticket', 'La butaca ${b.asiento} de la fila ${b.fila} vuelve a estar libre para «${e.titulo}».', 'Anular')) return;
    if (await enviar(() => ref.read(cineProvider).anularEntrada(e.id)) && mounted) avisar(context, 'El ticket se anuló.');
    refrescar(ref.invalidate);
  }

  @override
  Widget build(BuildContext context) => Pagina(
    titulo: 'Tickets Registrados',
    children: [
      Filtros(
        const ['Fila', 'Asiento', 'Cliente'],
        (f) => setState(() {
          _f = f;
          _cuantos = 30;
        }),
      ),
      Cargado(entradasProvider, (todas) {
        final lista = [
          for (final e in todas)
            if ((_f[0].isEmpty || '${e.butaca.fila}' == _f[0]) && (_f[1].isEmpty || '${e.butaca.asiento}' == _f[1]) && e.cliente.toLowerCase().contains(_f[2])) e,
        ];
        if (lista.isEmpty) return const Vacio('No hay tickets con esa búsqueda.', icono: Icons.confirmation_number_outlined);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text('${miles(lista.length)} ${lista.length == 1 ? 'ticket' : 'tickets'}', style: const TextStyle(color: grisClaro)),
            for (final e in lista.take(_cuantos))
              Tarjeta(
                relleno: const EdgeInsets.fromLTRB(16, 12, 4, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [Nombre(e.titulo), Text('${e.cliente}\nFila ${e.butaca.fila}, asiento ${e.butaca.asiento} · ${bs(e.precio)}\n${e.sala}, ${fecha(e.inicio)}, ${hora(e.inicio)}')],
                      ),
                    ),
                    Acciones(
                      que: 'ticket',
                      editar: () async {
                        if (await showDialog<bool>(context: context, builder: (_) => _Editar(e)) ?? false) {
                          refrescar(ref.invalidate);
                          if (context.mounted) avisar(context, 'El ticket quedó corregido.');
                        }
                      },
                      eliminar: ocupado ? null : () => _anular(e),
                    ),
                  ],
                ),
              ),
            if (lista.length > _cuantos)
              Center(
                child: OutlinedButton(onPressed: () => setState(() => _cuantos += 30), child: const Text('Ver más')),
              ),
          ],
        );
      }),
    ],
  );
}

class _Editar extends ConsumerStatefulWidget {
  const _Editar(this.e);
  final Entrada e;

  @override
  ConsumerState<_Editar> createState() => _EstadoEditar();
}

class _EstadoEditar extends ConsumerState<_Editar> with Enviar {
  final _form = GlobalKey<FormState>();
  late final _fila = TextEditingController(text: '${widget.e.butaca.fila}'), _asiento = TextEditingController(text: '${widget.e.butaca.asiento}');
  late final _precio = TextEditingController(text: bs(widget.e.precio).substring(3));
  String? _error;

  @override
  void dispose() {
    for (final t in [_fila, _asiento, _precio]) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    final bien = await enviar(
      () => ref.read(cineProvider).cambiarEntrada(widget.e.id, (fila: int.parse(_fila.text), asiento: int.parse(_asiento.text)), double.parse(_precio.text.replaceAll(',', '.'))),
      siFalla: (e) => _error = e.mensaje,
    );
    if (bien && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final numeros = RegExp(r'\d');
    return AlertDialog(
      title: const Text('Editar ticket'),
      scrollable: true,
      content: SizedBox(
        width: 360,
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${widget.e.titulo}, ${widget.e.sala}\n${inicial(fecha(widget.e.inicio))}, ${hora(widget.e.inicio)}', style: const TextStyle(color: grisClaro, height: 1.4)),
              const SizedBox(height: 20),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  Expanded(
                    child: Campo('Fila', _fila, teclado: TextInputType.number, solo: numeros, maximo: 2, revisar: numeroEntre(1, 20)),
                  ),
                  Expanded(
                    child: Campo('Asiento', _asiento, teclado: TextInputType.number, solo: numeros, maximo: 2, revisar: numeroEntre(1, 20)),
                  ),
                ],
              ),
              Campo(
                'Precio en Bs',
                _precio,
                teclado: const TextInputType.numberWithOptions(decimal: true),
                solo: RegExp(r'[\d.,]'),
                maximo: 8,
                revisar: (t) => RegExp(r'^\d{1,5}([.,]\d{1,2})?$').hasMatch(t) ? null : 'Por ejemplo: 45 o 22,50.',
              ),
              if (_error != null) Text(_error!, style: const TextStyle(color: rojoClaro)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        BotonEnviar('Guardar', _guardar, ocupado: ocupado),
      ],
    );
  }
}

/// Lo que opinan los clientes, sin decir quién es cada uno.
class Satisfaccion extends ConsumerStatefulWidget {
  const Satisfaccion({super.key});

  @override
  ConsumerState<Satisfaccion> createState() => _Satisfaccion();
}

class _Satisfaccion extends ConsumerState<Satisfaccion> {
  int? _pelicula, _puntos;
  bool _recientes = true;

  @override
  Widget build(BuildContext context) => Pagina(
    titulo: 'Satisfacción del Cliente',
    children: [
      Cargado(opinionesProvider, (todas) {
        if (todas.isEmpty) return const Vacio('Todavía nadie calificó una película.', icono: Icons.star_outline);
        final titulos = {for (final o in todas) o.pelicula: o.titulo};
        final deLaPelicula = todas.where((o) => _pelicula == null || o.pelicula == _pelicula).toList();
        var lista = deLaPelicula.where((o) => _puntos == null || o.puntos == _puntos).toList();
        if (!_recientes) lista = lista.reversed.toList();
        final promedio = deLaPelicula.isEmpty ? 0.0 : deLaPelicula.fold(0, (s, o) => s + o.puntos) / deLaPelicula.length;
        final filtros = [
          DropdownButtonFormField<int?>(
            key: ValueKey('p$_pelicula'),
            initialValue: _pelicula,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Película'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Mostrar todo')),
              for (final MapEntry(key: id, value: t) in titulos.entries)
                DropdownMenuItem(
                  value: id,
                  child: Text(t, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) => setState(() => _pelicula = v),
          ),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: DropdownButtonFormField<int?>(
                  key: ValueKey('n$_puntos'),
                  initialValue: _puntos,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Puntos'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Todos')),
                    for (var n = 5; n >= 1; n--) DropdownMenuItem(value: n, child: Text('$n de 5')),
                  ],
                  onChanged: (v) => setState(() => _puntos = v),
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _recientes = !_recientes),
                icon: Icon(_recientes ? Icons.arrow_downward : Icons.arrow_upward, size: 18),
                label: Text(_recientes ? 'Más reciente' : 'Más antiguo'),
              ),
              IconButton(
                tooltip: 'Limpiar los filtros',
                onPressed: () => setState(() {
                  _pelicula = _puntos = null;
                  _recientes = true;
                }),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (esAncha(context)) Row(spacing: 12, children: [for (final f in filtros) Expanded(child: f)]) else Column(spacing: 14, children: filtros),
            const SizedBox(height: 20),
            Tarjeta(
              child: Row(
                spacing: 20,
                children: [
                  Text(
                    promedio.toStringAsFixed(1).replaceAll('.', ','),
                    style: const TextStyle(color: noche, fontSize: 44, fontWeight: FontWeight.w700, height: 1.1),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Nombre(_pelicula == null ? 'Promedio de todas las películas' : 'Promedio de «${titulos[_pelicula]}»'),
                        Text('Sobre 5, con ${deLaPelicula.length} ${deLaPelicula.length == 1 ? 'calificación' : 'calificaciones'}'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (lista.isEmpty) const Vacio('No hay calificaciones con esos filtros.', icono: Icons.star_outline),
            for (final o in lista)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: Text(o.titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${inicial(fecha(o.cuando))}, ${hora(o.cuando)}', style: const TextStyle(color: grisClaro)),
                trailing: Estrellas(o.puntos),
              ),
          ],
        );
      }),
    ],
  );
}
