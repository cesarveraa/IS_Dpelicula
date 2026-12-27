import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cine.dart';
import 'estado.dart';
import 'estilo.dart';
import 'local.dart';
import 'marco.dart';
import 'modelos.dart';
import 'pantallas/cartelera.dart';
import 'pantallas/entrar.dart';
import 'pantallas/funcion.dart';
import 'pantallas/inicio.dart';
import 'pantallas/nosotros.dart';
import 'pantallas/panel.dart';
import 'pantallas/pelicula.dart';
import 'pantallas/peliculas.dart';
import 'pantallas/perfil.dart';
import 'pantallas/personas.dart';
import 'pantallas/salas.dart';
import 'pantallas/tickets.dart';
import 'piezas.dart';
import 'servidor.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Schibsted Grotesk'], await rootBundle.loadString('fuentes/OFL.txt'));
  });
  final guardado = await SharedPreferences.getInstance();
  final conexion = Servidor.deCompilacion.isEmpty ? Local(guardado, await rootBundle.loadString('datos/ejemplos.json'), DateTime.now) : Servidor(guardado, Servidor.deCompilacion);
  runApp(ProviderScope(overrides: [cineProvider.overrideWithValue(Cine(conexion))], child: const App()));
}

Widget _opcion(Opcion o) => switch (o) {
  Opcion.perfil => const Perfil(),
  Opcion.editar => const EditarPerfil(),
  Opcion.historial => const Historial(),
  Opcion.panel => const PanelDeControl(),
  Opcion.empleado => const RegistrarEmpleado(),
  Opcion.pelicula => const FormularioPelicula(),
  Opcion.empleados => const Personas(key: ValueKey(true), personal: true),
  Opcion.satisfaccion => const Satisfaccion(),
  Opcion.clientes => const Personas(key: ValueKey(false), personal: false),
  Opcion.peliculas => const ListaPeliculas(),
  Opcion.sala => const FormularioSala(),
  Opcion.salas => const ListaSalas(),
  Opcion.cartelera => const CrearCartelera(),
  Opcion.horario => const Horario(),
  Opcion.tickets => const Tickets(),
};

/// Qué rol hace falta para cada ruta; null si la ve cualquiera.
Rol? _hace(Uri u) => switch (u.pathSegments) {
  ['opciones', final o] => Opcion.values.asNameMap()[o]?.desde ?? Rol.cliente,
  ['editar', ...] => Rol.empleado,
  ['editar-sala', ...] || ['calculos'] => Rol.admin,
  ['clave'] => Rol.cliente,
  _ => null,
};

final rutasProvider = Provider<GoRouter>((ref) {
  final cambio = ValueNotifier(0);
  ref.listen(sesionProvider, (antes, ahora) {
    // Al entrar, la pantalla de inicio de sesión ya sabe volver adonde estaba la persona.
    final entro = antes?.hasValue == true && antes!.value == null && ahora.valueOrNull?.cambiarClave == false;
    if (!entro) cambio.value++;
  });
  int id(GoRouterState s) => int.tryParse(s.pathParameters['id']!) ?? 0;
  final r = GoRouter(
    refreshListenable: cambio,
    redirect: (_, s) {
      final sesion = ref.read(sesionProvider), yo = sesion.valueOrNull;
      if (sesion.isLoading && !sesion.hasValue) return null;
      if (yo != null && yo.cambiarClave) return s.uri.path == '/clave' ? null : '/clave';
      final rol = _hace(s.uri);
      if (rol == null) return null;
      if (yo == null) return '/entrar';
      return yo.rol.index >= rol.index ? null : '/opciones/perfil';
    },
    errorBuilder: (c, _) => Marco(child: Vacio('Esa página no existe.', accion: ('Ir al inicio', () => c.go('/')))),
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Inicio()),
      GoRoute(path: '/nosotros', builder: (_, _) => const Nosotros()),
      GoRoute(path: '/contacto', builder: (_, _) => const Contacto()),
      GoRoute(path: '/pelicula/:id', builder: (_, s) => VerPelicula(id(s))),
      GoRoute(path: '/funcion/:id', builder: (_, s) => VerFuncion(id(s))),
      GoRoute(path: '/entrar', builder: (_, _) => const Entrar()),
      GoRoute(path: '/registro', builder: (_, _) => const Registro()),
      GoRoute(path: '/confirmar', builder: (_, s) => Confirmar(s.uri.queryParameters['correo'] ?? '')),
      GoRoute(path: '/olvidada', builder: (_, _) => const Olvidada()),
      GoRoute(path: '/clave', builder: (_, _) => const CambiarClave()),
      GoRoute(path: '/calculos', builder: (_, _) => const Calculos()),
      GoRoute(path: '/editar/:id', builder: (_, s) => EditarPelicula(id(s))),
      GoRoute(path: '/editar-sala/:id', builder: (_, s) => EditarSala(id(s))),
      GoRoute(
        path: '/opciones/:cual',
        pageBuilder: (_, s) {
          final o = Opcion.values.asNameMap()[s.pathParameters['cual']] ?? Opcion.perfil;
          // El menú se queda quieto al pasar de una opción a otra.
          return NoTransitionPage(
            key: const ValueKey('opciones'),
            child: Consumer(
              builder: (_, ref, _) => Marco(
                opcion: o,
                conMenu: true,
                child: ref.watch(yoProvider) == null ? const SizedBox() : KeyedSubtree(key: ValueKey(o), child: _opcion(o)),
              ),
            ),
          );
        },
      ),
    ],
  );
  ref.onDispose(() {
    r.dispose();
    cambio.dispose();
  });
  return r;
});

class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sesion = ref.watch(sesionProvider);
    return MaterialApp.router(
      title: 'Dpelículas',
      debugShowCheckedModeBanner: false,
      theme: tema(),
      locale: const Locale('es'),
      supportedLocales: const [Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(rutasProvider),
      builder: (_, hijo) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => ref.read(sesionProvider.notifier).tocar(),
        // Mientras se sabe si hay una sesión no se decide adónde ir.
        child: sesion.isLoading && !sesion.hasValue && !sesion.hasError
            ? const Scaffold(
                body: Center(child: CircularProgressIndicator(semanticsLabel: 'Cargando')),
              )
            : hijo,
      ),
    );
  }
}
