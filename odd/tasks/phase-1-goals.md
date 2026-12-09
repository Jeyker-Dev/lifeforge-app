# Fase 1 — Metas

Objetivo: cargar metas reales por área, con métrica de avance, horas semanales objetivo y plan de acción, sincronizadas offline como `Area`.
Ramas: `feat/phase-1` en `lifeforge` y en `lifeforge-api`. Entrega: `ask-on-risk`. Tests: `uv run pytest` (API) y `flutter test` (app). Implementación: en Antigravity, una tarea por vez, leyendo este documento hasta `## Log`.

## Specs

- S1. Roadmap, Fase 1: "Áreas de vida (salud, carrera, finanzas, relaciones, ocio) editables."
- S2. Roadmap, Fase 1: "Metas por área, con métrica de avance y horas semanales objetivo."
  - Amendado (L7): la métrica es opcional. Una meta con métrica muestra avance real/objetivo en unidad. Una meta sin métrica muestra avance como acciones hechas sobre el total de su plan; sin acciones, no muestra barra de avance.
- S3. Roadmap, Fase 1: "Plan de acción por meta: tareas puntuales e hitos."
- S4. Criterio de cierre: "tengo cargadas mis metas reales (por ejemplo, conseguir trabajo) con su plan y sus horas objetivo."
- S5. Modelo aceptado por el dueño (L2):
  - **Meta (`Goal`):** área, título, "por qué importa" (opcional), fecha objetivo (opcional), métrica opcional (valor actual, valor objetivo, unidad; por ejemplo "3 de 10 entrevistas"), horas semanales objetivo, estado (activa o cumplida).
  - **Acción del plan (`GoalAction`):** pertenece a una meta; título, tipo (tarea o hito), hecha o no, orden. Sin progreso parcial de hitos ("2 de 3") por ahora.
  - **"Registrar avance":** cambia el valor actual de la métrica; sin historial por ahora.
- S6. Sincronización igual que `Area` (ADR-002): UUID generado en el cliente, gana el `updated_at` más nuevo (empate conserva lo guardado), borrado lógico con `deleted_at`, pull por cursor `server_updated_at` que incluye borrados, aislamiento por usuario.
- S7. Pantallas de referencia: `docs/areas/screens/metas.png` y `docs/areas/screens/detalle-meta.png`. Fuera de alcance en esta fase (ocultar o dejar vacío): tiempo de la semana, gráfico de 6 semanas, hábitos y rachas, "Planificar bloque", horarios de acciones ("Hoy 14:00"), "Área descuidada".

Supuestos (por confirmar):
- A1. Borrar una meta borra lógicamente sus acciones en el cliente (cada acción viaja como su propio borrado); la API no hace cascada.
- A2. Una meta o acción cuya área o meta padre no existe para ese usuario se rechaza con 422.
- A3. Las áreas por defecto (salud, carrera, finanzas, relaciones, ocio) se crean desde la app la primera vez que no hay ninguna, no desde la API.

## Tasks

Las tareas viven en FunWork (proyecto LifeForge, id 3); este documento queda como especificación. Pasar la tarea a `Doing` antes de empezar y a `Done` con el commit al terminar.

| ID | FunWork | Specs | Repo | Ruta |
|---|---|---|---|---|
| T1 | #55 | S2, S5, S6, A2 | api | Antigravity |
| T2 | #56 | S3, S5, S6, A2 | api | Antigravity |
| T3 | #57 | S2, S3, S6, A1 | app | Antigravity |
| T4 | #58 | S1, A3 | app | Antigravity |
| T5 | #59 | S2, S7 | app | Antigravity |
| T6 | #60 | S3, S5, S7 | app | Antigravity |
| T7 | #61 | S4 | api | inline |
| T8 | — | S2 (L7), S5 | api | Antigravity |
| T9 | — | S2 (L7), S5 | app | Antigravity |

## Log

- L1 (2026-11-25, pedido original): "Yes, start Phase 1".
- L2 (2026-11-25): el dueño aceptó el modelo propuesto: "sí, ese modelo me sirve, armá el plan, recuerda que cuando toque implementar lo haremos con antigravity". T1–T6 se implementan en Antigravity; este documento es la especificación que debe leer.
- L3: pendiente de Fase 0 que sigue abierto: la prueba de S6 de la Fase 0 en un dispositivo real.
- L4 (2026-11-25): el dueño decidió mover las tareas a FunWork ("Yes, move to FunWork"). Creadas #55–#61 en el proyecto LifeForge (id 3); T1 en `Doing`.
- L5 (2026-11-25): T1 (`2fd11c5`) y T2 (`ee2f286`) verificados en `lifeforge-api` `feat/phase-1`: 146 tests, ruff y mypy limpios. Se quitó un bloque duplicado de Specs/Tasks de este documento.
- L6 (2026-11-26): T1–T6 mergeados a `main` y API desplegada (`26d4b65`, migraciones de `goals` y `goal_actions`). El dueño decidió diferir la carga de metas reales (S4): "quiero que miremos todo esto y lo armemos bien cuando la app ya este lista". T7 queda abierta solo por S4, igual que la prueba de S6 de la Fase 0.

- L7 (2026-12-01): el dueño, al cargar la meta "conseguir un segundo trabajo", no supo qué poner en avance, objetivo ni unidad. Decisión: "probemos mientras con la 1 entonces" (la métrica se hace opcional) y luego "sí, hacelo" (cambio en app y API). Consecuencias: migración de Drift v4 a v5 (columnas de métrica nullable) y migración de la API (campos de métrica opcionales en el modelo y en `create_goal` / `update_goal` del MCP). Requiere backup antes del deploy. Nuevas tareas T8 (API) y T9 (app); T1, T3 y T5 quedan como estaban y no se reabren.
