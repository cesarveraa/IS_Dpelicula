import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../cine.dart';
import '../estado.dart';
import '../estilo.dart';
import '../marco.dart';
import '../modelos.dart';
import '../piezas.dart';

/// El molde de las pantallas de cuenta: un título, un formulario y el botón.
class _Hoja extends StatelessWidget {
  const _Hoja(this.titulo, this.bajada, this.children);
  final String titulo, bajada;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Marco(
    child: Pagina(
      ancho: 440,
      children: [
        const SizedBox(height: 28),
        Semantics(
          header: true,
          child: Text(titulo, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 8),
        Text(bajada, style: const TextStyle(fontSize: 17, color: grisClaro, height: 1.4)),
        const SizedBox(height: 28),
        ...children,
      ],
    ),
  );
}

/// En la demo los correos no salen: el que habría llegado se lee aquí.
class Buzon extends ConsumerWidget {
  const Buzon({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ValueListenableBuilder<String?>(
    valueListenable: ref.watch(cineProvider).conexion.buzon,
    builder: (_, correo, _) => correo == null
        ? const SizedBox.shrink()
        : Container(
            margin: const EdgeInsets.only(bottom: 20),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: nocheClara,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: oro),
            ),
            child: Row(
              spacing: 12,
              children: [
                const Icon(Icons.mark_email_unread, color: oro),
                Expanded(child: SelectableText('En la demo los correos no salen, así que lo ves aquí.\n$correo', style: const TextStyle(height: 1.45))),
              ],
            ),
          ),
  );
}

class Entrar extends ConsumerStatefulWidget {
  const Entrar({super.key});

  @override
  ConsumerState<Entrar> createState() => _Entrar();
}

class _Entrar extends ConsumerState<Entrar> with Enviar {
  final _form = GlobalKey<FormState>(), _correo = TextEditingController(), _clave = TextEditingController();
  String? _error;
  DateTime? _hasta;
  Timer? _reloj;

  @override
  void dispose() {
    _reloj?.cancel();
    _correo.dispose();
    _clave.dispose();
    super.dispose();
  }

  void _esperar(Duration d) {
    _hasta = DateTime.now().add(d);
    _reloj?.cancel();
    _reloj = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!_hasta!.isAfter(DateTime.now())) {
        t.cancel();
        _hasta = null;
        _error = null;
      }
      setState(() {});
    });
  }

  Future<void> _entrar() async {
    if (_hasta != null || !_form.currentState!.validate()) return;
    setState(() => _error = null);
    final correo = _correo.text.trim();
    final bien = await enviar(
      () => ref.read(sesionProvider.notifier).abrir((c) => c.entrar(correo, _clave.text)),
      siFalla: (e) {
        if (e.estado == 409) {
          context.push('/confirmar?correo=${Uri.encodeQueryComponent(correo)}');
          return;
        }
        _error = e.mensaje;
        if (e.espera case final d?) _esperar(d);
      },
    );
    // Con una contraseña temporal, las rutas ya llevan a cambiarla.
    if (bien && mounted && !ref.read(yoProvider)!.cambiarClave) context.canPop() ? context.pop() : context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final falta = _hasta?.difference(DateTime.now());
    return _Hoja('Inicio de sesión', 'Bienvenido', [
      const Buzon(),
      Form(
        key: _form,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Campo('Correo', _correo, revisar: revisarCorreo, teclado: TextInputType.emailAddress, sugerencias: const [AutofillHints.email]),
              Campo('Contraseña', _clave, secreto: true, sugerencias: const [AutofillHints.password], alTerminar: _entrar),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: () => context.push('/olvidada'), child: const Text('¿Olvidaste tu contraseña?')),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      falta == null ? _error! : '$_error Falta ${falta.inMinutes}:${(falta.inSeconds % 60).toString().padLeft(2, '0')}.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: rojoClaro, fontSize: 15),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              BotonEnviar('Iniciar Sesión', falta == null ? _entrar : null, ocupado: ocupado),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('¿No tienes una cuenta?'),
                  TextButton(onPressed: () => context.push('/registro'), child: const Text('Registrarse')),
                ],
              ),
            ],
          ),
        ),
      ),
      if (ref.watch(cineProvider).conexion.esDemo) ...[
        const SizedBox(height: 20),
        const Divider(),
        const SizedBox(height: 16),
        const Text('Es una demo. Entra con una cuenta de ejemplo:', textAlign: TextAlign.center),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (nombre, correo) in [('Cliente', 'ana@example.com'), ('Empleado', 'empleado@example.com'), ('Administración', 'admin@example.com')])
              OutlinedButton(
                onPressed: ocupado
                    ? null
                    : () {
                        _correo.text = correo;
                        _clave.text = 'Cine*2024';
                        _entrar();
                      },
                child: Text(nombre),
              ),
          ],
        ),
      ],
    ]);
  }
}

/// Muestra qué reglas cumple ya la contraseña que se está escribiendo.
class _Reglas extends StatelessWidget {
  const _Reglas(this.clave);
  final TextEditingController clave;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: clave,
    builder: (_, _) => Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          for (final (regla, cumple) in reglasClave)
            Row(
              spacing: 8,
              children: [
                Icon(
                  cumple(clave.text) ? Icons.check_circle : Icons.circle_outlined,
                  size: 18,
                  color: cumple(clave.text) ? const Color(0xFF6BD694) : grisClaro,
                  semanticLabel: cumple(clave.text) ? 'Cumple' : 'Falta',
                ),
                Expanded(
                  child: Text(regla, style: const TextStyle(color: grisClaro)),
                ),
              ],
            ),
        ],
      ),
    ),
  );
}

class Registro extends ConsumerStatefulWidget {
  const Registro({super.key});

  @override
  ConsumerState<Registro> createState() => _Registro();
}

class _Registro extends ConsumerState<Registro> with Enviar {
  final _form = GlobalKey<FormState>(), _correo = TextEditingController(), _clave = TextEditingController(), _otra = TextEditingController();

  @override
  void dispose() {
    for (final c in [_correo, _clave, _otra]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _registrar() async {
    if (!_form.currentState!.validate()) return;
    final correo = _correo.text.trim();
    if (await enviar(() => ref.read(cineProvider).registrar(correo, _clave.text)) && mounted) {
      unawaited(context.push('/confirmar?correo=${Uri.encodeQueryComponent(correo)}'));
    }
  }

  @override
  Widget build(BuildContext context) => _Hoja('Crea tu cuenta', 'Con ella compras tus tickets y los tienes siempre a mano.', [
    Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Campo('Correo', _correo, revisar: revisarCorreo, teclado: TextInputType.emailAddress, sugerencias: const [AutofillHints.email]),
          Campo('Contraseña', _clave, secreto: true, revisar: faltaEnClave, sugerencias: const [AutofillHints.newPassword]),
          _Reglas(_clave),
          Campo('Repite la contraseña', _otra, secreto: true, revisar: (t) => t == _clave.text ? null : 'Las contraseñas no son iguales.', alTerminar: _registrar),
          const SizedBox(height: 8),
          BotonEnviar('Registrarse', _registrar, ocupado: ocupado),
        ],
      ),
    ),
  ]);
}

/// Escribir el código que llegó al correo.
class Confirmar extends ConsumerStatefulWidget {
  const Confirmar(this.correo, {super.key});
  final String correo;

  @override
  ConsumerState<Confirmar> createState() => _Confirmar();
}

String? _revisarCodigo(String t) => t.length == 6 ? null : 'El código tiene 6 números.';

class _Confirmar extends ConsumerState<Confirmar> with Enviar {
  final _form = GlobalKey<FormState>(), _codigo = TextEditingController();

  @override
  void dispose() {
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _confirmar() async {
    if (!_form.currentState!.validate()) return;
    if (await enviar(() => ref.read(sesionProvider.notifier).abrir((c) => c.confirmar(widget.correo, _codigo.text))) && mounted) context.go('/');
  }

  @override
  Widget build(BuildContext context) => _Hoja('Confirma tu correo', 'Mandamos un código de 6 números a ${widget.correo}. Vale por 15 minutos.', [
    const Buzon(),
    Form(
      key: _form,
      child: Campo('Código', _codigo, maximo: 6, teclado: TextInputType.number, solo: RegExp(r'\d'), revisar: _revisarCodigo, sugerencias: const [AutofillHints.oneTimeCode], alTerminar: _confirmar),
    ),
    BotonEnviar('Confirmar', _confirmar, ocupado: ocupado),
    const SizedBox(height: 8),
    TextButton(
      onPressed: ocupado
          ? null
          : () async {
              if (await enviar(() => ref.read(cineProvider).reenviar(widget.correo)) && context.mounted) {
                avisar(context, 'Si pasó un minuto desde el anterior, te llega un código nuevo.');
              }
            },
      child: const Text('Mandar otro código'),
    ),
  ]);
}

class Olvidada extends ConsumerStatefulWidget {
  const Olvidada({super.key});

  @override
  ConsumerState<Olvidada> createState() => _Olvidada();
}

class _Olvidada extends ConsumerState<Olvidada> with Enviar {
  final _form = GlobalKey<FormState>(), _correo = TextEditingController(), _codigo = TextEditingController(), _clave = TextEditingController();
  bool _enviado = false;

  @override
  void dispose() {
    for (final c in [_correo, _codigo, _clave]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pedir() async {
    if (!_form.currentState!.validate()) return;
    if (await enviar(() => ref.read(cineProvider).olvidada(_correo.text.trim())) && mounted) setState(() => _enviado = true);
  }

  Future<void> _cambiar() async {
    if (!_form.currentState!.validate()) return;
    if (await enviar(() => ref.read(sesionProvider.notifier).abrir((c) => c.claveNueva(_correo.text.trim(), _codigo.text, _clave.text))) && mounted) {
      avisar(context, 'Tu contraseña ya es la nueva.');
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) =>
      _Hoja('Recupera tu contraseña', _enviado ? 'Si ${_correo.text.trim()} tiene una cuenta, le llegó un código de 6 números.' : 'Escribe tu correo y te mandamos un código para poner una nueva.', [
        if (_enviado) const Buzon(),
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _enviado
                ? [
                    Campo('Código', _codigo, maximo: 6, teclado: TextInputType.number, solo: RegExp(r'\d'), revisar: _revisarCodigo, sugerencias: const [AutofillHints.oneTimeCode]),
                    Campo('Contraseña nueva', _clave, secreto: true, revisar: faltaEnClave, sugerencias: const [AutofillHints.newPassword], alTerminar: _cambiar),
                    _Reglas(_clave),
                    BotonEnviar('Cambiar contraseña', _cambiar, ocupado: ocupado),
                  ]
                : [
                    Campo('Correo', _correo, revisar: revisarCorreo, teclado: TextInputType.emailAddress, sugerencias: const [AutofillHints.email], alTerminar: _pedir),
                    BotonEnviar('Mandar código', _pedir, ocupado: ocupado),
                  ],
          ),
        ),
      ]);
}

/// Cambiar la contraseña con la sesión abierta. El personal pasa por aquí la primera vez que entra.
class CambiarClave extends ConsumerStatefulWidget {
  const CambiarClave({super.key});

  @override
  ConsumerState<CambiarClave> createState() => _CambiarClave();
}

class _CambiarClave extends ConsumerState<CambiarClave> with Enviar {
  final _form = GlobalKey<FormState>(), _actual = TextEditingController(), _nueva = TextEditingController();

  @override
  void dispose() {
    _actual.dispose();
    _nueva.dispose();
    super.dispose();
  }

  Future<void> _cambiar() async {
    if (!_form.currentState!.validate()) return;
    if (await enviar(() => ref.read(sesionProvider.notifier).abrir((Cine c) => c.cambiarClave(_actual.text, _nueva.text))) && mounted) {
      avisar(context, 'Tu contraseña ya es la nueva.');
      context.go('/opciones/perfil');
    }
  }

  @override
  Widget build(BuildContext context) {
    final primera = ref.watch(yoProvider)?.cambiarClave ?? false;
    return _Hoja('Cambia tu contraseña', primera ? 'Entraste con una contraseña temporal. Pon una tuya para empezar.' : 'Las otras sesiones que tengas abiertas se van a cerrar.', [
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Campo(primera ? 'Contraseña temporal' : 'Contraseña actual', _actual, secreto: true),
            Campo('Contraseña nueva', _nueva, secreto: true, revisar: faltaEnClave, sugerencias: const [AutofillHints.newPassword], alTerminar: _cambiar),
            _Reglas(_nueva),
            BotonEnviar('Cambiar contraseña', _cambiar, ocupado: ocupado),
          ],
        ),
      ),
    ]);
  }
}
