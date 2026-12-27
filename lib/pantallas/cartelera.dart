import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../estado.dart';
import '../estilo.dart';
import '../marco.dart';
import '../modelos.dart';
import '../piezas.dart';
import '../reparto.dart';

/// Armar la cartelera: se arrastra cada película a una sala y una hora, o se toca el casillero para elegirla.
class CrearCartelera extends ConsumerStatefulWidget {
  const CrearCartelera({super.key});

  @override
  ConsumerState<CrearCartelera> createState() => _CrearCartelera();
}

class _CrearCartelera extends ConsumerState<CrearCartelera> with Enviar {
  late final _hoy = _dia(ref.read(relojProvider)());
  late DateTime _desde = DateTime(_hoy.year, _hoy.month, _hoy.day + 1);
  int _dias = 7;
  bool _empezo = false;

  static DateTime _dia(DateTime d) => DateTime(d.year, d.month, d.day);

  /// La primera vez se ve lo que ya está programado para ese día.
  void _empezar(List<Funcion> funciones, Reparto r) {
    if (_empezo) return;
    _empezo = true;
    final b = ref.read(borradorProvider);
    if (b.celdas.isNotEmpty) return;
    final ids = {for (final p in r.peliculas) p.id};
    final antes = [
      for (final f in funciones)
        if (mismoDia(f.inicio, _desde) && r.horas.contains(hora(f.inicio)) && ids.contains(f.pelicula)) Celda(f.pelicula, f.sala, hora(f.inicio)),
    ];
    WidgetsBinding.instance.addPostFrameCallback((_) => b.todo(antes));
  }

  Future<void> _guardar(Reparto r) async {
    // Se guarda solo lo que se ve: una sala o una película que ya no está no cuenta.
    final salas = {for (final s in r.salas) s.id}, pelis = {for (final p in r.peliculas) p.id};
    final celdas = ref.read(borradorProvider).lista.where((c) => salas.contains(c.sala) && pelis.contains(c.pelicula) && r.horas.contains(c.hora)).toList();
    if (celdas.isEmpty) return avisar(context, 'Pon por lo menos una película en la cartelera.', mal: true);
    final hasta = _desde.add(Duration(days: _dias - 1));
    final si = await preguntar(
      context,
      'Guardar la cartelera',
      'Son ${celdas.length} funciones por día, ${_dias == 1 ? 'el ${fecha(_desde)}' : 'del ${fecha(_desde)} al ${fecha(hasta)}'}. '
          'Reemplaza lo que hay en esas fechas, menos las funciones que ya vendieron entradas.',
      'Guardar',
    );
    if (!si) return;
    late ({int creadas, int saltadas}) q;
    final bien = await enviar(() async => q = await ref.read(cineProvider).guardarCartelera(_desde, _dias, celdas));
    refrescar(ref.invalidate);
    if (!bien || !mounted) return;
    avisar(context, 'Se guardaron ${q.creadas} funciones.${q.saltadas == 0 ? '' : ' Otras ${q.saltadas} no entraron porque su sala ya tiene una función con entradas vendidas.'}');
    context.go('/opciones/horario');
  }

  Future<void> _elegir(Reparto r, String h, Sala s) async {
    final b = ref.read(borradorProvider), puesta = b.celdas[(h, s.id)];
    final id = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * .7),
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('${s.nombre}, $h', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
              ),
              for (final p in r.peliculas)
                ListTile(
                  leading: Afiche(p, ancho: 34, radio: 4),
                  title: Text(p.titulo),
                  subtitle: Text(duracion(p.minutos)),
                  trailing: p.id == puesta ? const Icon(Icons.check, color: oro) : null,
                  onTap: () => Navigator.pop(c, p.id),
                ),
              if (puesta != null)
                ListTile(
                  leading: const Icon(Icons.close, color: rojoClaro),
                  title: const Text('Dejar vacío'),
                  onTap: () => Navigator.pop(c, 0),
                ),
            ],
          ),
        ),
      ),
    );
    if (id != null) b.poner(h, s.id, id == 0 ? null : id);
  }

  Widget _casillero(Reparto r, String h, Sala s, double ancho) {
    final b = ref.watch(borradorProvider), p = r.peliculas.where((p) => p.id == b.celdas[(h, s.id)]).firstOrNull;
    return Padding(
      padding: const EdgeInsets.all(4),
      child: DragTarget<int>(
        onAcceptWithDetails: (d) => b.poner(h, s.id, d.data),
        builder: (_, encima, _) => Semantics(
          button: true,
          label: '${s.nombre}, $h, ${p?.titulo ?? 'vacío'}',
          excludeSemantics: true,
          child: Material(
            color: encima.isNotEmpty ? oro.withValues(alpha: .3) : nocheClara,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: encima.isNotEmpty ? oro : const Color(0xFF55556A)),
            ),
            child: InkWell(
              key: ValueKey('$h-${s.id}'),
              onTap: () => _elegir(r, h, s),
              child: SizedBox(
                width: ancho - 8,
                height: 128,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (p != null) Afiche(p, radio: 0),
                    if (p == null) const Icon(Icons.add, color: Color(0xFF77778A)),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        width: double.infinity,
                        color: p == null ? null : noche.withValues(alpha: .88),
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Text(
                          h,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontWeight: FontWeight.w700, color: p == null ? grisClaro : Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _arrastrable(Pelicula p, double ancho, bool dedo) {
    final afiche = Afiche(p, ancho: ancho, radio: 8);
    final ficha = SizedBox(
      width: ancho,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          afiche,
          Text('${p.titulo}\n${duracion(p.minutos)}', maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, height: 1.3)),
        ],
      ),
    );
    final volando = Opacity(
      opacity: .85,
      child: Material(color: Colors.transparent, child: afiche),
    );
    // Con el dedo hay que mantener apretado: si no, no se podría desplazar la lista.
    return dedo
        ? LongPressDraggable(data: p.id, delay: const Duration(milliseconds: 200), feedback: volando, child: ficha)
        : MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: Draggable(data: p.id, feedback: volando, child: ficha),
          );
  }

  @override
  Widget build(BuildContext context) => Cargado(
    repartoProvider,
    (r) => Cargado(funcionesProvider, (funciones) {
      if (r == null) {
        return const Pagina(titulo: 'Crear Cartelera', children: [Vacio('Hace falta por lo menos una sala y una película en cartelera.')]);
      }
      _empezar(funciones, r);
      final grande = esAncha(context), b = ref.read(borradorProvider);
      return Pagina(
        titulo: 'Crear Cartelera',
        ancho: 1200,
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: () async {
                  final d = await showDatePicker(context: context, initialDate: _desde, firstDate: _hoy, lastDate: _hoy.add(const Duration(days: 60)), helpText: 'Desde qué día');
                  if (d != null) setState(() => _desde = d);
                },
                icon: const Icon(Icons.event),
                label: Text('Desde ${cuando(_desde, _hoy).toLowerCase()}'),
              ),
              DropdownButton(
                value: _dias,
                underline: const SizedBox(),
                items: [
                  for (final n in [1, 3, 7, 14]) DropdownMenuItem(value: n, child: Text(n == 1 ? 'un día' : '$n días')),
                ],
                onChanged: (n) => setState(() => _dias = n!),
              ),
              IconButton(
                tooltip: 'Limpiar',
                onPressed: () => b.todo(const []),
                icon: const Icon(Icons.refresh, color: oro),
              ),
              OutlinedButton.icon(onPressed: () => b.todo(r.celdas), icon: const Icon(Icons.auto_awesome_motion), label: const Text('Llenar solo')),
              OutlinedButton.icon(onPressed: () => context.push('/calculos'), icon: const Icon(Icons.calculate), label: const Text('Ver cálculos')),
              BotonEnviar('Guardar', () => _guardar(r), ocupado: ocupado),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            grande ? 'Arrastra una película a una sala y una hora, o toca el casillero.' : 'Toca un casillero para elegir la película, o mantén apretado un afiche y arrástralo.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: grisClaro),
          ),
          const SizedBox(height: 16),
          if (!grande) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [for (final p in r.peliculas) _arrastrable(p, 78, true)]),
            ),
            const SizedBox(height: 16),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (grande) SizedBox(width: 236, child: Wrap(spacing: 12, runSpacing: 14, children: [for (final p in r.peliculas) _arrastrable(p, 104, false)])),
              Expanded(
                child: LayoutBuilder(
                  builder: (_, c) {
                    final ancho = (c.maxWidth / r.salas.length).clamp(grande ? 116.0 : 96.0, 240.0);
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final s in r.salas)
                            SizedBox(
                              width: ancho,
                              child: Column(
                                children: [
                                  Text(
                                    s.nombre,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    '${s.tipo}\n${s.butacas} butacas',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: grisClaro, fontSize: 12.5),
                                  ),
                                  const SizedBox(height: 6),
                                  for (final h in r.horas) _casillero(r, h, s, ancho),
                                ],
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      );
    }),
  );
}

/// Cómo se decidió la cartelera que se llena sola.
class Calculos extends StatelessWidget {
  const Calculos({super.key});

  @override
  Widget build(BuildContext context) => Marco(
    opcion: Opcion.cartelera,
    conMenu: true,
    child: Cargado(repartoProvider, (r) {
      if (r == null) return const Pagina(titulo: 'Cálculos', children: [Vacio('Hace falta por lo menos una sala y una película en cartelera.')]);
      final total = r.peliculas.fold(0, (s, p) => s + p.taquilla), antes = r.publicoDe(r.inicial), ahora = r.publicoDe(r.mejor);
      Widget paso(String titulo, String texto) => Padding(
        padding: const EdgeInsets.only(top: 28, bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Text(titulo, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
            Text(texto, style: const TextStyle(color: grisClaro, height: 1.45, fontSize: 15)),
          ],
        ),
      );
      return Pagina(
        titulo: 'Cálculos de la Cartelera',
        ancho: 1000,
        children: [
          const Text(
            'La cartelera se llena sola resolviendo un problema de transporte: las películas ofrecen funciones, cada sala a cada hora pide una, y se busca el reparto con más público.',
            style: TextStyle(height: 1.45, fontSize: 16),
          ),
          paso('Funciones por película', 'Hay ${r.horas.length * r.salas.length} lugares por día. Se reparten según la taquilla, con una función por lo menos para cada película.'),
          Tarjeta(
            child: Column(
              children: [
                for (final (i, p) in r.peliculas.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: Text(
                            p.titulo,
                            style: const TextStyle(color: noche, fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text('${total == 0 ? 0 : (p.taquilla * 100 / total).round()} % de la taquilla'),
                        SizedBox(
                          width: 24,
                          child: Text(
                            '${r.funciones[i]}',
                            textAlign: TextAlign.right,
                            style: const TextStyle(color: noche, fontWeight: FontWeight.w700, fontSize: 16),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          paso(
            'Público esperado',
            'Cuánta gente iría a cada función. Sube con la taquilla de la película y con la hora, y no pasa de las butacas de la sala. Son estimaciones simples, no un pronóstico.',
          ),
          _Matriz(r, null),
          paso('Solución inicial: esquina noroeste', 'Se llenan los lugares en orden, empezando por la primera película. Junta $antes personas.'),
          _Matriz(r, r.inicial),
          paso(
            'Mejor solución: multiplicadores',
            r.pasos == 0
                ? 'La solución inicial ya era la mejor.'
                : 'Se cambian lugares mientras el público aumente. Después de ${r.pasos} cambios junta $ahora personas, ${ahora - antes} más, y ningún otro reparto junta más.',
          ),
          _Matriz(r, r.mejor),
          paso('El reparto como grafo', 'A la izquierda las películas, a la derecha cada hora. El número es cuántas funciones tiene la película a esa hora.'),
          Tarjeta(
            child: SizedBox(height: 60.0 * [r.peliculas.length, r.horas.length].reduce((a, b) => a > b ? a : b), child: _Grafo(r)),
          ),
        ],
      );
    }),
  );
}

/// La matriz de películas por lugar. Con [reparto], pinta los lugares que le tocan a cada una.
class _Matriz extends StatelessWidget {
  const _Matriz(this.r, this.reparto);
  final Reparto r;
  final List<List<int>>? reparto;

  @override
  Widget build(BuildContext context) {
    const lado = 40.0, borde = BorderSide(color: Color(0xFFDCDAE3));
    final tope = r.publico.expand((f) => f).fold(1, (a, b) => a > b ? a : b);
    Widget celda(String t, {double ancho = lado, Color? fondo, bool fuerte = false, Color color = noche}) => Container(
      width: ancho,
      height: 34,
      padding: EdgeInsets.only(left: ancho == 128 ? 12 : 0),
      alignment: ancho == 128 ? Alignment.centerLeft : Alignment.center,
      decoration: BoxDecoration(
        color: fondo,
        border: const Border(right: borde, bottom: borde),
      ),
      child: Text(
        t,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: color, fontSize: 13, fontWeight: fuerte ? FontWeight.w700 : FontWeight.w400),
      ),
    );
    return Tarjeta(
      relleno: EdgeInsets.zero,
      child: Row(
        children: [
          Column(children: [celda('', ancho: 128), celda('', ancho: 128), for (final p in r.peliculas) celda(p.titulo, ancho: 128, fuerte: true)]),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Column(
                children: [
                  Row(children: [for (final h in r.horas) celda(h, ancho: lado * r.salas.length, fuerte: true)]),
                  Row(
                    children: [
                      for (final _ in r.horas)
                        for (final s in r.salas) celda(s.nombre.replaceFirst('Sala ', 'S'), color: gris),
                    ],
                  ),
                  for (var i = 0; i < r.peliculas.length; i++)
                    Row(
                      children: [
                        for (var j = 0; j < r.publico[i].length; j++)
                          celda(
                            '${r.publico[i][j]}',
                            fondo: reparto == null
                                ? oro.withValues(alpha: r.publico[i][j] / tope * .75)
                                : reparto![i][j] > 0
                                ? oro
                                : null,
                            fuerte: reparto != null && reparto![i][j] > 0,
                            color: reparto == null || reparto![i][j] > 0 ? noche : const Color(0xFF8A8A99),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Grafo extends StatelessWidget {
  const _Grafo(this.r);
  final Reparto r;

  @override
  Widget build(BuildContext context) {
    final salas = r.salas.length;
    final lazos = [
      for (var i = 0; i < r.peliculas.length; i++)
        for (var h = 0; h < r.horas.length; h++)
          if ([for (var s = 0; s < salas; s++) r.mejor[i][h * salas + s]].fold(0, (a, b) => a + b) case final n when n > 0) (i, h, n),
    ];
    Widget nodo(String t, Color c, Color letra) => Expanded(
      child: Center(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(10)),
          child: Text(
            t,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(color: letra, fontWeight: FontWeight.w700, fontSize: 13, height: 1.2),
          ),
        ),
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: 116, child: Column(children: [for (final p in r.peliculas) nodo(p.titulo, noche, Colors.white)])),
        Expanded(
          child: Semantics(
            label: [for (final (i, h, n) in lazos) '${r.peliculas[i].titulo} a las ${r.horas[h]}: $n'].join('. '),
            child: CustomPaint(painter: _Lazos(lazos, r.peliculas.length, r.horas.length)),
          ),
        ),
        SizedBox(width: 62, child: Column(children: [for (final h in r.horas) nodo(h, oro, noche)])),
      ],
    );
  }
}

class _Lazos extends CustomPainter {
  const _Lazos(this.lazos, this.izquierda, this.derecha);
  final List<(int, int, int)> lazos;
  final int izquierda, derecha;

  @override
  void paint(Canvas canvas, Size s) {
    Offset a(int i) => Offset(0, s.height * (i + .5) / izquierda);
    Offset b(int h) => Offset(s.width, s.height * (h + .5) / derecha);
    for (final (i, h, n) in lazos) {
      canvas.drawLine(
        a(i),
        b(h),
        Paint()
          ..color = const Color(0xFFD98E04)
          ..strokeWidth = 1.0 + n,
      );
    }
    for (final (k, (i, h, n)) in lazos.indexed) {
      // Los números van a distintas alturas de la línea para no taparse.
      final c = Offset.lerp(a(i), b(h), const [.16, .36, .64, .84][k % 4])!;
      canvas.drawCircle(c, 10, Paint()..color = papel);
      final t = TextPainter(
        text: TextSpan(
          text: '$n',
          style: const TextStyle(fontFamily: 'Schibsted', color: noche, fontSize: 13, fontWeight: FontWeight.w700),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      t.paint(canvas, c - Offset(t.width / 2, t.height / 2));
    }
  }

  @override
  bool shouldRepaint(_Lazos o) => o.lazos != lazos;
}

/// Las funciones que vienen, para revisarlas.
class Horario extends ConsumerStatefulWidget {
  const Horario({super.key});

  @override
  ConsumerState<Horario> createState() => _Horario();
}

class _Horario extends ConsumerState<Horario> {
  String _f = '';
  int _cuantas = 24;

  @override
  Widget build(BuildContext context) => Pagina(
    titulo: 'Horario Activo',
    children: [
      Filtros(
        const ['Buscar por título de película'],
        (f) => setState(() {
          _f = f[0];
          _cuantas = 24;
        }),
      ),
      Cargado(
        funcionesProvider,
        (funciones) => Cargado(
          peliculasProvider,
          (pelis) => Cargado(salasProvider, (salas) {
            final p = {for (final x in pelis) x.id: x}, s = {for (final x in salas) x.id: x}, ahora = ref.watch(relojProvider)();
            final lista = funciones.where((f) => s.containsKey(f.sala) && (p[f.pelicula]?.titulo.toLowerCase().contains(_f) ?? false)).toList();
            if (lista.isEmpty) return const Vacio('No hay funciones con esa búsqueda.', icono: Icons.event_busy);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                for (final (i, f) in lista.take(_cuantas).indexed) ...[
                  if (i == 0 || !mismoDia(lista[i - 1].inicio, f.inicio))
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('${cuando(f.inicio, ahora)}, ${fecha(f.inicio)}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                    ),
                  Tarjeta(
                    relleno: const EdgeInsets.all(12),
                    alTocar: () => context.push('/funcion/${f.id}'),
                    child: Row(
                      spacing: 14,
                      children: [
                        Afiche(p[f.pelicula]!, ancho: 60, radio: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Nombre(p[f.pelicula]!.titulo),
                              Text('${s[f.sala]!.nombre} · ${f.tipo} · ${bs(f.precio)}'),
                              Text('Vendidas: ${s[f.sala]!.butacas - f.libres} de ${s[f.sala]!.butacas}'),
                            ],
                          ),
                        ),
                        Text(
                          '${hora(f.inicio)}\n${hora(f.fin)}',
                          textAlign: TextAlign.right,
                          style: const TextStyle(color: noche, fontWeight: FontWeight.w700, fontSize: 16),
                        ),
                      ],
                    ),
                  ),
                ],
                if (lista.length > _cuantas)
                  Center(
                    child: OutlinedButton(onPressed: () => setState(() => _cuantas += 24), child: Text('Ver más (quedan ${lista.length - _cuantas})')),
                  ),
              ],
            );
          }),
        ),
      ),
    ],
  );
}
