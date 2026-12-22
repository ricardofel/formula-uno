# Fórmula Uno

### Tiempos de vuelta que nunca se pierden, ni sin conexión

![Monoplaza violeta, marfil y lima visto de frente](docs/img/coche_portada.jpg)

**Una app móvil, un servidor y un monoplaza en 3D hecho desde cero.**

---

## 1. El problema

- En la pista, la conexión falla.
- Si la app depende de la red, se pierden tiempos.
- Si se reenvía a ciegas, se duplican.

> **La idea:** guardar primero, sincronizar después.

---

## 2. La solución

![Vista general: teléfono con SQLite y servidor con PostgreSQL](docs/img/diagrama_general.svg)

- **El teléfono** funciona solo.
- **El servidor** decide la clasificación oficial.
- **Un botón** los pone de acuerdo.

---

## 3. El monoplaza

![Vista lateral del monoplaza](docs/img/coche_lateral.jpg)

**Modelado en Blender y pensado para móvil.**

| 23 792 | 8 | 0 | 500 KB |
|:---:|:---:|:---:|:---:|
| triángulos | materiales | texturas | de archivo |

- Diseño ficticio: equipo, colores y dorsal propios.
- Viaja dentro de la app: no se descarga nada.
- Se genera con un script: cambiarlo es volver a ejecutarlo.

| Frontal | Trasera |
|:---:|:---:|
| ![Vista frontal](docs/img/coche_frontal.jpg) | ![Vista trasera](docs/img/coche_trasera.jpg) |
| **Cabina y halo** | **Desde arriba** |
| ![Cabina con piloto y halo](docs/img/coche_cabina.jpg) | ![Vista superior](docs/img/coche_superior.jpg) |

---

## 4. El viaje de una vuelta

![Cuatro pasos: correr, guardar, enviar y confirmar](docs/img/diagrama_sincronizacion.svg)

- Cada vuelta nace con un **id único**.
- ¿Llega dos veces? El servidor la reconoce.
- ¿Se corta la red? Se reintenta sin miedo.

---

## 5. El servidor por dentro

![Tres capas: presentation y persistence dependen de business](docs/img/diagrama_capas.svg)

- **presentation** habla HTTP.
- **business** pone las reglas.
- **persistence** guarda los datos.

**Una regla de ejemplo:** una vuelta de 40 segundos o menos se rechaza.

---

## 6. Demostración

1. Activar el **modo avión**.
2. Registrar **tres vueltas**.
3. Cerrar la app y volver a abrirla: **siguen ahí**.
4. Recuperar el wifi y pulsar **Sincronizar**.
5. Ver la clasificación **oficial**.

---

## 7. Cómo sabemos que funciona

- **16 pruebas** en el servidor, sin base de datos.
- **14 pruebas** en la app, sin servidor.
- **1 prueba completa**: de la app a la API real.
- **20 envíos a la vez** de la misma vuelta: se guardó una sola.

---

## 8. Tecnologías

| Parte | Con qué |
|---|---|
| App | Flutter y SQLite |
| Servidor | Rust, Axum y PostgreSQL |
| Modelo 3D | Blender y glTF |
| Entorno | Docker Compose |

---

## Para cerrar

> **Guardar primero. Sincronizar después. No perder ni repetir una vuelta.**

Comandos y detalles técnicos: [README.md](README.md) y [docs/arquitectura.md](docs/arquitectura.md).
