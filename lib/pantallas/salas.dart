import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../estado.dart';
import '../estilo.dart';
import '../marco.dart';
import '../modelos.dart';
import '../piezas.dart';
import 'funcion.dart';

/// Agregar o editar una sala, viendo cómo queda.
class FormularioSala extends ConsumerStatefulWidget {
  const FormularioSala({super.key, this.antes});
  final Sala? antes;

  @override
  ConsumerState<FormularioSala> createState() => _FormularioSala();
}

class _FormularioSala extends ConsumerState<FormularioSala> with Enviar {
  final _form = GlobalKey<FormState>();
  late final _nombre = TextEditingController(text: widget.antes?.nombre);
  late final _filas = TextEditingController(text: '${widget.antes?.filas ?? 8}'), _columnas = TextEditingController(text: '${widget.antes?.columnas ?? 10}');
  late String _tipo = widget.antes?.tipo ?? '2D';

  @override
  void dispose() {
    for (final c in [_nombre, _filas, _columnas]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    final sala = Sala(id: widget.antes?.id ?? 0, nombre: _nombre.text.trim(), tipo: _tipo, filas: int.parse(_filas.text), columnas: int.parse(_columnas.text));
    if (await enviar(() => ref.read(cineProvider).guardarSala(sala)) && mounted) {
      refrescar(ref.invalidate);
      avisar(context, '${sala.nombre} quedó guardada.');
      context.go('/opciones/salas');
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = int.tryParse(_filas.text) ?? 0, c = int.tryParse(_columnas.text) ?? 0;
    Widget numero(String nombre, TextEditingController t) => Expanded(
      child: Campo(nombre, t, maximo: 2, teclado: TextInputType.number, solo: RegExp(r'\d'), revisar: numeroEntre(1, 20), alCambiar: (_) => setState(() {})),
    );
    return Pagina(
      titulo: widget.antes == null ? 'Agregar Sala' : 'Editar Sala',
      ancho: 640,
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Campo('Nombre de la sala', _nombre, maximo: 30),
              DropdownButtonFormField(
                initialValue: _tipo,
                decoration: const InputDecoration(labelText: 'Tipo de sala'),
                items: [for (final MapEntry(key: t, value: p) in precios.entries) DropdownMenuItem(value: t, child: Text('$t · ${bs(p)}'))],
                onChanged: (t) => _tipo = t!,
              ),
              const SizedBox(height: 16),
              Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [numero('Número de filas', _filas), numero('Número de columnas', _columnas)]),
              if (f >= 1 && f <= 20 && c >= 1 && c <= 20) ...[
                Text(
                  'Así queda, con ${f * c} butacas:',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: grisClaro),
                ),
                const SizedBox(height: 12),
                PlanoSala(f, c),
                const SizedBox(height: 24),
              ],
              BotonEnviar(widget.antes == null ? 'Crear Sala' : 'Guardar', _guardar, ocupado: ocupado),
            ],
          ),
        ),
      ],
    );
  }
}

class EditarSala extends StatelessWidget {
  const EditarSala(this.id, {super.key});
  final int id;

  @override
  Widget build(BuildContext context) => Marco(
    opcion: Opcion.salas,
    conMenu: true,
    child: Cargado(salasProvider, (lista) {
      final s = lista.where((s) => s.id == id).firstOrNull;
      return s == null ? const Vacio('Esa sala ya no está.') : FormularioSala(key: ValueKey(id), antes: s);
    }),
  );
}

class ListaSalas extends ConsumerStatefulWidget {
  const ListaSalas({super.key});

  @override
  ConsumerState<ListaSalas> createState() => _ListaSalas();
}

class _ListaSalas extends ConsumerState<ListaSalas> with Enviar {
  List<String> _f = ['', ''];

  Future<void> _eliminar(Sala s) async {
    if (!await preguntar(context, 'Eliminar sala', 'Se borra ${s.nombre} con las funciones que tenga en la cartelera.', 'Eliminar')) return;
    if (await enviar(() => ref.read(cineProvider).borrarSala(s.id)) && mounted) avisar(context, 'Se eliminó ${s.nombre}.');
    refrescar(ref.invalidate);
  }

  @override
  Widget build(BuildContext context) => Pagina(
    titulo: 'Salas Registradas',
    children: [
      Filtros(const ['Nombre', 'Tipo'], (f) => setState(() => _f = f)),
      Cargado(salasProvider, (todas) {
        final lista = [
          for (final s in todas)
            if (s.nombre.toLowerCase().contains(_f[0]) && s.tipo.toLowerCase().contains(_f[1])) s,
        ];
        if (lista.isEmpty) return const Vacio('No hay salas con esa búsqueda.', icono: Icons.meeting_room_outlined);
        return Column(
          spacing: 14,
          children: [
            for (final s in lista)
              Tarjeta(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 16,
                  children: [
                    SizedBox(
                      width: 132,
                      height: 120,
                      child: FittedBox(child: PlanoSala(s.filas, s.columnas, libre: gris, enPapel: true, lado: 24)),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [Nombre(s.nombre), Text('Tipo: ${s.tipo}\n${s.filas} filas × ${s.columnas}\n${s.butacas} butacas\nEntrada: ${bs(precios[s.tipo]!)}')],
                      ),
                    ),
                    Column(
                      children: [
                        IconButton(
                          tooltip: 'Editar ${s.nombre}',
                          onPressed: () => context.push('/editar-sala/${s.id}'),
                          icon: const Icon(Icons.edit, color: azul),
                        ),
                        IconButton(
                          tooltip: 'Eliminar ${s.nombre}',
                          onPressed: ocupado ? null : () => _eliminar(s),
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
