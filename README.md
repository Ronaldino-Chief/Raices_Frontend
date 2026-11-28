# Raíces · Flutter Web

La app obtiene el catálogo y el pasaporte de la API Spring Boot de `Raices_Backend`. Las operaciones personales usan una sesión anónima. El navegador conserva esa sesión al recargar la página en el mismo origen.

## Arrancar la API con Neon

Desde `Raices_Backend`, con Java 21 y PowerShell, arranca el servidor. La conexión a Neon está configurada en `src/main/resources/application.properties`. El servidor habilita visitas de demostración y permite el origen `http://localhost:7357`.

```powershell
.\mvnw.cmd spring-boot:run
```

El arranque valida las tablas y columnas mapeadas y la vista de saldos de PostgreSQL. Si el esquema está incompleto, consulta el nombre de la tabla, vista o columna en la causa del error de Spring Boot. La aplicación deja el esquema existente intacto. Puedes comprobar el arranque con `Invoke-RestMethod http://localhost:8080/api/v1/health`.

## Arrancar Flutter Web

Desde `Raices_Frontend`, en una segunda terminal:

```powershell
flutter pub get
flutter run -d edge --web-hostname=localhost --web-port=7357
```

La API predeterminada es `http://localhost:8080/api/v1`. Para cambiarla, añade `--dart-define=API_BASE_URL=https://tu-servidor/api/v1`. Configura en Spring Boot `CORS_ALLOWED_ORIGINS` con el origen del navegador si cambias el puerto o el dominio. Las credenciales de PostgreSQL pertenecen al proceso Java.

Para trabajar sin servidor, añade `--dart-define=USE_MOCK_DATA=true`. Este modo usa sus propios datos de demostración.

## Rutas en el mapa

El mapa usa OpenStreetMap y el servicio público de OSRM para trazar las paradas en el orden elegido. El perfil público de OSRM calcula recorridos para vehículos. La opción **A pie** estima el tiempo sobre ese mismo trazado a 4,5 km/h, por lo que puede omitir caminos peatonales. Si falla OSRM, el mapa muestra una línea recta discontinua y una estimación de distancia y tiempo.

Para la demostración se proporcionan coordenadas aproximadas en el frontend para el [museo](https://www.openstreetmap.org/node/3655784336), la [plaza](https://www.openstreetmap.org/way/534421580) y la [iglesia](https://www.openstreetmap.org/node/3235135467) de San Lorenzo cuando faltan en la API. Los demás lugares necesitan coordenadas en el catálogo. El mapa indica las paradas sin ubicación.

## Comprobar el recorrido

1. En **Explorar**, abre un lugar y añádelo a tu ruta. Guarda la ruta en **Mis rutas** e inicia el recorrido.
2. Registra la visita desde la parada y completa la ruta. En **Pasaporte**, comprueba el sello, los puntos históricos y el saldo disponible.
3. Recarga la página. La ruta y el pasaporte deben volver a cargarse desde el servidor con la misma sesión. Una parada visitada aparece como **Visitado**.
4. En **Comunidad** y **Reto cultural** se muestran las historias y preguntas publicadas. El catálogo inicial del archivo incluye tres lugares y una recompensa. Las secciones sin publicaciones muestran un mensaje.

Ejecuta `flutter analyze`, `flutter test` y `flutter build web` para comprobar el frontend. Desde el backend, ejecuta `.\mvnw.cmd test` para las pruebas de servicios y de contrato HTTP. La prueba PostgreSQL opcional del archivo crea datos y requiere una base dedicada de pruebas.
