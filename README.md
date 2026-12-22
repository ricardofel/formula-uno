# Fórmula Uno: tiempos de vuelta, offline-first

Proyecto didáctico con dos partes: una API en Rust (`backend/`) y una app Flutter (`mobile/`) que registra vueltas sin conexión y las sincroniza después. Los pilotos, equipos y circuitos son ficticios.

Para exponer el proyecto, usa [PRESENTACION.md](PRESENTACION.md). La explicación de las capas y del flujo de sincronización está en [docs/arquitectura.md](docs/arquitectura.md).

## Estructura

```text
.
├── Cargo.toml                  workspace de Rust
├── docker-compose.yml          API, PostgreSQL y Rust en contenedor
├── PRESENTACION.md             resumen para exponer
├── docs/                       arquitectura, fotos y diagramas
├── backend/
│   ├── Dockerfile
│   ├── migrations/             esquema y catálogo
│   └── src/
│       ├── main.rs             solo conecta las capas
│       ├── presentation/       HTTP: rutas, formatos y códigos de estado
│       ├── business/           reglas, clasificación y puntos
│       └── persistence/        PostgreSQL
├── blender/
│   ├── build_car.py            modela el monoplaza
│   ├── export_car.py           genera el .glb y la imagen fija
│   ├── render_photos.py        fotos de la presentación
│   ├── monoplaza.blend         escena generada por los scripts
│   └── modelo.blend            copia guardada desde Blender
└── mobile/
    ├── assets/                 car.glb y car_fallback.png
    ├── lib/
    │   ├── domain/             tipos
    │   ├── data/               SQLite, HTTP y datos iniciales
    │   ├── logic/              simulación, clasificación y sincronización
    │   └── ui/                 pantallas
    └── test/
```

## Backend

Solo necesitas Docker Desktop abierto.

```powershell
docker compose up --build
```

La API queda en `http://localhost:8080` y aplica las migraciones al arrancar. Para detenerla, `docker compose down`; con `-v` también borra los datos.

### Pruebas

Se ejecutan dentro de un contenedor, así que no hace falta un compilador de C en Windows. No usan PostgreSQL.

```powershell
docker compose run --rm cargo test
```

```powershell
docker compose run --rm cargo clippy --all-targets -- -D warnings
```

Con Rust y un enlazador instalados (Visual Studio Build Tools o MinGW-w64) también funciona `cargo test` directamente.

### Ejemplos con `curl`

Están escritos para Git Bash, macOS o Linux.

Registrar una vuelta. Responde `201` la primera vez, `200` si se repite igual, `409` si el `id` ya existe con otros datos y `422` si incumple una regla:

```bash
curl -i http://localhost:8080/laps -H 'content-type: application/json' -d '{
  "id": "3f2b8c1e-5a44-4c0e-9d57-0c1f6a2b7e10",
  "driver_id": "drv-01", "track_id": "trk-costa",
  "lap_ms": 71234, "recorded_at": "2026-01-01T12:00:00Z" }'
```

Enviar un lote de entre 1 y 500 vueltas. Aquí la primera es válida y la segunda se rechaza:

```bash
curl -i http://localhost:8080/sync/batch -H 'content-type: application/json' -d '{ "laps": [
  { "id": "8d0f4f0e-0c39-4c55-8f0b-5a8a4c1f2d11", "driver_id": "drv-02",
    "track_id": "trk-costa", "lap_ms": 70111, "recorded_at": "2026-01-01T12:01:00Z" },
  { "id": "b7a1c6d2-93b4-4f0e-a1c7-2f6f0d9e3c22", "driver_id": "drv-03",
    "track_id": "trk-costa", "lap_ms": 30000, "recorded_at": "2026-01-01T12:02:00Z" } ] }'
```

Consultar la clasificación, completa o solo si hay cambios:

```bash
curl 'http://localhost:8080/leaderboard?track_id=trk-costa'
curl 'http://localhost:8080/leaderboard?track_id=trk-costa&updated_after=2026-01-01T12:00:00Z'
```

Circuitos: `trk-costa`, `trk-sierra` y `trk-puerto`. Pilotos: de `drv-01` a `drv-12`.

## App móvil

Con Flutter instalado, desde `mobile/`:

```powershell
flutter pub get
```

```powershell
flutter analyze
```

```powershell
flutter test
```

Con la API en marcha, esta variante añade una prueba de extremo a extremo que registra tres vueltas sin conexión, cierra la base, la reabre y sincroniza. Guarda esas vueltas en la API:

```powershell
flutter test --dart-define=E2E_API_URL=http://localhost:8080
```

### Ejecutarla en un dispositivo

Para compilar para Android hace falta el SDK de Android, aunque se use un teléfono físico: Flutter lo necesita para crear el APK. Para iPhone hace falta un Mac con Xcode.

La dirección de la API se elige al compilar:

| Dispositivo | `API_URL` |
|---|---|
| Emulador de Android | `http://10.0.2.2:8080` (por defecto) |
| Simulador de iOS | `http://localhost:8080` |
| Teléfono en la misma red wifi | `http://IP-DE-TU-PC:8080` |
| Android por cable USB | `http://localhost:8080` |

**Por wifi.** Busca la dirección IPv4 del ordenador con `ipconfig` y permite el puerto 8080 en el firewall de Windows para redes privadas:

```powershell
flutter run --dart-define=API_URL=http://192.168.1.50:8080
```

**Por cable.** Con la depuración USB activada, este comando hace que el puerto 8080 del teléfono llegue al ordenador, sin depender del wifi ni del firewall:

```powershell
adb reverse tcp:8080 tcp:8080
```

```powershell
flutter run --dart-define=API_URL=http://localhost:8080
```

**Con un APK para compartir.** Este comando genera `build/app/outputs/flutter-apk/app-profile.apk`, que se puede enviar e instalar sin cable. La dirección queda fija dentro del APK: si cambia la del ordenador, hay que volver a generarlo.

```powershell
flutter build apk --profile --target-platform android-arm,android-arm64 --dart-define=API_URL=http://192.168.1.50:8080
```

HTTP sin cifrar solo se permite en las compilaciones `debug` y `profile` de Android. En las de producción queda limitado a `127.0.0.1`, que el visor 3D usa dentro del teléfono; la API necesitaría HTTPS. En iOS se permite únicamente hacia la red local.

### Uso

1. En **Pista**, elige piloto y circuito y pulsa **Iniciar / Registrar vuelta**. A los 8 segundos la vuelta queda guardada en el teléfono, haya o no conexión.
2. En **Clasificación** aparece como provisional, junto con las vueltas de este teléfono y su estado.
3. Pulsa **Sincronizar** cuando haya conexión. Si falla, nada se pierde y se puede reintentar.

## Modelo 3D

El monoplaza se genera con un script, así que se puede ajustar y volver a exportar:

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python blender/build_car.py --python blender/export_car.py
```

Está pensado para móvil: 23 792 triángulos, 8 materiales, sin texturas y unos 500 KB. No usa compresión Draco porque el visor descargaría el decodificador de Internet y el coche no se vería en modo avión. Las ruedas son objetos independientes.

## Decisiones tomadas

- **Raíz del repositorio:** estaba vacía, sin el proyecto de `cargo new` que menciona el encargo. El workspace se creó desde cero.
- **Vuelta mal formada en un lote:** se rechaza solo esa, con el motivo `malformed_lap`. Los demás motivos son `lap_too_fast`, `unknown_driver`, `unknown_track` e `id_conflict`.
- **Errores no detallados en el encargo:** un lote vacío o de más de 500 vueltas y un circuito desconocido responden `422`; un JSON mal escrito o un parámetro ausente, `400`.
- **Fallo de la base a mitad de un lote:** responde `500`. El móvil reenvía el lote y las vueltas ya guardadas vuelven como `duplicate`.
- **Fechas:** se guardan con precisión de microsegundos, la de PostgreSQL, para que un reenvío idéntico no parezca distinto.
- **Clasificación:** se calcula en `business` leyendo todas las vueltas del circuito. Es simple y se prueba sin base de datos; con millones de vueltas convendría guardar la mejor de cada piloto.
- **Provisional:** es la fila que depende de una vuelta local que la última clasificación descargada no incluye. Cubre también el corte de conexión entre el envío y la descarga.
- **Puntos en la app:** la tabla está repetida en el móvil para estimar posiciones sin conexión. La oficial es la del servidor.
- **Aviso de carga del modelo:** si el visor no responde en 20 segundos, se muestra la imagen fija.
