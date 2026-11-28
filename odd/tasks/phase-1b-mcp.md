# Fase 1b — Servidor MCP

Objetivo: cargar y consultar áreas, metas y planes desde cualquier cliente MCP (Claude Code, Antigravity u otro), sin instalar la app. Es una porción adelantada de la Fase 5.
Ramas: `feat/phase-1b` en `lifeforge-api`. Entrega: `ask-on-risk`. Tests: `uv run pytest`. Implementación: en Antigravity, una tarea por vez, leyendo este documento hasta `## Log`.

## Specs

- S1. Pedido del dueño (L1): "de echo me gustaria hacerlo por mcp desde aqui o donde sea si quiero".
- S2. Servidor MCP con el SDK oficial de Python (`mcp`, versión fijada), montado dentro de la API FastAPI por HTTP (streamable HTTP) en `/mcp`, sin un servicio aparte.
- S3. Autenticación con tokens personales de API: se crean, listan y revocan desde un script del servidor (como `scripts/create_user.py`); solo se guarda su hash; el valor se muestra una sola vez; cada token pertenece a un usuario y toda herramienta filtra por ese usuario. El login con contraseña y JWT no cambia.
- S4. Herramientas mínimas: listar, crear y editar áreas (nombre y color); listar metas (por área opcional); ver una meta con su plan; crear y editar una meta; registrar avance; agregar, editar, marcar hecha, reordenar y borrar acciones; marcar una meta cumplida o borrarla.
- S5. Las herramientas reutilizan los servicios de dominio existentes (`areas`, `goals`, `goal_actions`): mismas validaciones, mismo `updated_at` (hora del servidor), borrados lógicos y aislamiento por usuario; lo que se escribe por MCP baja a la app por la sincronización normal.
- S6. Criterio de cierre: el dueño carga sus metas reales desde un cliente MCP (S4 de la Fase 1).

Supuestos (por confirmar):
- A1. Los tokens no vencen; se revocan a mano. Formato con prefijo reconocible (por ejemplo `lfk_...`).
- A2. Sin interfaz para tokens en la app en esta fase.

## Tasks

Las tareas viven en FunWork (proyecto LifeForge, id 3); este documento queda como especificación.

| ID | Specs | Repo | Tarea | Ruta |
|---|---|---|---|---|
| T1 (#65) | S3, A1, A2 | api | Tokens personales de API: tabla, migración, servicio, script de alta/listado/revocación, verificación por hash, ADR-005 | Antigravity |
| T2 (#66) | S2, S4, S5 | api | Servidor MCP en `/mcp` con verificación de tokens y las herramientas de S4 sobre los servicios existentes | Antigravity |
| T2b (#78) | S4, S5 | api | Herramientas `create_area` y `update_area` en el MCP | Antigravity |
| T3 (#67) | S6 | api | Deploy, crear el token del dueño, conectar el cliente MCP y cargar las metas reales | inline |

## Log

- L1 (2026-11-26, pedido original): "de echo me gustaria hacerlo por mcp desde aqui o donde sea si quiero, python no tiene una libreria como la de mcp de laravel que uso en mis proyectos como funwork?"
- L2 (2026-11-26): el dueño decidió adelantarlo: "sí, adelantémoslo antes de la Fase 2". Riesgo: toca autenticación (ítem 2), así que T1 lleva su ADR y verificación independiente.
- L3 (2026-11-27): al probar el MCP en producción, `list_areas` devolvió vacío: las áreas por defecto las crea la app (A3 de la Fase 1) y el MCP no podía crearlas, así que no se podía cargar ninguna meta. El dueño aprobó agregarlo: "sí, agregala y escribí el prompt". Se suma T2b y S4 incluye crear y editar áreas.
- L4 (2026-11-27): deploy, token y cliente MCP verificados; se crearon por MCP las 5 áreas por defecto. El dueño difiere la carga de metas reales (S6): "aun no quiero discutir sobre esto como dije lo dejare para cuando este todo listo y suba la aplicacion a google play y descargue la aplicacion". T3 queda abierta solo por S6, igual que T7 de la Fase 1.
