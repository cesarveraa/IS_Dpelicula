import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../estado.dart';
import '../modelos.dart';
import '../piezas.dart';
import 'entrar.dart';

class RegistrarEmpleado extends ConsumerStatefulWidget {
  const RegistrarEmpleado({super.key});

  @override
  ConsumerState<RegistrarEmpleado> createState() => _RegistrarEmpleado();
}

class _RegistrarEmpleado extends ConsumerState<RegistrarEmpleado> with Enviar {
  static const _extensiones = ['LP', 'CB', 'SC', 'OR', 'PT', 'CH', 'TJ', 'BE', 'PD'];
  final _form = GlobalKey<FormState>(), _nombre = TextEditingController(), _correo = TextEditingController(), _telefono = TextEditingController();
  final _ci = TextEditingController(), _direccion = TextEditingController();
  String _extension = 'LP';
  Rol _rol = Rol.empleado;

  @override
  void dispose() {
    for (final c in [_nombre, _correo, _telefono, _ci, _direccion]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _registrar() async {
    if (!_form.currentState!.validate()) return;
    final correo = _correo.text.trim();
    final bien = await enviar(
      () => ref
          .read(cineProvider)
          .registrarEmpleado(correo: correo, nombre: _nombre.text.trim(), ci: '${_ci.text.trim()} $_extension', telefono: _telefono.text.trim(), direccion: _direccion.text.trim(), rol: _rol),
    );
    if (!bien || !mounted) return;
    refrescar(ref.invalidate);
    _form.currentState!.reset();
    for (final c in [_nombre, _correo, _telefono, _ci, _direccion]) {
      c.clear();
    }
    avisar(context, 'Su contraseña temporal va a $correo.');
  }

  @override
  Widget build(BuildContext context) => Pagina(
    titulo: 'Registrar Empleado',
    ancho: 440,
    children: [
      const Buzon(),
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Campo('Nombre', _nombre, maximo: 40, revisar: (t) => t.length < 2 ? 'Escribe el nombre completo.' : null),
            Campo('Correo', _correo, revisar: revisarCorreo, teclado: TextInputType.emailAddress),
            Campo('Teléfono', _telefono, maximo: 15, teclado: TextInputType.phone, solo: RegExp(r'[\d+ ]')),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Expanded(
                  child: Campo('Carnet de identidad', _ci, maximo: 10, teclado: TextInputType.number, solo: RegExp(r'\d'), revisar: (t) => t.length < 5 ? 'Está incompleto.' : null),
                ),
                SizedBox(
                  width: 112,
                  child: DropdownButtonFormField(
                    initialValue: _extension,
                    decoration: const InputDecoration(labelText: 'Extensión'),
                    items: [for (final e in _extensiones) DropdownMenuItem(value: e, child: Text(e))],
                    onChanged: (e) => _extension = e!,
                  ),
                ),
              ],
            ),
            DropdownButtonFormField(
              initialValue: _rol,
              decoration: const InputDecoration(labelText: 'Cargo'),
              items: [
                for (final r in [Rol.empleado, Rol.admin]) DropdownMenuItem(value: r, child: Text(r.nombre)),
              ],
              onChanged: (r) => _rol = r!,
            ),
            const SizedBox(height: 16),
            Campo('Dirección', _direccion, maximo: 60, opcional: true),
            BotonEnviar('Registrar', _registrar, ocupado: ocupado),
          ],
        ),
      ),
    ],
  );
}

/// El control de empleados o el de clientes.
class Personas extends ConsumerStatefulWidget {
  const Personas({super.key, required this.personal});
  final bool personal;

  @override
  ConsumerState<Personas> createState() => _Personas();
}

class _Personas extends ConsumerState<Personas> with Enviar {
  List<String> _f = ['', '', ''];

  Future<void> _editar(Cuenta c) async {
    if (await showDialog<bool>(context: context, builder: (_) => _EditarCuenta(c)) ?? false) {
      refrescar(ref.invalidate);
      // Si me cambié a mí, también cambia mi sesión.
      if (c.id == ref.read(yoProvider)?.id) ref.invalidate(sesionProvider);
      if (mounted) avisar(context, 'Los datos quedaron guardados.');
    }
  }

  Future<void> _eliminar(Cuenta c) async {
    if (!await preguntar(context, 'Eliminar cuenta', '${c.visible} ya no va a poder entrar con ${c.correo}.', 'Eliminar')) return;
    if (await enviar(() => ref.read(cineProvider).borrarCuenta(c.id)) && mounted) avisar(context, 'La cuenta se eliminó.');
    refrescar(ref.invalidate);
  }

  @override
  Widget build(BuildContext context) => Pagina(
    titulo: widget.personal ? 'Control de Empleados' : 'Control de Clientes',
    children: [
      Filtros(widget.personal ? const ['Nombre', 'Carnet', 'Correo'] : const ['Nombre', 'Teléfono', 'Correo'], (f) => setState(() => _f = f)),
      Cargado(cuentasProvider, (todas) {
        final yo = ref.watch(yoProvider)?.id;
        final lista = [
          for (final c in todas)
            if (c.esPersonal == widget.personal && c.nombre.toLowerCase().contains(_f[0]) && (widget.personal ? c.ci : c.telefono).toLowerCase().contains(_f[1]) && c.correo.contains(_f[2])) c,
        ];
        if (lista.isEmpty) return const Vacio('No hay nadie con esa búsqueda.', icono: Icons.person_search);
        return Column(
          spacing: 14,
          children: [
            for (final c in lista)
              Tarjeta(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 14,
                  children: [
                    Avatar(c, radio: 22),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Nombre(c.nombre.isEmpty ? 'Sin nombre' : c.nombre),
                          Text(c.correo),
                          for (final (n, v) in [if (widget.personal) ('Carnet', c.ci), ('Teléfono', c.telefono), ('Dirección', c.direccion), if (widget.personal) ('Cargo', c.rol.nombre)])
                            if (v.isNotEmpty) Text('$n: $v'),
                        ],
                      ),
                    ),
                    Acciones(que: c.visible, editar: () => _editar(c), eliminar: ocupado || c.id == yo ? null : () => _eliminar(c)),
                  ],
                ),
              ),
          ],
        );
      }),
    ],
  );
}

class _EditarCuenta extends ConsumerStatefulWidget {
  const _EditarCuenta(this.cuenta);
  final Cuenta cuenta;

  @override
  ConsumerState<_EditarCuenta> createState() => _EstadoEditarCuenta();
}

class _EstadoEditarCuenta extends ConsumerState<_EditarCuenta> with Enviar {
  late final c = widget.cuenta;
  final _form = GlobalKey<FormState>();
  late final _nombre = TextEditingController(text: c.nombre), _telefono = TextEditingController(text: c.telefono), _direccion = TextEditingController(text: c.direccion);
  late Rol _rol = c.rol;
  String? _error;

  @override
  void dispose() {
    for (final t in [_nombre, _telefono, _direccion]) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    final bien = await enviar(
      () => ref.read(cineProvider).cambiarCuenta(c.id, nombre: _nombre.text.trim(), telefono: _telefono.text.trim(), direccion: _direccion.text.trim(), rol: _rol),
      siFalla: (e) => _error = e.mensaje,
    );
    if (bien && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(c.correo),
    scrollable: true,
    content: SizedBox(
      width: 400,
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            Campo('Nombre', _nombre, maximo: 40, revisar: (t) => t.length < 2 ? 'Escribe el nombre completo.' : null),
            Campo('Teléfono', _telefono, opcional: true, maximo: 15, teclado: TextInputType.phone, solo: RegExp(r'[\d+ ]')),
            Campo('Dirección', _direccion, opcional: true, maximo: 60),
            DropdownButtonFormField(
              initialValue: _rol,
              decoration: const InputDecoration(labelText: 'Rol'),
              items: [for (final r in Rol.values) DropdownMenuItem(value: r, child: Text(r.nombre))],
              onChanged: (r) => _rol = r!,
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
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
