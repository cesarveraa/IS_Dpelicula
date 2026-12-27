import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'estado.dart';
import 'estilo.dart';
import 'modelos.dart';

/// El título dorado de cada pantalla.
class Titulo extends StatelessWidget {
  const Titulo(this.texto, {super.key});
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 24),
    child: Semantics(
      header: true,
      child: Text(
        texto,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: oro, height: 1.15),
      ),
    ),
  );
}

/// Una pantalla que se desplaza, con el contenido centrado y sin estirarse de más.
class Pagina extends StatelessWidget {
  const Pagina({super.key, this.titulo, this.ancho = 760, required this.children});
  final String? titulo;
  final double ancho;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: ancho),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [if (titulo != null) Titulo(titulo!), ...children]),
        ),
      ),
    ),
  );
}

/// La tarjeta blanca del original, con el texto oscuro.
class Tarjeta extends StatelessWidget {
  const Tarjeta({super.key, required this.child, this.relleno = const EdgeInsets.all(16), this.alTocar});
  final Widget child;
  final EdgeInsets relleno;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) => Material(
    color: papel,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: alTocar,
      child: Padding(
        padding: relleno,
        child: IconTheme.merge(
          data: const IconThemeData(color: gris),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: gris, fontSize: 14, height: 1.45),
            child: child,
          ),
        ),
      ),
    ),
  );
}

/// El título de una tarjeta.
class Nombre extends StatelessWidget {
  const Nombre(this.texto, {super.key, this.lineas = 2});
  final String texto;
  final int lineas;

  @override
  Widget build(BuildContext context) => Text(
    texto,
    maxLines: lineas,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(color: noche, fontSize: 17, fontWeight: FontWeight.w700, height: 1.25),
  );
}

/// Los botones de editar y eliminar.
class Acciones extends StatelessWidget {
  const Acciones({super.key, required this.que, this.editar, this.eliminar});
  final String que;
  final VoidCallback? editar, eliminar;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (editar != null)
        IconButton(
          tooltip: 'Editar $que',
          onPressed: editar,
          icon: const Icon(Icons.edit, color: azul),
        ),
      if (eliminar != null)
        IconButton(
          tooltip: 'Eliminar $que',
          onPressed: eliminar,
          icon: const Icon(Icons.delete, color: rojo),
        ),
    ],
  );
}

/// Muestra lo pedido, o que está cargando, o qué pasó.
class Cargado<T> extends ConsumerWidget {
  const Cargado(this.que, this.construir, {super.key});
  final ProviderListenable<AsyncValue<T>> que;
  final Widget Function(T) construir;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(que);
    // Mientras se vuelve a pedir, se sigue viendo lo anterior.
    if (v.hasValue && !v.hasError) return construir(v.requireValue);
    if (v.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(48),
        child: Center(child: CircularProgressIndicator(semanticsLabel: 'Cargando')),
      );
    }
    return Vacio('${v.error is Falla ? v.error : 'No se pudo cargar.'}', icono: Icons.cloud_off, accion: ('Volver a probar', () => refrescar(ref.invalidate)));
  }
}

class Vacio extends StatelessWidget {
  const Vacio(this.texto, {super.key, this.icono = Icons.local_movies_outlined, this.accion});
  final String texto;
  final IconData icono;
  final (String, VoidCallback)? accion;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
    child: Center(
      child: Column(
        spacing: 16,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 44, color: oro),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Text(
              texto,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, color: grisClaro, height: 1.4),
            ),
          ),
          if (accion case (final nombre, final hacer)?) OutlinedButton(onPressed: hacer, child: Text(nombre)),
        ],
      ),
    ),
  );
}

class Afiche extends ConsumerWidget {
  const Afiche(this.pelicula, {super.key, this.ancho, this.radio = 10});
  final Pelicula pelicula;
  final double? ancho;
  final double radio;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sin = Container(
      color: nocheClara,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(8),
      child: Text(
        pelicula.titulo,
        textAlign: TextAlign.center,
        maxLines: 5,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: oro, fontWeight: FontWeight.w700, fontSize: 14),
      ),
    );
    return SizedBox(
      width: ancho,
      child: AspectRatio(
        aspectRatio: 2 / 3,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radio),
          child: pelicula.afiche == null
              ? sin
              : Image(
                  image: ref.watch(cineProvider).conexion.imagen(pelicula.afiche!),
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -.6),
                  filterQuality: FilterQuality.medium,
                  semanticLabel: 'Afiche de ${pelicula.titulo}',
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => sin,
                ),
        ),
      ),
    );
  }
}

class Avatar extends ConsumerWidget {
  const Avatar(this.cuenta, {super.key, this.radio = 28, this.nueva});
  final Cuenta cuenta;
  final double radio;
  final Uint8List? nueva;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final foto = nueva != null
        ? MemoryImage(nueva!)
        : cuenta.foto != null
        ? ref.watch(cineProvider).conexion.imagen(cuenta.foto!)
        : null;
    return CircleAvatar(
      radius: radio,
      backgroundColor: oro,
      foregroundImage: foto,
      onForegroundImageError: foto == null ? null : (_, _) {},
      child: Text(
        cuenta.visible.characters.first.toUpperCase(),
        style: TextStyle(fontSize: radio, fontWeight: FontWeight.w700, color: tinta),
      ),
    );
  }
}

/// Los cuadros de búsqueda que van arriba de cada lista, con la X para limpiarlos.
class Filtros extends StatefulWidget {
  const Filtros(this.campos, this.alCambiar, {super.key});
  final List<String> campos;
  final ValueChanged<List<String>> alCambiar;

  @override
  State<Filtros> createState() => _Filtros();
}

class _Filtros extends State<Filtros> {
  late final _textos = [for (final _ in widget.campos) TextEditingController()];
  void _avisar() => widget.alCambiar([for (final t in _textos) t.text.trim().toLowerCase()]);

  @override
  void dispose() {
    for (final t in _textos) {
      t.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      spacing: 8,
      children: [
        for (final (i, campo) in widget.campos.indexed)
          Expanded(
            child: TextField(
              controller: _textos[i],
              onChanged: (_) => _avisar(),
              decoration: InputDecoration(labelText: campo, isDense: true, prefixIcon: widget.campos.length == 1 ? const Icon(Icons.search) : null),
            ),
          ),
        IconButton(
          tooltip: 'Limpiar la búsqueda',
          icon: const Icon(Icons.close),
          onPressed: () {
            for (final t in _textos) {
              t.clear();
            }
            _avisar();
          },
        ),
      ],
    ),
  );
}

/// Un campo de formulario. Sin [revisar], solo hace falta que no esté vacío.
class Campo extends StatefulWidget {
  const Campo(
    this.nombre,
    this.texto, {
    super.key,
    this.revisar,
    this.opcional = false,
    this.maximo,
    this.lineas = 1,
    this.teclado,
    this.secreto = false,
    this.ayuda,
    this.solo,
    this.sugerencias,
    this.alCambiar,
    this.alTerminar,
  });
  final String nombre;
  final TextEditingController texto;
  final String? Function(String)? revisar;
  final bool opcional, secreto;
  final int? maximo;
  final int lineas;
  final TextInputType? teclado;
  final String? ayuda;
  final RegExp? solo;
  final Iterable<String>? sugerencias;
  final ValueChanged<String>? alCambiar;
  final VoidCallback? alTerminar;

  @override
  State<Campo> createState() => _Campo();
}

class _Campo extends State<Campo> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: widget.texto,
      obscureText: widget.secreto && !_visible,
      maxLines: widget.lineas,
      maxLength: widget.maximo,
      keyboardType: widget.teclado ?? (widget.lineas > 1 ? TextInputType.multiline : null),
      autofillHints: widget.sugerencias,
      inputFormatters: [if (widget.solo != null) FilteringTextInputFormatter.allow(widget.solo!)],
      textInputAction: widget.lineas > 1
          ? null
          : widget.alTerminar == null
          ? TextInputAction.next
          : TextInputAction.done,
      onChanged: widget.alCambiar,
      onFieldSubmitted: widget.alTerminar == null ? null : (_) => widget.alTerminar!(),
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      validator: (v) {
        final t = widget.secreto ? v ?? '' : (v ?? '').trim();
        if (t.isEmpty) return widget.opcional ? null : 'Falta completar este dato.';
        return widget.revisar?.call(t);
      },
      decoration: InputDecoration(
        labelText: widget.nombre,
        helperText: widget.ayuda,
        counterText: widget.lineas > 1 ? null : '',
        alignLabelWithHint: true,
        suffixIcon: widget.secreto
            ? IconButton(
                tooltip: _visible ? 'Ocultar' : 'Mostrar',
                icon: Icon(_visible ? Icons.visibility_off : Icons.visibility, color: oro),
                onPressed: () => setState(() => _visible = !_visible),
              )
            : null,
      ),
    ),
  );
}

String? Function(String) numeroEntre(num a, num b) => (t) {
  final n = num.tryParse(t.replaceAll(',', '.'));
  return n == null || n < a || n > b ? 'Pon un número entre $a y $b.' : null;
};
String? revisarCorreo(String t) => esCorreo(t) ? null : 'Ese correo no parece completo.';

/// Cinco estrellas. Con [alElegir] se puede calificar.
class Estrellas extends StatelessWidget {
  const Estrellas(this.puntos, {super.key, this.alElegir, this.lado = 20});
  final int puntos;
  final ValueChanged<int>? alElegir;
  final double lado;

  @override
  Widget build(BuildContext context) {
    Widget una(int n) => Icon(n <= puntos ? Icons.star_rounded : Icons.star_outline_rounded, color: alElegir == null ? oro : const Color(0xFFD98E04), size: lado);
    if (alElegir == null) {
      return Semantics(
        label: '$puntos de 5 estrellas',
        child: Row(mainAxisSize: MainAxisSize.min, children: [for (var n = 1; n <= 5; n++) una(n)]),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var n = 1; n <= 5; n++)
          IconButton(
            tooltip: '$n de 5',
            isSelected: n == puntos,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            onPressed: () => alElegir!(n),
            icon: una(n),
          ),
      ],
    );
  }
}

void avisar(BuildContext context, String texto, {bool mal = false}) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      content: Row(
        spacing: 12,
        children: [
          Icon(mal ? Icons.error_outline : Icons.check_circle_outline, color: mal ? rojo : verde),
          Expanded(child: Text(texto)),
        ],
      ),
    ),
  );

Future<bool> preguntar(BuildContext context, String titulo, String texto, String accion) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(titulo),
        content: Text(texto),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(accion)),
        ],
      ),
    ) ??
    false;

/// Hace un pedido con el botón ocupado y avisa si no se pudo.
mixin Enviar<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool ocupado = false;

  Future<bool> enviar(Future<void> Function() hacer, {void Function(Falla)? siFalla}) async {
    if (ocupado) return false;
    setState(() => ocupado = true);
    try {
      await hacer();
      return true;
    } on Falla catch (e) {
      if (mounted) siFalla == null ? avisar(context, e.mensaje, mal: true) : siFalla(e);
      return false;
    } finally {
      if (mounted) setState(() => ocupado = false);
    }
  }
}

/// El botón dorado de un formulario.
class BotonEnviar extends StatelessWidget {
  const BotonEnviar(this.texto, this.alTocar, {super.key, this.ocupado = false});
  final String texto;
  final VoidCallback? alTocar;
  final bool ocupado;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: ocupado ? null : alTocar,
    child: ocupado ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5, semanticsLabel: 'Un momento')) : Text(texto),
  );
}

/// Elige una imagen de la galería, ya reducida.
Future<Uint8List?> elegirImagen(BuildContext context, double lado) async {
  try {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: lado, maxHeight: lado, imageQuality: 82);
    return await x?.readAsBytes();
  } on PlatformException {
    if (context.mounted) avisar(context, 'No se pudo abrir la galería.', mal: true);
    return null;
  }
}
