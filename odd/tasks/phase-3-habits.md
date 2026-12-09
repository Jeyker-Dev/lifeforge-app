# Phase 3 — Hábitos

Objetivo: hábitos recurrentes ligados a una meta, con frecuencia semanal, racha y recordatorios locales. Rama: `feat/phase-3` desde `main`. Entrega: `ask-on-risk` (default). Test runner: `flutter test` (app), `uv run pytest` (API).

## Specs

- S1. Roadmap, Fase 3: "Hábitos recurrentes por meta, con frecuencia (por ejemplo, 3 veces por semana) y racha. Recordatorios locales de hábitos." El widget de pantalla de inicio queda fuera de esta fase (ver L3).
- S2. Un hábito pertenece a una meta. Campos: título (1 a 200 caracteres), `goal_id`, `frequency_per_week` (entero de 1 a 7), `reminder_time` (hora `HH:mm` opcional o `null`), estado (`active` o `paused`), y las marcas de sincronización del ADR-002 (`updated_at`, `deleted_at`).
- S3. Un check-in registra que el hábito se cumplió en una fecha (`YYYY-MM-DD`). Un hábito tiene como máximo un check-in por fecha. Campos: `habit_id`, `date`, `updated_at`, `deleted_at`.
- S4. Racha (confirmada en L4): una semana cumple el hábito si tiene al menos `frequency_per_week` check-ins. La racha es el número de semanas consecutivas que cumplen, contando hacia atrás desde la semana actual. La semana en curso no rompe la racha hasta que termine.
- S5. Recordatorio: si `reminder_time` no es `null`, la app programa una notificación local a esa hora cada día en que el hábito todavía no tiene check-in ese día. Reusa la configuración de notificaciones de Fase 2 T5.
- S6. Sincronización: `habits` y `habit_checks` siguen la misma regla de conflictos que metas (ADR-002): gana la última edición según `updated_at`, `server_updated_at` lo pone el servidor, `GET` con cursor, borrados incluidos.
- S7. Una meta borrada (`deleted_at`) oculta sus hábitos en la app, pero no los borra en la API.
- S8. Fuera de alcance: widget de pantalla de inicio (tarea aparte), revisión semanal (Fase 4), hábitos sin meta.

## Tasks

| ID | Specs | Route | Status | Commit |
|---|---|---|---|---|
| T1 | S2, S3, S6 | api | Todo | — |
| T2 | S2, S3, S7 | api | Todo | — |
| T3 | S2, S3, S6, S7 | app | Todo | — |
| T4 | S4 | app | Todo | — |
| T5 | S5 | app | Todo | — |
| T6 | S2 | app | Todo | — |
| T7 | S1, S8 | feature | Todo | — |

Orden: T1 → T2 → T3 → T4 → T5, con T6 (formulario y pantalla de hábitos) en paralelo a T4. T7 es la revisión final. Tareas del widget de pantalla de inicio: se crean en Keystone al cerrar Fase 3.

## Log

- L1 (2026-12-09): "pasemos a analizar la fase 3 para luego empezar a implemenftar"
- L2 (2026-12-09): análisis de Fase 3 presentado. Riesgos: dos entidades nuevas en API y app, migraciones de base (Drift v6, Alembic), backup antes del deploy. El roadmap pide una semana de uso real antes de cerrar Fase 2; no se cumplió todavía.
- L3 (2026-12-09): "Aparte (recomendado)". El widget de pantalla de inicio queda fuera de Fase 3 y va en una tarea aparte. Se propuso la definición de racha de S4 como supuesto; pendiente de confirmar.
- L4 (2026-12-09): "Sí, así". Se confirma la definición de racha de S4 (semanas consecutivas que cumplen la frecuencia).
