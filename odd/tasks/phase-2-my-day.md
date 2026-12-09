# Fase 2 — Mi día

Objetivo: convertir las metas en horas reales con bloques planificados, registro de tiempo con un toque, notificaciones y planificado vs. real por semana, todo offline y sincronizado como `Area`.
Ramas: `feat/phase-2` en `lifeforge` y en `lifeforge-api`. Entrega: `ask-on-risk`. Tests: `uv run pytest` (API) y `flutter test` (app). Implementación: en Antigravity, una tarea por vez, leyendo este documento hasta `## Log`.

## Specs

- S1. Vista del día con time-blocking: "bloques asociados a una meta o a tiempo protegido (descanso, sueño, margen)". Entidad `time_blocks` (lo planificado): fecha, hora de inicio y fin, tipo `goal` o `protected`, título y nota opcional. Un bloque `goal` apunta siempre a una meta y opcionalmente a una de sus acciones; al elegir una acción, el título se completa con el de la acción. Un bloque `protected` lleva su clase (`rest`, `sleep`, `buffer`) y no apunta a ninguna meta.
- S2. Los bloques no se repiten. "Copiar día" copia los bloques de otro día elegido al día actual como bloques nuevos e independientes.
- S3. Registro de tiempo real "con un toque (iniciar y terminar), funcionando offline". Entidad `time_entries` (lo real): inicio, fin, `goal_id` opcional y `block_id` opcional. El cronómetro en curso vive solo en el celular (Drift) y sobrevive a cerrar la app o reiniciar el celular; la entrada se crea completa recién al tocar "Terminar". "Registrar tiempo" funciona con bloque o sin él.
- S4. Los registros de tiempo no se editan nunca (ADR-002): un registro mal hecho se borra (borrado lógico) y se carga uno nuevo. Al tocar "Terminar" después de más tiempo que el bloque planificado, o de varias horas sin bloque, la app ofrece ajustar la hora de fin antes de crear la entrada. La API rechaza cualquier cambio a una entrada existente salvo marcar `deleted_at`.
- S5. "Notificaciones locales al inicio de cada bloque", programadas en el celular sin servidor; se reprograman al crear, editar, borrar o copiar bloques y al bajar bloques por sincronización.
- S6. "Planificado vs. real por meta y por área en la semana": horas planificadas (suma de bloques `goal`) y reales (suma de entradas) por meta y por área, junto al objetivo semanal de cada meta. La pantalla "Hoy" muestra "Forjaste X h Y min hoy" y los anillos por área con real/objetivo, donde el objetivo de un área es la suma de las horas semanales de sus metas activas.
- S7. Sincronización: `time_blocks` y `time_entries` siguen el mismo patrón que `goals` (UUID del cliente, `updated_at` del servidor, `deleted_at`, outbox y cursor propios), en el orden `areas` → `goals` → `goal_actions` → `time_blocks` → `time_entries`. Borrar una meta borra sus bloques futuros, tanto desde la app como desde el MCP (`delete_goal`); sus entradas de tiempo se conservan. La app valida antes de guardar las mismas reglas que la API (solapamiento de bloques, meta activa, acción de la misma meta, entradas inmutables), para que un rechazo 4xx del servidor, que hoy descarta el cambio de la cola y deja la fila local sin subir, no ocurra en el uso normal.
- S8. Criterio de cierre: "uso LifeForge todos los días una semana y veo cuántas horas reales le dediqué a cada meta." Se verifica con el APK de release al terminar la app (ver `docs/roadmap.md`, "Publicación").

Supuestos (confirmados el 2026-11-28):
- A1. La semana empieza el lunes.
- A2. Los bloques de un mismo día no se pueden solapar; las entradas de tiempo sí (no se bloquea el registro real).
- A3. Inicio y fin se guardan como instantes UTC; la fecha del bloque y la semana se calculan en la zona horaria del celular.
- A4. Un bloque que cruza la medianoche (por ejemplo, sueño) pertenece al día en que empieza.
- A5. La pantalla "Semana" no está diseñada en Stitch; se diseña antes de T6.

## Tasks

Las tareas viven en FunWork (proyecto LifeForge, id 3); este documento queda como especificación.

| ID | Specs | Repo | Tarea | Ruta |
|---|---|---|---|---|
| T1 (#80) | S1, S3, S4, S7 | api | Tablas `time_blocks` y `time_entries`, migración, servicios y endpoints de sync; entradas inmutables salvo `deleted_at`; ampliar ADR-002 y `01-architecture.md` | Antigravity |
| T1b (#88) | S7 | api | `delete_goal` del MCP borra (lógicamente) en la misma transacción los bloques futuros de la meta; conserva bloques pasados y entradas | Antigravity |
| T2 (#81) | S7 | app | Tablas Drift, outbox, cursores y sincronización de bloques y entradas; borrado en cascada de bloques futuros al borrar una meta; validación local de las reglas de la API | Antigravity |
| T3 (#82) | S1, S2, A2, A4 | app | Pantalla "Hoy": línea del día, crear, editar y borrar bloques, "Copiar día" | Antigravity |
| T4 (#83) | S3, S4 | app | Cronómetro local (Empezar/Terminar), "Registrar tiempo" sin bloque, ajuste de hora de fin, borrar entradas, "Forjaste X hoy" | Antigravity |
| T5 (#84) | S5 | app | Notificaciones locales al inicio de cada bloque | Antigravity |
| T6 (#85) | S6, A1, A5 | app | Anillos por área en "Hoy" y pantalla "Semana" con planificado vs. real por meta y área | Antigravity |

## Log

- L1 (2026-11-28, pedido original): "veamos sobre la fase 2" → "Sí, arranquemos".
- L2 (2026-11-28): decisiones del dueño, todas con "sí, vamos con la A": el cronómetro en curso vive solo en el celular y la entrada se crea al terminar (se respeta ADR-002); los registros se corrigen borrando y volviendo a cargar, nunca editando; un bloque `goal` apunta a una meta obligatoria y a una acción opcional; los bloques no se repiten y se usa "Copiar día" (la repetición queda para los hábitos de la Fase 3).
- L3 (2026-11-28): la fase se construye sin publicar; S8 se verifica con el APK de release al terminar la app. Riesgo aceptado: el modelo de datos se diseña con cuidado porque corregirlo exige migraciones en Drift y en la API.
- L4 (2026-11-28): el dueño confirmó A1–A5: "Sí, confirmo".
- L5 (2026-11-28): verificada T1 (`cf5c977` api, `cc79ee8` app): 230 tests, ruff y mypy en verde. Costuras aprobadas por el dueño ("Sí, dale"): la app valida localmente las reglas de la API porque un 4xx descarta el cambio de la cola y deja la fila local sin subir (T2); `delete_goal` del MCP no borraba bloques futuros (se suma T1b, #88); un bloque de sueño que cruza la medianoche no se compara con los del día siguiente, aceptado según A2 y A4.
- L6 (2026-11-30): verificada T2 (#81, app) en `feat/phase-2`: `b874dd3`, `2b90196`, `fd1277a`, `3fcca0e`, `a0f683d`, `871956d`, `b48fba3`. `flutter test` 94 en verde, `dart format` y `flutter analyze` limpios, sin trailers de IA. Observación: `b48fba3` tiene 644 líneas, por encima de la guía de ~400; se acepta sin reabrir la tarea. Siguiente: T3 (#82).
- L7 (2026-11-30): verificada T3 (#82, app) en `feat/phase-2`: `42ed801`, `3c0a397`, `52dc092`, `ca549e6`, `99756be`. `flutter test` 110 en verde, `dart format` y `flutter analyze` limpios, sin trailers de IA. Decisión del dueño: "Copiar día" es todo o nada (`copyDay` transaccional, aborta ante cualquier conflicto). Observaciones: `52dc092` (857 líneas) y `99756be` (1306 líneas, reemplaza `HomeScreen` y mueve el CRUD de áreas a `/areas`) superan la guía de ~400; se aceptan sin reabrir la tarea. Siguiente: T4 (#83).
- L8 (2026-11-30): verificada T4 (#83, app) en `feat/phase-2`: `2262097`, `62bf2be`, `b254b07`, `987c8dc`, `1618b0c`, `6c8d75c`. `flutter test` 126 en verde, `dart format` y `flutter analyze` limpios, sin trailers de IA. Decisiones aplicadas: cronómetro solo local en `running_timers` (schema v3 a v4), entradas inmutables con borrado lógico, ajuste de fin al pasar el bloque o 3 h sin bloque. Observaciones: `2262097` (765 líneas, incluye código generado), `987c8dc` (550) y `6c8d75c` (778 agregadas, 109 borradas) superan la guía de ~400; se aceptan sin reabrir la tarea. El reporte decía "not pushed", pero la rama ya está en `origin`. Siguiente: T5 (#84).
- L9 (2026-12-01): verificada T5 (#84, app) en `feat/phase-2`: `9970d04`, `2c9047f`, `0d53737`. `flutter test` 132 en verde en HEAD (la primera corrida murió con código 137, probablemente por memoria; la segunda terminó bien), `dart format` y `flutter analyze` limpios, sin trailers de IA. Decisiones aplicadas: paquete `flutter_local_notifications` (riesgo item 5, único cambio en `pubspec.yaml`) con configuración Android, notificaciones al inicio de cada bloque reprogramadas en crear, editar, borrar, copiar día, cascada de meta y pull de sync (S5, A4). Observaciones: `0d53737` (455 líneas) supera la guía de ~400; se acepta sin reabrir la tarea. Pendiente: validar notificaciones en un teléfono real, no solo con tests. Siguiente: T6 (#85).
- L10 (2026-12-01): diseño de la pantalla "Semana" aprobado en Stitch (proyecto `7502043679311247552`, pantalla `2c204271dc974a0798b9c3522a198a3d`, "Semana — LifeForge"). El dueño aprobó sus diferencias con la spec y pidió no insistir con Stitch: los datos de muestra (noviembre de 2025, "Semana 47") se reemplazan por datos reales; el CTA "Planificar semana", el bloque de vista previa de semana vacía y las sugerencias de Stitch (versión interactiva, desglose diario) no se implementan. Se usa la estructura de la pantalla: selector de semana, resumen semanal, "POR ÁREA" y "POR META". Cierra A5 para T6. Siguiente: T6 (#85), pendiente de implementar en Antigravity.
- L11 (2026-12-01): verificada T6 (#85, app) en `feat/phase-2`: `af421ed`, `ac45423`, `24dd4b0`, `dcbad6a`. `flutter test` 148 en verde, `dart format` y `flutter analyze` limpios, sin trailers de IA. Pantalla "Semana" construida con datos reales según la aprobación de L10 (sin datos de muestra, sin CTA "Planificar semana", sin vista previa de semana vacía). Observación: `dcbad6a` (1240 líneas agregadas) supera la guía de ~400 y no fue declarado; se acepta sin reabrir la tarea. Cierra Fase 2 en código; pendientes: validar en teléfono real (S8, APK de release) y decidir si se borra `feat/phase-2` tras el merge. Siguiente: nada en Fase 2 salvo la verificación en dispositivo.
