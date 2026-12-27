import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'estado.dart';
import 'estilo.dart';
import 'local.dart';
import 'modelos.dart';
import 'piezas.dart';

/// Las opciones de la cuenta, en el orden del menú. [desde] es el primer rol que las ve.
enum Opcion {
  perfil('Perfil', Icons.account_circle, Rol.cliente),
  editar('Editar Perfil', Icons.manage_accounts, Rol.cliente),
  historial('Mis Tickets', Icons.history, Rol.cliente),
  panel('Panel de control', Icons.dashboard, Rol.admin),
  empleado('Registrar Empleado', Icons.person_add, Rol.admin),
  pelicula('Registrar Película', Icons.movie_creation, Rol.empleado),
  empleados('Control de Empleados', Icons.supervisor_account, Rol.admin),
  satisfaccion('Satisfacción del Cliente', Icons.theaters, Rol.admin),
  clientes('Control de Clientes', Icons.group, Rol.admin),
  peliculas('Ver Películas', Icons.movie_filter, Rol.empleado),
  sala('Agregar Sala', Icons.add_business, Rol.admin),
  salas('Control de Salas', Icons.meeting_room, Rol.admin),
  cartelera('Crear Cartelera', Icons.add_to_photos, Rol.admin),
  horario('Cartelera Actual', Icons.schedule, Rol.empleado),
  tickets('Tickets Registrados', Icons.confirmation_number, Rol.empleado);

  const Opcion(this.nombre, this.icono, this.desde);
  final String nombre;
  final IconData icono;
  final Rol desde;
  bool para(Rol r) => r.index >= desde.index;
}

/// La barra de arriba y, según el ancho, el menú al costado o escondido.
class Marco extends ConsumerWidget {
  const Marco({super.key, this.opcion, this.conMenu = false, this.abajo, required this.child});
  final Opcion? opcion;
  final bool conMenu;
  final Widget? abajo;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final yo = ref.watch(yoProvider), anchaYa = esAncha(context);
    Widget enlace(String texto, String ruta) => TextButton(
      onPressed: () => context.go(ruta),
      style: TextButton.styleFrom(foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18)),
      child: Text(texto),
    );
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 8,
        title: Row(
          children: [
            if (context.canPop()) const BackButton(),
            Flexible(
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => context.go('/'),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Image.asset('imagenes/logo.png', height: 34, filterQuality: FilterQuality.medium, semanticLabel: 'Dpelículas, ir al inicio'),
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (anchaYa) ...[enlace('Inicio', '/'), enlace('Nosotros', '/nosotros'), enlace('Contáctanos', '/contacto')],
          if (yo == null)
            enlace('Inicia Sesión', '/entrar')
          else if (anchaYa)
            Tooltip(
              message: 'Tu cuenta',
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => context.go('/opciones/perfil'),
                child: Padding(padding: const EdgeInsets.all(8), child: Avatar(yo, radio: 16)),
              ),
            ),
          if (!anchaYa)
            Builder(
              builder: (c) => IconButton(tooltip: 'Menú', icon: const Icon(Icons.more_vert), onPressed: () => Scaffold.of(c).openEndDrawer()),
            ),
          const SizedBox(width: 8),
        ],
      ),
      endDrawer: anchaYa
          ? null
          // La hora y la batería se ven oscuras sobre el menú claro.
          : AnnotatedRegion(
              value: SystemUiOverlayStyle.dark,
              child: Drawer(width: 300, backgroundColor: papel, child: Menu(opcion, enCajon: true)),
            ),
      bottomNavigationBar: abajo,
      body: SafeArea(
        top: false,
        child: anchaYa && conMenu
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Material(
                    color: papel,
                    clipBehavior: Clip.antiAlias,
                    borderRadius: const BorderRadius.horizontal(right: Radius.circular(16)),
                    child: SizedBox(width: 280, child: Menu(opcion)),
                  ),
                  Expanded(child: child),
                ],
              )
            : child,
      ),
    );
  }
}

class Menu extends ConsumerWidget {
  const Menu(this.actual, {super.key, this.enCajon = false});
  final Opcion? actual;
  final bool enCajon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final yo = ref.watch(yoProvider), conexion = ref.watch(cineProvider).conexion;
    Widget fila(IconData icono, String texto, VoidCallback hacer, {bool elegida = false}) => ListTile(
      leading: Icon(icono, color: naranja),
      title: Text(texto),
      visualDensity: const VisualDensity(vertical: -2),
      textColor: tinta,
      selected: elegida,
      selectedColor: noche,
      selectedTileColor: naranja.withValues(alpha: .2),
      titleTextStyle: TextStyle(fontFamily: 'Schibsted', fontSize: 15, fontWeight: elegida ? FontWeight.w700 : FontWeight.w400),
      onTap: () {
        if (enCajon) Navigator.pop(context);
        hacer();
      },
    );
    return Material(
      color: papel,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            if (yo != null && enCajon)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  spacing: 12,
                  children: [
                    Avatar(yo, radio: 22),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Nombre(yo.visible, lineas: 1),
                          Text(yo.rol.nombre, style: const TextStyle(color: gris)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            fila(Icons.home, 'Inicio', () => context.go('/')),
            if (enCajon) ...[fila(Icons.info, 'Nosotros', () => context.go('/nosotros')), fila(Icons.mail, 'Contáctanos', () => context.go('/contacto'))],
            if (yo == null)
              fila(Icons.login, 'Inicia Sesión', () => context.go('/entrar'))
            else ...[
              if (enCajon) const Divider(color: Color(0xFFDCDAE3), indent: 16, endIndent: 16, height: 12),
              for (final o in Opcion.values)
                if (o.para(yo.rol)) fila(o.icono, o.nombre, () => context.go('/opciones/${o.name}'), elegida: o == actual),
              fila(Icons.logout, 'Cerrar sesión', () => ref.read(sesionProvider.notifier).salir()),
            ],
            if (conexion is Local) ...[
              const Divider(color: Color(0xFFDCDAE3), indent: 16, endIndent: 16, height: 12),
              fila(Icons.restart_alt, 'Empezar la demo de nuevo', () async {
                // El menú ya se cerró cuando la persona responde.
                final raiz = Navigator.of(context, rootNavigator: true).context, estado = ProviderScope.containerOf(context);
                if (!await preguntar(raiz, 'Empezar de nuevo', 'Se borra lo que hiciste en la demo y vuelven los datos de ejemplo.', 'Empezar de nuevo')) return;
                conexion.empezarDeNuevo();
                estado.invalidate(sesionProvider);
                refrescar(estado.invalidate);
              }),
            ],
          ],
        ),
      ),
    );
  }
}
