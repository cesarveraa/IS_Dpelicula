-- Las horas van sin zona: son las del reloj del cine.
CREATE EXTENSION IF NOT EXISTS btree_gist;
CREATE TABLE IF NOT EXISTS imagenes (
  id text PRIMARY KEY,
  tipo text NOT NULL,
  datos bytea NOT NULL
);
CREATE TABLE IF NOT EXISTS cuentas (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  correo text NOT NULL UNIQUE,
  clave text NOT NULL,
  rol text NOT NULL CHECK (rol IN ('cliente', 'empleado', 'admin')),
  nombre text NOT NULL DEFAULT '',
  ci text NOT NULL DEFAULT '',
  telefono text NOT NULL DEFAULT '',
  direccion text NOT NULL DEFAULT '',
  foto text REFERENCES imagenes,
  verificada boolean NOT NULL DEFAULT false,
  -- El personal recibe una clave temporal y la cambia al entrar por primera vez.
  cambiar_clave boolean NOT NULL DEFAULT false
);
CREATE TABLE IF NOT EXISTS sesiones (
  huella text PRIMARY KEY,
  cuenta bigint NOT NULL REFERENCES cuentas ON DELETE CASCADE,
  vence timestamptz NOT NULL
);
CREATE TABLE IF NOT EXISTS codigos (
  cuenta bigint NOT NULL REFERENCES cuentas ON DELETE CASCADE,
  para text NOT NULL CHECK (para IN ('verificar', 'clave')),
  huella text NOT NULL,
  intentos int NOT NULL DEFAULT 0,
  vence timestamptz NOT NULL,
  PRIMARY KEY (cuenta, para)
);
CREATE TABLE IF NOT EXISTS entradas_al_sistema (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  correo text NOT NULL,
  origen text NOT NULL,
  bien boolean NOT NULL,
  cuando timestamp NOT NULL
);
CREATE INDEX IF NOT EXISTS por_correo ON entradas_al_sistema (correo, cuando);
CREATE TABLE IF NOT EXISTS peliculas (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  titulo text NOT NULL,
  resumen text NOT NULL,
  calificacion numeric(3, 1) NOT NULL CHECK (calificacion BETWEEN 1 AND 10),
  estado text NOT NULL CHECK (estado IN ('en cartelera', 'muy pronto', 'ya no disponible')),
  generos text[] NOT NULL,
  directores text[] NOT NULL,
  actores text[] NOT NULL,
  minutos int NOT NULL CHECK (minutos BETWEEN 1 AND 400),
  taquilla bigint NOT NULL DEFAULT 0 CHECK (taquilla >= 0),
  afiche text REFERENCES imagenes,
  fondo text REFERENCES imagenes
);
CREATE TABLE IF NOT EXISTS salas (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  nombre text NOT NULL UNIQUE,
  tipo text NOT NULL CHECK (tipo IN ('2D', '3D', 'VIP')),
  filas int NOT NULL CHECK (filas BETWEEN 1 AND 20),
  columnas int NOT NULL CHECK (columnas BETWEEN 1 AND 20)
);
CREATE TABLE IF NOT EXISTS funciones (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  pelicula bigint NOT NULL REFERENCES peliculas,
  sala bigint NOT NULL REFERENCES salas,
  inicio timestamp NOT NULL,
  fin timestamp NOT NULL,
  precio numeric(8, 2) NOT NULL CHECK (precio >= 0),
  CHECK (fin > inicio),
  -- En una sala no puede haber dos funciones a la vez.
  EXCLUDE USING gist (sala WITH =, tsrange(inicio, fin) WITH &&)
);
CREATE TABLE IF NOT EXISTS entradas (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  funcion bigint NOT NULL REFERENCES funciones,
  cuenta bigint NOT NULL REFERENCES cuentas,
  fila int NOT NULL CHECK (fila > 0),
  asiento int NOT NULL CHECK (asiento > 0),
  precio numeric(8, 2) NOT NULL CHECK (precio >= 0),
  comprada timestamp NOT NULL,
  -- Una butaca se vende una sola vez, aunque dos personas la pidan en el mismo instante.
  UNIQUE (funcion, fila, asiento)
);
CREATE INDEX IF NOT EXISTS por_cuenta ON entradas (cuenta);
CREATE TABLE IF NOT EXISTS opiniones (
  cuenta bigint NOT NULL REFERENCES cuentas ON DELETE CASCADE,
  pelicula bigint NOT NULL REFERENCES peliculas ON DELETE CASCADE,
  puntos int NOT NULL CHECK (puntos BETWEEN 1 AND 5),
  cuando timestamp NOT NULL,
  PRIMARY KEY (cuenta, pelicula)
);
