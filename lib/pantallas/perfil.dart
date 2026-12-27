import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../estado.dart';
import '../estilo.dart';
import '../modelos.dart';
import '../piezas.dart';

class Perfil extends ConsumerWidget {
  const Perfil({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final yo = ref.watch(yoProvider);
    if (yo == null) return const SizedBox();
    return Pagina(
      titulo: 'Perfil',
      ancho: 520,
      children: [
        Center(child: Avatar(yo, radio: 56)),
        const SizedBox(height: 32),
        const Text('Información de cuenta', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        for (final (icono, nombre, valor) in [
          (Icons.person, 'Nombre', yo.nombre),
          (Icons.mail, 'Correo', yo.correo),
          (Icons.phone_android, 'Teléfono', yo.telefono),
          (Icons.home, 'Dirección', yo.direccion),
          if (yo.esPersonal) ...[(Icons.badge, 'Carnet de identidad', yo.ci), (Icons.work, 'Cargo', yo.rol.nombre)],
        ])
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(icono, size: 32, color: grisClaro),
            title: Text(nombre, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(valor.isEmpty ? 'Sin completar' : valor, style: const TextStyle(color: grisClaro, fontSize: 15)),
          ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton(onPressed: () => context.go('/opciones/editar'), child: const Text('Editar perfil')),
            OutlinedButton(onPressed: () => context.push('/clave'), child: const Text('Cambiar contraseña')),
          ],
        ),
      ],
    );
  }
}

class EditarPerfil extends ConsumerStatefulWidget {
  const EditarPerfil({super.key});

  @override
  ConsumerState<EditarPerfil> createState() => _EditarPerfil();
}

class _EditarPerfil extends ConsumerState<EditarPerfil> with Enviar {
  late final yo = ref.read(yoProvider)!;
  final _form = GlobalKey<FormState>();
  late final _nombre = TextEditingController(text: yo.nombre), _telefono = TextEditingController(text: yo.telefono), _direccion = TextEditingController(text: yo.direccion);
  Uint8List? _foto;

  @override
  void dispose() {
    for (final c in [_nombre, _telefono, _direccion]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    final bien = await enviar(
      () => ref.read(sesionProvider.notifier).cambiar((c) async {
        final cuenta = await c.cambiarPerfil(_nombre.text.trim(), _telefono.text.trim(), _direccion.text.trim());
        return _foto == null ? cuenta : c.ponerFoto(_foto!);
      }),
    );
    if (bien && mounted) {
      avisar(context, 'Tu perfil quedó guardado.');
      context.go('/opciones/perfil');
    }
  }

  @override
  Widget build(BuildContext context) => Pagina(
    titulo: 'Editar Perfil',
    ancho: 440,
    children: [
      Center(child: Avatar(yo, radio: 56, nueva: _foto)),
      Center(
        child: TextButton.icon(
          onPressed: () async {
            final f = await elegirImagen(context, 400);
            if (f != null && mounted) setState(() => _foto = f);
          },
          icon: const Icon(Icons.photo_camera),
          label: const Text('Cambiar foto'),
        ),
      ),
      const SizedBox(height: 16),
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Campo('Nombre', _nombre, maximo: 40, revisar: (t) => t.length < 2 ? 'Escribe tu nombre.' : null, sugerencias: const [AutofillHints.name]),
            Campo('Teléfono', _telefono, opcional: true, maximo: 15, teclado: TextInputType.phone, solo: RegExp(r'[\d+ ]')),
            Campo('Dirección', _direccion, opcional: true, maximo: 60),
            BotonEnviar('Guardar', _guardar, ocupado: ocupado),
          ],
        ),
      ),
    ],
  );
}

/// Los tickets comprados, juntos por función, y las estrellas de las películas vistas.
class Historial extends ConsumerStatefulWidget {
  const Historial({super.key});

  @override
  ConsumerState<Historial> createState() => _Historial();
}

class _Historial extends ConsumerState<Historial> with Enviar {
  Future<void> _calificar(Entrada e, int puntos) async {
    if (await enviar(() => ref.read(cineProvider).opinar(e.pelicula, puntos))) {
      refrescar(ref.invalidate);
      if (mounted) avisar(context, 'Le pusiste $puntos de 5 a «${e.titulo}».');
    }
  }

  @override
  Widget build(BuildContext context) => Pagina(
    titulo: 'Mis Tickets',
    ancho: 640,
    children: [
      Cargado(misEntradasProvider, (entradas) {
        if (entradas.isEmpty) return Vacio('Todavía no compraste ningún ticket.', icono: Icons.confirmation_number_outlined, accion: ('Ver cartelera', () => context.go('/')));
        final grupos = <int, List<Entrada>>{};
        for (final e in entradas) {
          (grupos[e.funcion] ??= []).add(e);
        }
        final pelis = {for (final p in ref.watch(peliculasProvider).valueOrNull ?? <Pelicula>[]) p.id: p};
        final porVer = grupos.values.where((g) => !g.first.vista).toList().reversed, vistos = grupos.values.where((g) => g.first.vista);
        Widget seccion(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 12, top: 4),
          child: Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        );
        Widget ticket(List<Entrada> g) =>
            Padding(padding: const EdgeInsets.only(bottom: 16), child: _Ticket(g, pelis[g.first.pelicula], g.first.vista && !ocupado ? (n) => _calificar(g.first, n) : null));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (porVer.isNotEmpty) ...[seccion('Por ver'), ...porVer.map(ticket)],
            if (vistos.isNotEmpty) ...[seccion('Ya vistas'), ...vistos.map(ticket)],
          ],
        );
      }),
    ],
  );
}

class _Ticket extends StatelessWidget {
  const _Ticket(this.entradas, this.pelicula, this.calificar);
  final List<Entrada> entradas;
  final Pelicula? pelicula;
  final ValueChanged<int>? calificar;
  static const _talon = 92.0;

  @override
  Widget build(BuildContext context) {
    final e = entradas.first, filas = <int, List<int>>{};
    for (final x in entradas) {
      (filas[x.butaca.fila] ??= []).add(x.butaca.asiento);
    }
    return PhysicalShape(
      clipper: const _Borde(_talon),
      clipBehavior: Clip.antiAlias,
      color: papel,
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: gris, height: 1.45),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 14,
                        children: [
                          if (pelicula != null) Afiche(pelicula!, ancho: 66, radio: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Nombre(e.titulo),
                                Text('${inicial(fecha(e.inicio))}, ${hora(e.inicio)}'),
                                for (final MapEntry(key: f, value: a) in filas.entries) Text('Fila $f, ${a.length == 1 ? 'asiento' : 'asientos'} ${a.join(', ')}'),
                                Text(bs(entradas.fold<double>(0, (s, x) => s + x.precio))),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (e.vista) ...[
                        const SizedBox(height: 12),
                        Text(
                          e.puntos == null ? '¿Qué te pareció?' : 'Tu calificación',
                          style: const TextStyle(color: noche, fontWeight: FontWeight.w700),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Estrellas(e.puntos ?? 0, alElegir: calificar ?? (_) {}, lado: 28),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              CustomPaint(
                foregroundPainter: const _Puntos(),
                child: Container(
                  width: _talon,
                  color: e.vista ? const Color(0xFFDCDAE3) : oro,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(8),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${entradas.length}\n',
                          style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700, height: 1.1),
                        ),
                        TextSpan(text: entradas.length == 1 ? 'ticket\n' : 'tickets\n'),
                        TextSpan(
                          text: e.sala,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: noche),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Un ticket con las muescas por donde se corta el talón.
class _Borde extends CustomClipper<Path> {
  const _Borde(this.talon);
  final double talon;

  @override
  Path getClip(Size s) => Path.combine(
    PathOperation.difference,
    Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(14))),
    Path()
      ..addOval(Rect.fromCircle(center: Offset(s.width - talon, 0), radius: 10))
      ..addOval(Rect.fromCircle(center: Offset(s.width - talon, s.height), radius: 10)),
  );

  @override
  bool shouldReclip(_Borde o) => o.talon != talon;
}

class _Puntos extends CustomPainter {
  const _Puntos();

  @override
  void paint(Canvas canvas, Size s) {
    for (var y = 16.0; y < s.height - 12; y += 9) {
      canvas.drawCircle(Offset(0, y), 1.6, Paint()..color = noche);
    }
  }

  @override
  bool shouldRepaint(_Puntos o) => false;
}
