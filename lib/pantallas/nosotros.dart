import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../estilo.dart';
import '../marco.dart';
import '../piezas.dart';

const _correo = 'cine@example.com', _telefono = '+591 2 200 0000', _direccion = 'Paseo de El Prado, La Paz, Bolivia', _horario = 'Lunes a domingo, de 9:30 a 22:30';

Future<void> _abrir(BuildContext context, String enlace) async {
  try {
    if (await launchUrl(Uri.parse(enlace), mode: LaunchMode.externalApplication)) return;
  } catch (_) {
    // Sin una app que lo abra se avisa igual.
  }
  if (context.mounted) avisar(context, 'No hay una app que pueda abrir eso.', mal: true);
}

void _verMapa(BuildContext c) => _abrir(c, 'https://www.openstreetmap.org/?mlat=-16.5005&mlon=-68.1335#map=17/-16.5005/-68.1335');

class Nosotros extends StatelessWidget {
  const Nosotros({super.key});

  @override
  Widget build(BuildContext context) {
    final grande = esAncha(context);
    Widget cartel(String titulo, String texto, Color color, String imagen, {bool alReves = false}) {
      final letras = Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titulo,
              style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, color: noche),
            ),
            const SizedBox(height: 8),
            Text(texto, style: const TextStyle(fontSize: 18, height: 1.4, color: noche)),
          ],
        ),
      );
      final foto = Image.asset(imagen, fit: BoxFit.cover, height: grande ? 300 : 190, width: double.infinity, excludeFromSemantics: true);
      final partes = [Expanded(flex: grande ? 1 : 0, child: letras), Expanded(flex: grande ? 1 : 0, child: foto)];
      return Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: grande ? Row(children: alReves ? partes.reversed.toList() : partes) : Column(children: [letras, foto]),
        ),
      );
    }

    return Marco(
      child: ListView(
        children: [
          Pagina(
            ancho: 980,
            children: [
              const Titulo('No solo proyectamos películas\nCREAMOS EXPERIENCIAS memorables'),
              cartel(
                'MISIÓN',
                'Que ir al cine sea un recuerdo para toda la familia: una sala cómoda, buena imagen y gente que te atiende bien.',
                const Color(0xFFFFC61A),
                'datos/imagenes/sherlock-fondo.jpg',
              ),
              cartel(
                'VISIÓN',
                'Ser el lugar donde la ciudad se encuentra a ver cine, desde los clásicos hasta lo que se estrena esta semana.',
                const Color(0xFFFF8A1F),
                'datos/imagenes/metropolis-fondo.jpg',
                alReves: true,
              ),
              cartel(
                'HISTORIA',
                'Dpelículas empezó en 2024, cuando cinco estudiantes se propusieron armar un cine de punta a punta: la cartelera, las butacas y todo lo que pasa detrás.',
                papel,
                'datos/imagenes/hombre-mosca-fondo.jpg',
              ),
              const SizedBox(height: 8),
              Center(
                child: FilledButton(onPressed: () => context.go('/'), child: const Text('Ver cartelera')),
              ),
            ],
          ),
          const Pie(),
        ],
      ),
    );
  }
}

class Contacto extends StatelessWidget {
  const Contacto({super.key});

  @override
  Widget build(BuildContext context) {
    Widget dato(IconData icono, String nombre, String valor, [VoidCallback? abrir]) => InkWell(
      onTap: abrir,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          spacing: 14,
          children: [
            Icon(icono, color: naranja),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$nombre: ',
                      style: const TextStyle(color: noche, fontWeight: FontWeight.w700),
                    ),
                    TextSpan(
                      text: valor,
                      style: abrir == null ? null : const TextStyle(decoration: TextDecoration.underline),
                    ),
                  ],
                ),
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ],
        ),
      ),
    );
    final datos = Tarjeta(
      relleno: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('¿Tienes preguntas o comentarios? Escríbenos o ven a vernos.', style: TextStyle(fontSize: 16)),
          const SizedBox(height: 12),
          dato(Icons.mail, 'Correo', _correo, () => _abrir(context, 'mailto:$_correo')),
          dato(Icons.phone, 'Teléfono', _telefono, () => _abrir(context, 'tel:${_telefono.replaceAll(' ', '')}')),
          dato(Icons.place, 'Dirección', _direccion, () => _verMapa(context)),
          dato(Icons.schedule, 'Horario', _horario),
          dato(Icons.facebook, 'Facebook', 'Dpelículas'),
          dato(Icons.camera_alt, 'Instagram', 'dpeliculas.ejemplo'),
        ],
      ),
    );
    return Marco(
      child: ListView(
        children: [
          Pagina(
            titulo: 'Contáctanos',
            ancho: 980,
            children: [
              if (esAncha(context))
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 20,
                    children: [
                      Expanded(child: datos),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Image.asset('datos/imagenes/sherlock-fondo.jpg', fit: BoxFit.cover, excludeFromSemantics: true),
                        ),
                      ),
                    ],
                  ),
                )
              else
                datos,
              const SizedBox(height: 24),
              Center(
                child: FilledButton.icon(onPressed: () => _verMapa(context), icon: const Icon(Icons.map), label: const Text('Ver ubicación en el mapa')),
              ),
            ],
          ),
          const Pie(),
        ],
      ),
    );
  }
}

/// El pie con los datos del cine y el mapa.
class Pie extends StatelessWidget {
  const Pie({super.key});

  @override
  Widget build(BuildContext context) {
    const datos = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text('Dpelículas', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
        Text(_horario),
        Text('Teléfono: $_telefono'),
        Text('Correo: $_correo'),
        Text(_direccion),
      ],
    );
    final mapa = Semantics(
      button: true,
      label: 'Mapa: $_direccion. Abrir en OpenStreetMap',
      excludeSemantics: true,
      child: Material(
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: () => _verMapa(context),
          child: SizedBox(
            height: 210,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(child: Image.asset('imagenes/mapa.jpg', fit: BoxFit.cover)),
                const Padding(
                  padding: EdgeInsets.only(bottom: 40),
                  child: Icon(Icons.location_on, size: 44, color: rojo),
                ),
                const Positioned(
                  right: 0,
                  bottom: 0,
                  child: ColoredBox(
                    color: Color(0xE6FFFFFF),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      child: Text('© OpenStreetMap', style: TextStyle(color: tinta, fontSize: 11)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return ColoredBox(
      color: const Color(0xFF39505A),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
            child: esAncha(context)
                ? Row(
                    children: [
                      const Expanded(child: datos),
                      Expanded(flex: 2, child: mapa),
                    ],
                  )
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 20, children: [datos, mapa]),
          ),
        ),
      ),
    );
  }
}
