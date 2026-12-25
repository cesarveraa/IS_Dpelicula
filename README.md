# Dpelícula

App en Flutter para un cine: el público saca sus entradas y el personal maneja salas, películas, cartelera y usuarios. Fue un proyecto de la universidad, hecho en equipo entre abril y junio de 2024.

## Qué hace

**Clientes**
- Ver la cartelera, los próximos estrenos y el detalle de cada película.
- Elegir función y butacas, reservar las entradas y verlas después. No incluye pago en línea.
- Registrarse con verificación de correo y editar su perfil.

**Personal**
- Registrar salas y películas.
- Armar la cartelera: las películas se reparten entre salas y horarios con el método de la esquina noroeste, y la app muestra las matrices y el grafo del cálculo.
- Administrar clientes y empleados según su rol.
- Panel con gráficos de actividad.

## Tecnología

Flutter, Riverpod, go_router y Firebase (Authentication, Firestore y Storage). Los gráficos usan fl_chart.

## Correrla

Necesita un proyecto propio de Firebase con Authentication (correo y contraseña), Firestore y Storage activados.

```bash
dart pub global activate flutterfire_cli
flutterfire configure      # genera lib/firebase_options.dart con tu proyecto
flutter pub get
flutter run -d chrome --dart-define=CLAVE_INICIAL=la-que-elijas
```

- `CLAVE_INICIAL` es la contraseña que la app prueba al eliminar un usuario desde la administración.
- Para el mapa, pon tu clave de Google Maps en `web/index.html`.

## Estado

Proyecto terminado como trabajo de la materia. Con Flutter 3.44 compila para web y abre la portada; las entradas y la administración necesitan una base propia y no se volvieron a probar con esa versión.

El cine es ficticio. Las imágenes y marcas que aparecen son de sus dueños y se usaron solo con fines académicos.

## Equipo

Cesar Vera, Christian Mendoza, Ignacio Garcia, Jared Pimentel y Fernanda Mattos.

## Contacto

Cesar Vera: [LinkedIn](https://www.linkedin.com/in/cesar-mateo-vera) o [cesar.vera.andrade@gmail.com](mailto:cesar.vera.andrade@gmail.com).
