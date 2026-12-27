typedef Json = Map<String, dynamic>;

/// Algo que no se pudo hacer, con el mensaje para la persona.
class Falla implements Exception {
  const Falla(this.mensaje, [this.estado = 0, this.espera]);

  final String mensaje;

  /// El código HTTP; 0 si no se llegó al servidor.
  final int estado;

  /// Cuánto falta para poder volver a probar.
  final Duration? espera;

  @override
  String toString() => mensaje;
}

/// Las mismas reglas que el servidor, en claves.py.
const reglasClave = <(String, bool Function(String))>[
  ('8 caracteres', _largo),
  ('una mayúscula', _mayuscula),
  ('una minúscula', _minuscula),
  ('un número', _numero),
  ('un carácter especial (!@#\$&*~)', _especial),
];
bool _largo(String c) => c.runes.length >= 8;
bool _mayuscula(String c) => c.contains(RegExp(r'\p{Lu}', unicode: true));
bool _minuscula(String c) => c.contains(RegExp(r'\p{Ll}', unicode: true));
bool _numero(String c) => c.contains(RegExp(r'\d'));
bool _especial(String c) => c.contains(RegExp(r'[!@#$&*~]'));

String? faltaEnClave(String clave) {
  for (final (falta, cumple) in reglasClave) {
    if (!cumple(clave)) return 'La contraseña debe tener al menos $falta.';
  }
  return null;
}

bool esCorreo(String c) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(c.trim());

enum Rol {
  cliente('Cliente'),
  empleado('Empleado'),
  admin('Administrador');

  const Rol(this.nombre);
  final String nombre;
}

class Cuenta {
  Cuenta.deJson(Json j)
    : id = j['id'],
      correo = j['correo'],
      rol = Rol.values.byName(j['rol']),
      nombre = j['nombre'],
      ci = j['ci'],
      telefono = j['telefono'],
      direccion = j['direccion'],
      foto = j['foto'],
      cambiarClave = j['cambiar_clave'];

  final int id;
  final String correo, nombre, ci, telefono, direccion;
  final Rol rol;
  final String? foto;

  /// Entró con una clave temporal y le toca poner la suya.
  final bool cambiarClave;

  String get visible => nombre.isEmpty ? correo : nombre;
  bool get esPersonal => rol != Rol.cliente;
}

enum Estado {
  enCartelera('en cartelera'),
  pronto('muy pronto'),
  fuera('ya no disponible');

  const Estado(this.valor);
  final String valor;
  static Estado de(String v) => values.firstWhere((e) => e.valor == v);
}

const generosConocidos = ['Acción', 'Animación', 'Aventura', 'Ciencia ficción', 'Comedia', 'Documental', 'Drama', 'Fantasía', 'Misterio', 'Musical', 'Romance', 'Terror'];

class Pelicula {
  const Pelicula({
    this.id = 0,
    required this.titulo,
    required this.resumen,
    required this.calificacion,
    required this.estado,
    required this.generos,
    required this.directores,
    required this.actores,
    required this.minutos,
    required this.taquilla,
    this.afiche,
    this.fondo,
  });

  Pelicula.deJson(Json j)
    : id = j['id'],
      titulo = j['titulo'],
      resumen = j['resumen'],
      calificacion = (j['calificacion'] as num).toDouble(),
      estado = Estado.de(j['estado']),
      generos = List.from(j['generos']),
      directores = List.from(j['directores']),
      actores = List.from(j['actores']),
      minutos = j['minutos'],
      taquilla = j['taquilla'],
      afiche = j['afiche'],
      fondo = j['fondo'];

  final int id, minutos;
  final String titulo, resumen;
  final double calificacion;
  final Estado estado;
  final List<String> generos, directores, actores;

  /// Lo recaudado en otros cines, en dólares. Dice cuántas funciones le tocan en el reparto.
  final int taquilla;
  final String? afiche, fondo;

  Json aJson() => {
    'titulo': titulo,
    'resumen': resumen,
    'calificacion': calificacion,
    'estado': estado.valor,
    'generos': generos,
    'directores': directores,
    'actores': actores,
    'minutos': minutos,
    'taquilla': taquilla,
  };
}

const precios = {'2D': 30, '3D': 45, 'VIP': 60};

class Sala {
  const Sala({this.id = 0, required this.nombre, required this.tipo, required this.filas, required this.columnas});
  Sala.deJson(Json j) : id = j['id'], nombre = j['nombre'], tipo = j['tipo'], filas = j['filas'], columnas = j['columnas'];

  final int id, filas, columnas;
  final String nombre, tipo;

  int get butacas => filas * columnas;
  Json aJson() => {'nombre': nombre, 'tipo': tipo, 'filas': filas, 'columnas': columnas};
}

class Funcion {
  Funcion.deJson(Json j)
    : id = j['id'],
      pelicula = j['pelicula'],
      sala = j['sala'],
      inicio = DateTime.parse(j['inicio']),
      fin = DateTime.parse(j['fin']),
      precio = (j['precio'] as num).toDouble(),
      tipo = j['tipo'],
      libres = j['libres'];

  final int id, pelicula, sala, libres;
  final DateTime inicio, fin;
  final double precio;
  final String tipo;
}

typedef Butaca = ({int fila, int asiento});

class Entrada {
  Entrada.deJson(Json j)
    : id = j['id'],
      funcion = j['funcion'],
      pelicula = j['pelicula'],
      butaca = (fila: j['fila'], asiento: j['asiento']),
      precio = (j['precio'] as num).toDouble(),
      inicio = DateTime.parse(j['inicio']),
      sala = j['sala'],
      titulo = j['titulo'],
      cliente = j['cliente'] ?? '',
      vista = j['vista'] ?? false,
      puntos = j['puntos'];

  final int id, funcion, pelicula;
  final Butaca butaca;
  final double precio;
  final DateTime inicio;
  final String sala, titulo, cliente;

  /// La función ya terminó, así que se puede calificar.
  final bool vista;
  final int? puntos;
}

class Opinion {
  Opinion.deJson(Json j) : pelicula = j['pelicula'], titulo = j['titulo'], puntos = j['puntos'], cuando = DateTime.parse(j['cuando']);

  final int pelicula, puntos;
  final String titulo;
  final DateTime cuando;
}

/// Una función dentro de la cartelera que se está armando.
class Celda {
  const Celda(this.pelicula, this.sala, this.hora);

  final int pelicula, sala;
  final String hora;
  Json aJson() => {'pelicula': pelicula, 'sala': sala, 'hora': hora};
}

typedef Cantidad = ({String nombre, num n});

class Panel {
  Panel.deJson(Json j)
    : bien = j['bien'],
      mal = j['mal'],
      porPersona = [for (final x in j['por_persona']) (nombre: x['nombre'] as String, n: x['n'] as int)],
      porDia = [for (final x in j['por_dia']) (dia: DateTime.parse(x['dia']), n: x['n'] as int)],
      porHora = {for (final x in j['por_hora']) x['hora'] as int: x['n'] as int},
      ventas = [for (final x in j['ventas']) (nombre: x['nombre'] as String, n: x['n'] as int)],
      generos = [for (final x in j['generos']) (nombre: x['nombre'] as String, n: x['n'] as int)],
      promedios = [for (final x in j['generos']) (nombre: x['nombre'] as String, n: x['promedio'] as num)]..sort((a, b) => b.n.compareTo(a.n));

  final int bien, mal;
  final List<Cantidad> porPersona, ventas, generos, promedios;
  final List<({DateTime dia, int n})> porDia;
  final Map<int, int> porHora;
}
