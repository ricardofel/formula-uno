# Arquitectura

## Vista general

```mermaid
flowchart LR
    subgraph movil["App Flutter"]
        ui["ui"] --> logic["logic"]
        logic --> store["data: RaceStore"]
        logic --> api["data: RaceApi"]
        store --> sqlite[("SQLite")]
    end
    subgraph servidor["Docker Compose"]
        pres["presentation"] --> bus["business"]
        pers["persistence"] --> bus
        pers --> pg[("PostgreSQL")]
    end
    api -- "HTTP y JSON" --> pres
    blender["Blender"] -. "car.glb, al desarrollar" .-> ui
```

## Backend: tres capas

Las dependencias del código van en un solo sentido: `presentation → business ← persistence`.

| Capa | Responsabilidad | No hace |
|---|---|---|
| `presentation` | Rutas, JSON, códigos de estado y formato de los errores | Decidir si una vuelta es válida |
| `business` | Reglas, clasificación, puntos y el trait `RaceRepository` | Conocer HTTP o PostgreSQL |
| `persistence` | `PgRaceRepository`: consultas y migraciones | Aplicar reglas del juego |

`RaceRepository` se define en `business` y se implementa en `persistence`. Por eso las reglas se prueban con un repositorio en memoria, sin levantar nada. `main.rs` es el único archivo que conoce las tres capas.

### Por qué no se duplican las vueltas

El móvil genera el `id` de cada vuelta, que es la clave primaria. La inserción usa `ON CONFLICT DO NOTHING`: si dos envíos llegan a la vez, PostgreSQL acepta uno y el otro se compara con lo guardado. Si los datos coinciden es un duplicado; si no, un conflicto.

## App: SQLite es la fuente de verdad

| Carpeta | Responsabilidad |
|---|---|
| `domain` | Tipos sin dependencias |
| `data` | `RaceStore` es el único punto con SQL y `RaceApi` el único con HTTP |
| `logic` | Simulación, combinación de la clasificación y sincronización |
| `ui` | Widgets que muestran el estado y avisan de las pulsaciones |

Las pantallas leen siempre de SQLite. Lo que llega de la red se guarda primero ahí, así que la app se comporta igual con conexión y sin ella.

## Sincronización

```mermaid
sequenceDiagram
    participant U as Usuario
    participant A as App
    participant L as SQLite
    participant S as API
    U->>A: Sincronizar
    A->>L: leer vueltas pendientes
    loop grupos de hasta 500
        A->>S: POST /sync/batch
        S-->>A: un resultado por vuelta
        A->>L: marcar synced o rejected
    end
    loop cada circuito
        A->>S: GET /leaderboard con el último server_time
        S-->>A: clasificación completa o changed=false
        A->>L: guardar clasificación y server_time en una transacción
    end
```

| Si falla… | Qué ocurre |
|---|---|
| El envío | Las vueltas siguen `pending` y se reintentan |
| La respuesta, con las vueltas ya guardadas | El reintento recibe `duplicate` y las marca como `synced` |
| La descarga | Las vueltas ya están enviadas y se siguen viendo como provisionales |

El móvil no usa su propio reloj para pedir cambios: devuelve el `server_time` que recibió. El servidor lo calcula antes de consultar y le resta 5 segundos, para no perder vueltas que se estuvieran guardando en ese momento.
