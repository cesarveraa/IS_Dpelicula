# Dpelículas

App para un cine: el público ve la cartelera, elige sus butacas y guarda sus tickets, y el personal maneja las películas, las salas, los horarios y las cuentas. Incluye la app para Android, el servidor y la base de datos.

<p>
  <img src="docs/inicio.webp" width="24%" alt="Inicio, con las próximas funciones">
  <img src="docs/butacas.webp" width="24%" alt="Plano de la sala con dos butacas elegidas">
  <img src="docs/tickets.webp" width="24%" alt="Los tickets comprados y las estrellas de las películas vistas">
  <img src="docs/cartelera.webp" width="24%" alt="La cartelera que arma la administración, por sala y por hora">
</p>

## Qué hace

**El público**

- Ve las funciones, las películas en estreno y las que vienen, con sus horarios por día y por sala.
- Elige las butacas en el plano de la sala. Si dos personas quieren la misma, se la lleva una sola.
- Tiene sus tickets a mano y califica las películas después de verlas.
- Crea su cuenta confirmando el correo, recupera la contraseña con un código y cambia su foto y sus datos.

**El personal**

- Registra y edita películas con su afiche, y corrige o anula tickets.
- La administración maneja también las salas, los clientes y los empleados, y ve qué opina el público.
- Arma la cartelera arrastrando cada película a una sala y una hora, o deja que se llene sola.
- Tiene un panel con siete gráficos: inicios de sesión, ventas, géneros y calificaciones.

La sesión se cierra después de una hora sin uso, y tres contraseñas equivocadas obligan a esperar.

## Cómo se llena sola la cartelera

Es un problema de transporte. Cada película ofrece una cantidad de funciones según su taquilla, cada sala a cada hora pide una, y se busca el reparto que junte más público. Empieza con la solución de la **esquina noroeste** y la mejora con **multiplicadores (MODI)** hasta que ningún cambio sume gente.

<p>
  <img src="docs/calculos.webp" width="80%" alt="Las matrices con la solución inicial y la mejor">
</p>

Con el cine de ejemplo, el público esperado pasa de 1176 a 1580 personas por día. La app muestra las matrices, los dos repartos y el grafo. El cálculo está en [`lib/reparto.dart`](lib/reparto.dart), y las pruebas lo comparan con 250 casos resueltos probando todas las combinaciones.

## Cómo correrla

Hace falta [Flutter](https://docs.flutter.dev/get-started/install). Así funciona sin servidor, con un cine de ejemplo guardado en el teléfono:

```bash
git clone https://github.com/cesarveraa/IS_Dpelicula.git
cd IS_Dpelicula
flutter run
```

Con el servidor hace falta además [Docker](https://docs.docker.com/get-started/get-docker/):

```bash
docker compose up --build -d
flutter run --dart-define=SERVIDOR=http://10.0.2.2:8000
```

`10.0.2.2` es esta computadora vista desde el emulador de Android. En un teléfono de la misma red, enciende el servidor con `ESCUCHA=0.0.0.0 docker compose up --build -d` y usa la IP de la computadora. Los correos con los códigos no salen a internet: se leen en `http://localhost:8025`.

Las cuentas de ejemplo usan la contraseña `Cine*2024`:

| Cuenta | Rol |
| --- | --- |
| `ana@example.com` | Cliente |
| `empleado@example.com` | Empleado |
| `admin@example.com` | Administración |

Para abrirlo a otras personas hay que usar `EJEMPLOS=0`, HTTPS y un servidor de correo propio (`CORREO_SERVIDOR`, `CORREO_DE`, `CORREO_USUARIO` y `CORREO_CLAVE`). La primera cuenta de administración se nombra en la base:

```bash
docker compose exec base psql -U postgres dpelicula -c "UPDATE cuentas SET rol = 'admin' WHERE correo = 'tu@correo.com'"
```

## Versión web

Se puede probar en [cesarveraa.github.io/IS_Dpelicula](https://cesarveraa.github.io/IS_Dpelicula/) con las cuentas de ejemplo. Lo que hagas se queda en ese navegador.

<p>
  <img src="docs/web.webp" width="80%" alt="Armar la cartelera en una pantalla ancha, con el menú al costado">
</p>

## Cómo está hecha

| Parte | Qué hay |
| --- | --- |
| [`lib/`](lib) | La app, en Flutter con Riverpod y go_router. Usa el servidor ([`servidor.dart`](lib/servidor.dart)) o los datos del propio teléfono ([`local.dart`](lib/local.dart)) |
| [`lib/pantallas/`](lib/pantallas) | Las pantallas |
| [`servidor/`](servidor) | La API, en Python con FastAPI, y la base PostgreSQL |
| [`datos/`](datos) | El cine de ejemplo: ocho clásicos del cine mudo con sus afiches |

La base de datos es la que cuida lo importante: no acepta dos tickets para la misma butaca ni dos funciones a la vez en una sala. Al cambiar la cartelera, las funciones que ya vendieron se quedan como están. Las contraseñas se guardan cifradas con scrypt y a las fotos se les quitan los datos de ubicación.

## Pruebas

```bash
flutter test
```

```bash
docker run -d --name dpel-pruebas -e POSTGRES_PASSWORD=dpel -e POSTGRES_DB=dpel -p 5461:5432 postgres:17-alpine
cd servidor
pip install -r requirements-pruebas.txt
pytest
```

En GitHub se corren además una prueba en Chrome y la app contra el servidor encendido con Docker. Las mismas comprobaciones se hacen con el servidor y con la demo, para que las dos se porten igual.

## Límites

- No cobra: el ticket queda registrado, sin pago en línea ni código para la entrada.
- El público esperado es una cuenta simple con la taquilla, la hora y el tamaño de la sala. Sirve para repartir las funciones, no para predecir ventas.
- Los precios son fijos por tipo de sala: 2D, 3D y VIP.
- El cine, sus datos de contacto, las calificaciones, la taquilla y las ventas de ejemplo son inventados.
- Se probó en un emulador de Android. Falta probarla en un teléfono.

## Equipo

La primera versión la hicimos entre abril y junio de 2024, para la universidad: Cesar Vera, Christian Mendoza, Ignacio Garcia, Jared Pimentel y Fernanda Mattos. Obtuvo el segundo lugar en su categoría en el Workshop 1-2024 de Ingeniería de Sistemas de la Universidad Católica Boliviana.

La versión de 2026 es de Cesar Vera: conserva el diseño y agrega el servidor propio, la demo sin servidor, el reparto que mejora la cartelera y las pruebas.

Los afiches y las fotos son de dominio público; la lista está en [`datos/imagenes/CREDITOS.md`](datos/imagenes/CREDITOS.md). Mapa: © colaboradores de [OpenStreetMap](https://www.openstreetmap.org/copyright). Letra: [Schibsted Grotesk](https://fonts.google.com/specimen/Schibsted+Grotesk), con licencia OFL.

## Contacto

Cesar Vera: [LinkedIn](https://www.linkedin.com/in/cesar-mateo-vera) o [cesar.vera.andrade@gmail.com](mailto:cesar.vera.andrade@gmail.com).
