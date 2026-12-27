import 'package:dpelicula/cine.dart';
import 'package:dpelicula/estado.dart';
import 'package:dpelicula/main.dart';
import 'package:dpelicula/marco.dart';
import 'package:dpelicula/modelos.dart';
import 'package:dpelicula/pantallas/funcion.dart';
import 'package:dpelicula/piezas.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'comun.dart';

void main() {
  late Reloj reloj;
  late Cine cine;

  setUp(() async {
    reloj = Reloj();
    cine = await demo(reloj);
    for (final (familia, archivos) in [
      ('Schibsted', ['fuentes/Schibsted-400.ttf', 'fuentes/Schibsted-700.ttf', 'fuentes/Schibsted-900i.ttf']),
    ]) {
      final f = FontLoader(familia);
      for (final a in archivos) {
        f.addFont(rootBundle.load(a));
      }
      await f.load();
    }
  });

  Future<ProviderContainer> abrir(WidgetTester t, {Size tam = const Size(390, 844), String? como}) async {
    t.view.physicalSize = tam;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    if (como != null) await cine.entrar(como, claveEjemplo);
    await t.pumpWidget(ProviderScope(overrides: [cineProvider.overrideWithValue(cine), relojProvider.overrideWithValue(reloj.call)], child: const App()));
    await t.pumpAndSettle();
    return ProviderScope.containerOf(t.element(find.byType(App)));
  }

  Future<void> ir(WidgetTester t, ProviderContainer c, String ruta) async {
    c.read(rutasProvider).go(ruta);
    await t.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Finder campo(String nombre) => find.descendant(of: find.byWidgetPredicate((w) => w is Campo && w.nombre == nombre), matching: find.byType(TextFormField));

  testWidgets('comprar desde el inicio, entrando en el camino', (t) async {
    await abrir(t);
    expect(find.text('Donde las historias cobran vida...'), findsOneWidget);
    await tocar(t, find.text('El chico').at(1));
    await tocar(t, find.text('Mañana'));
    await tocar(t, find.widgetWithText(OutlinedButton, '10:00'));
    expect(find.textContaining('Martes 3 de marzo, de 10:00 a 11:08'), findsOneWidget);
    await tocar(t, find.byKey(const ValueKey((fila: 1, asiento: 2))));
    await tocar(t, find.byKey(const ValueKey((fila: 1, asiento: 1))));
    expect(find.text('2 butacas · Bs 60'), findsOneWidget);
    await tocar(t, find.text('Comprar Ticket'));

    // Sin cuenta, primero se entra y se vuelve a lo elegido.
    expect(find.text('Inicio de sesión'), findsOneWidget);
    await tocar(t, find.widgetWithText(OutlinedButton, 'Cliente'));
    expect(find.text('Confirmar la compra'), findsOneWidget);
    expect(find.textContaining('Fila 1, asiento 1\nFila 1, asiento 2\n\nTotal: Bs 60'), findsOneWidget);
    await tocar(t, find.text('Comprar 2 tickets'));
    expect(find.text('Mis Tickets'), findsWidgets);
    expect(find.text('Fila 1, asientos 1, 2'), findsOneWidget);
  });

  testWidgets('una butaca que compra otra persona deja de estar elegida', (t) async {
    final c = await abrir(t, como: 'ana@example.com');
    final f = (await cine.funciones()).last;
    await ir(t, c, '/funcion/${f.id}');
    await tocar(t, find.byKey(const ValueKey((fila: 1, asiento: 1))));
    await tocar(t, find.byKey(const ValueKey((fila: 1, asiento: 2))));
    await cine.comprar(f.id, const [(fila: 1, asiento: 2)]);
    await tocar(t, find.text('Comprar Ticket'));
    await tocar(t, find.text('Comprar 2 tickets'));
    expect(find.textContaining('Alguien acaba de comprar'), findsOneWidget);
    expect(find.textContaining('1 butaca ·'), findsOneWidget);
    expect((await cine.ocupadas(f.id)).length, 1);
  });

  testWidgets('no deja elegir más de diez butacas', (t) async {
    final c = await abrir(t);
    await ir(t, c, '/funcion/${(await cine.funciones()).firstWhere((f) => f.tipo == '2D' && f.libres > 60 && f.inicio.day > 7).id}');
    for (var i = 1; i <= 11; i++) {
      await tocar(t, find.byKey(ValueKey((fila: i <= 8 ? 1 : 2, asiento: i <= 8 ? i : i - 8))));
    }
    expect(t.widget<PlanoSala>(find.byType(PlanoSala)).elegidas.length, 10);
  });

  testWidgets('registrarse con las reglas y confirmar el correo', (t) async {
    final c = await abrir(t);
    await ir(t, c, '/registro');
    await t.enterText(campo('Correo'), 'nora@example.com');
    await t.enterText(campo('Contraseña'), 'floja');
    await tocar(t, find.widgetWithText(FilledButton, 'Registrarse'));
    expect(find.textContaining('al menos 8 caracteres'), findsOneWidget);
    await t.enterText(campo('Contraseña'), clave);
    await t.enterText(campo('Repite la contraseña'), clave);
    await t.pump();
    expect(find.byIcon(Icons.check_circle), findsNWidgets(5));
    await tocar(t, find.widgetWithText(FilledButton, 'Registrarse'));
    expect(find.text('Confirma tu correo'), findsOneWidget);
    await t.enterText(campo('Código'), codigo(cine));
    await tocar(t, find.widgetWithText(FilledButton, 'Confirmar'));
    expect(c.read(yoProvider)!.correo, 'nora@example.com');
    expect(find.text('Funciones en cartelera'), findsOneWidget);
  });

  testWidgets('tres intentos muestran la cuenta regresiva', (t) async {
    final c = await abrir(t);
    await ir(t, c, '/entrar');
    await t.enterText(campo('Correo'), 'ana@example.com');
    await t.enterText(campo('Contraseña'), 'mala');
    for (var i = 0; i < 4; i++) {
      await tocar(t, find.widgetWithText(FilledButton, 'Iniciar Sesión'));
    }
    expect(find.textContaining(RegExp(r'Falta 1[45]:\d\d')), findsOneWidget);
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Iniciar Sesión')).onPressed, isNull);
    await ir(t, c, '/');
  });

  testWidgets('cada rol ve sus opciones y nada más', (t) async {
    for (final (correo, cuantas) in [('ana@example.com', 3), ('empleado@example.com', 7), ('admin@example.com', 15)]) {
      final c = await abrir(t, tam: const Size(1280, 1000), como: correo);
      await ir(t, c, '/opciones/perfil');
      expect(Opcion.values.where((o) => o.para(c.read(yoProvider)!.rol)).length, cuantas);
      await ir(t, c, '/opciones/panel');
      expect(find.text('Panel de Control'), cuantas == 15 ? findsOneWidget : findsNothing);
      await ir(t, c, '/calculos');
      expect(find.text('Cálculos de la Cartelera'), cuantas == 15 ? findsOneWidget : findsNothing);
      await c.read(sesionProvider.notifier).salir();
      await t.pumpAndSettle();
      expect(find.text('Perfil'), findsNothing);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('el menú se abre en el teléfono y cierra la sesión', (t) async {
    final c = await abrir(t, como: 'admin@example.com');
    await tocar(t, find.byTooltip('Menú'));
    await tocar(t, find.widgetWithText(ListTile, 'Control de Salas'));
    expect(find.text('Salas Registradas'), findsOneWidget);
    await tocar(t, find.byTooltip('Menú'));
    await t.scrollUntilVisible(
      find.text('Cerrar sesión'),
      200,
      scrollable: find.descendant(of: find.byType(Menu), matching: find.byType(Scrollable)),
    );
    await tocar(t, find.text('Cerrar sesión'));
    expect(c.read(yoProvider), isNull);
    expect(find.text('Inicio de sesión'), findsOneWidget);
  });

  testWidgets('llenar sola la cartelera y guardarla', (t) async {
    final c = await abrir(t, tam: const Size(1400, 1800), como: 'admin@example.com');
    await ir(t, c, '/opciones/cartelera');
    // Empieza con lo que ya hay para mañana.
    expect(c.read(borradorProvider).celdas.length, 24);
    await tocar(t, find.byTooltip('Limpiar'));
    expect(c.read(borradorProvider).celdas, isEmpty);
    await tocar(t, find.text('Guardar'));
    expect(find.textContaining('Pon por lo menos una'), findsOneWidget);

    // Arrastrar una película y cambiarla tocando el casillero.
    final salas = await cine.salas(), pelis = await cine.peliculas(), sitio = find.byKey(ValueKey('10:00-${salas.first.id}'));
    await t.drag(find.byType(Draggable<int>).first, t.getCenter(sitio) - t.getCenter(find.byType(Draggable<int>).first));
    await t.pumpAndSettle();
    expect(c.read(borradorProvider).celdas, {('10:00', salas.first.id): pelis.first.id});
    await tocar(t, sitio);
    await tocar(t, find.widgetWithText(ListTile, 'El chico'));
    expect(c.read(borradorProvider).celdas.values.single, pelis[1].id);

    await tocar(t, find.text('Llenar solo'));
    final celdas = c.read(borradorProvider).celdas;
    expect(celdas.length, 24);
    await tocar(t, find.text('Guardar'));
    await tocar(t, find.descendant(of: find.byType(AlertDialog), matching: find.text('Guardar')));
    expect(find.text('Horario Activo'), findsOneWidget);
    // Un día sin ventas queda igual a lo que se armó.
    final dia = (await cine.funciones()).where((f) => f.inicio.day == 7).toList();
    expect({for (final f in dia) ('${f.inicio.hour}:00', f.sala): f.pelicula}, celdas);
  });

  testWidgets('registrar una película en cuatro pasos', (t) async {
    final c = await abrir(t, como: 'empleado@example.com');
    await ir(t, c, '/opciones/pelicula');
    Future<void> seguir([String boton = 'Siguiente']) => tocar(t, find.widgetWithText(FilledButton, boton).hitTestable());
    await seguir();
    expect(find.text('Falta completar este dato.'), findsNWidgets(2));
    await t.enterText(campo('Título'), 'Nosferatu');
    await t.enterText(campo('Descripción'), 'Un conde compra una casa.');
    await seguir();
    await seguir();
    expect(find.text('Elige por lo menos un género.'), findsOneWidget);
    await tocar(t, find.widgetWithText(FilterChip, 'Terror'));
    await seguir();
    await seguir();
    await t.enterText(campo('Directores'), 'F. W. Murnau');
    await t.enterText(campo('Actores principales'), 'Max Schreck, Greta Schröder');
    await t.enterText(campo('Duración en minutos'), '94');
    await t.enterText(campo('Taquilla en dólares'), '1000');
    await seguir('Registrar');
    expect(find.text('Películas Registradas'), findsOneWidget);
    final p = (await cine.peliculas()).last;
    expect(
      [p.titulo, p.actores, p.generos, p.minutos],
      [
        'Nosferatu',
        ['Max Schreck', 'Greta Schröder'],
        ['Terror'],
        94,
      ],
    );
  });

  testWidgets('el personal nuevo pone su contraseña antes de seguir', (t) async {
    await cine.entrar('admin@example.com', claveEjemplo);
    await cine.registrarEmpleado(correo: 'pepe@example.com', nombre: 'Pepe', ci: '123456 LP', telefono: '1', direccion: '', rol: Rol.empleado);
    final temporal = cine.conexion.buzon.value!.split(' ').last;
    await cine.salir();
    final c = await abrir(t);
    await ir(t, c, '/entrar');
    await t.enterText(campo('Correo'), 'pepe@example.com');
    await t.enterText(campo('Contraseña'), temporal);
    await tocar(t, find.widgetWithText(FilledButton, 'Iniciar Sesión'));
    expect(find.text('Cambia tu contraseña'), findsOneWidget);
    await ir(t, c, '/opciones/tickets');
    expect(find.text('Cambia tu contraseña'), findsOneWidget);
    await t.enterText(campo('Contraseña temporal'), temporal);
    await t.enterText(campo('Contraseña nueva'), clave);
    await tocar(t, find.widgetWithText(FilledButton, 'Cambiar contraseña'));
    expect(find.text('Información de cuenta'), findsOneWidget);
  });

  testWidgets('la sesión se cierra después de una hora sin usarla', (t) async {
    final c = await abrir(t, como: 'ana@example.com');
    await t.tapAt(const Offset(200, 300));
    reloj.ahora = reloj.ahora.add(const Duration(minutes: 59));
    await t.pump(const Duration(seconds: 31));
    expect(c.read(yoProvider), isNotNull);
    reloj.ahora = reloj.ahora.add(const Duration(minutes: 1));
    await t.pump(const Duration(seconds: 31));
    await t.pumpAndSettle();
    expect(c.read(yoProvider), isNull);
  });

  testWidgets('calificar una película vista', (t) async {
    final c = await abrir(t, como: 'ana@example.com');
    await ir(t, c, '/opciones/historial');
    expect(find.text('Por ver'), findsOneWidget);
    await tocar(t, find.byTooltip('2 de 5').last);
    expect((await cine.misEntradas()).where((e) => e.puntos == 2), isNotEmpty);
  });

  for (final (nombre, tam, letra) in [('un teléfono chico con letra grande', const Size(320, 568), 1.5), ('una pantalla ancha', const Size(1280, 800), 1.0)]) {
    testWidgets('todas las pantallas entran en $nombre', (t) async {
      t.platformDispatcher.textScaleFactorTestValue = letra;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await abrir(t, tam: tam, como: 'admin@example.com');
      final mal = <String>{};
      void anotar(String ruta) {
        for (Object? e; (e = t.takeException()) != null;) {
          mal.add('$ruta: ${'$e'.split('\n').first}');
        }
      }

      final f = (await cine.funciones()).first, p = (await cine.peliculas()).first, s = (await cine.salas()).first;
      for (final ruta in [
        ...['/', '/nosotros', '/contacto', '/entrar', '/registro', '/confirmar?correo=a@b.co', '/olvidada', '/clave', '/calculos', '/nada'],
        ...['/pelicula/${p.id}', '/pelicula/0', '/funcion/${f.id}', '/funcion/0', '/editar/${p.id}', '/editar-sala/${s.id}'],
        for (final o in Opcion.values) '/opciones/${o.name}',
      ]) {
        await ir(t, c, ruta);
        anotar(ruta);
        // Hasta abajo, para que se dibuje todo.
        final lista = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable();
        for (var i = 0; i < 6 && lista.evaluate().isNotEmpty; i++) {
          await t.drag(lista.last, const Offset(0, -900), warnIfMissed: false);
          await t.pumpAndSettle();
          anotar(ruta);
        }
      }
      expect(mal, isEmpty);
    });
  }
}
