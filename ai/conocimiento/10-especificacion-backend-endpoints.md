# AboGator Backend — Especificación Técnica Completa y Catálogo de Endpoints

> **Versión de la API:** `0.1.0`  
> **Prefijo base:** `/v1`  
> **Documentación OpenAPI / Swagger:** `/v1/docs` y `/v1/openapi.json` *(Redoc deshabilitado)*  
> **Stack:** Python 3.12+ · FastAPI 0.115.5 · SQLAlchemy 2.0 (asyncpg) · PostgreSQL 16 · Alembic · Redis 7 · APScheduler  
> **Fuente de verdad:** Este documento refleja exactamente el código fuente implementado en el repositorio (routers, esquemas Pydantic, servicios, repositorios, modelos, migraciones y worker).

---

## Tabla de Contenido

1. [Arquitectura General y Stack](#1-arquitectura-general-y-stack)
2. [Variables de Entorno y Configuración](#2-variables-de-entorno-y-configuración)
3. [Convenciones Globales de la API](#3-convenciones-globales-de-la-api)
4. [Autenticación, Autorización y Seguridad](#4-autenticación-autorización-y-seguridad)
5. [Catálogo Completo de Errores](#5-catálogo-completo-de-errores)
6. [Catálogo Completo de Endpoints (47 Endpoints)](#6-catálogo-completo-de-endpoints-47-endpoints)
   - [6.1 Infraestructura (1)](#61-infraestructura)
   - [6.2 Autenticación `/v1/auth` (6)](#62-autenticación-v1auth)
   - [6.3 Cuenta, Perfil, Economía y Reto Diario `/v1/me` y `/v1/retos` (14)](#63-cuenta-perfil-economía-y-reto-diario)
   - [6.4 Contenido y Progreso `/v1/modulos` y `/v1/sprints` (3)](#64-contenido-y-progreso)
   - [6.5 Juego: Sprints `/v1/sprints` e `/v1/intentos` (5)](#65-juego-sprints)
   - [6.6 Juego: Exámenes Finales (Jefe de Crisis) `/v1/examenes` e `/v1/intentos` (4)](#66-juego-exámenes-finales-jefe-de-crisis)
   - [6.7 Sincronización Offline `/v1/sync` (1)](#67-sincronización-offline)
   - [6.8 Tienda `/v1/tienda` (2)](#68-tienda)
   - [6.9 Apelaciones (Repetición Espaciada) `/v1/apelaciones` (3)](#69-apelaciones-repetición-espaciada)
   - [6.10 Administración `/v1/admin` (8)](#610-administración-v1admin)
7. [Reglas de Negocio y Mecánicas de Juego](#7-reglas-de-negocio-y-mecánicas-de-juego)
8. [Esquema de Base de Datos y Datos Semilla](#8-esquema-de-base-de-datos-y-datos-semilla)
9. [Worker de Tareas en Segundo Plano](#9-worker-de-tareas-en-segundo-plano)
10. [Cifrado de Paquetes Offline (AES-256-GCM)](#10-cifrado-de-paquetes-offline-aes-256-gcm)
11. [Hallazgos Críticos y Brechas Actuales del Backend](#11-hallazgos-críticos-y-brechas-actuales-del-backend)
12. [Pruebas, CI/CD, Scripts Operativos y Benchmarks](#12-pruebas-cicd-scripts-operativos-y-benchmarks)

---

## 1. Arquitectura General y Stack

El proyecto sigue una arquitectura por dominios (**Domain-Driven / Layered**):

```text
app/
├── main.py                     # Creación de FastAPI, CORS, Request-ID, handlers globales y routers
├── core/
│   ├── config.py               # Pydantic Settings (.env)
│   ├── db.py                   # AsyncEngine (pool_size=10, max_overflow=20, timeout=2s)
│   ├── deps.py                 # Dependencias JWT (UsuarioActual, UsuarioAdmin) + rate limit
│   ├── errores.py              # Jerarquía ErrorNegocio y handler JSON uniforme
│   ├── rate_limit.py           # Contadores de ventana fija en Redis
│   ├── redis_client.py         # Cliente Redis asyncio (lazy init)
│   ├── reloj.py                # Reloj centralizado UTC (inyectable en pruebas)
│   ├── security.py             # bcrypt (12 rounds), JWT HS256, SHA-256, HMAC-SHA256 + AES-256-GCM
│   ├── correo.py               # Proveedor de correo usado por AuthServicio (mailpit / ses / simulado)
│   └── providers.py            # Proveedor de push (simulado / real stub) y correo alternativo
├── modelos/                    # Modelos ORM SQLAlchemy 2.0 (20 tablas + 11 enums PG)
├── esquemas/                   # Contratos Pydantic v2 (extra="forbid" en todos los inputs)
└── dominios/
    ├── auth/                   # Registro, login, refresh rotation, logout, recuperación
    ├── usuarios/               # Perfil, estado, preferencias, push, ARCO, borrado, inventario, logros, retos
    ├── contenido/              # Módulos, sprints y detalle de sprint
    ├── juego/                  # Sprints normales, respuestas, comodines y exámenes finales
    ├── sync/                   # Sincronización por lote de respuestas offline
    ├── tienda/                 # Catálogo y compra de comodines
    ├── apelaciones/            # Buzón y juicios de repetición espaciada
    └── admin/                  # CRUD/versionado de tarjetas, escenarios de jefe, comodines y métricas

worker/
├── scheduler.py                # APScheduler (AsyncIOScheduler) con 8 jobs periódicos
├── candado.py                  # Candado distribuido en Redis (SET NX EX)
├── ventana.py                  # Ventana horaria de notificaciones (09:00–21:00 hora local)
└── tareas/                     # 8 tareas autónomas

migraciones/                    # Alembic (0001_esquema.py, 0002_semillas.py)
scripts/                        # create_superadmin.py, seed_demo_cards.py
```

### Servicios en `docker-compose.yml`
| Servicio | Imagen / Comando | Puerto(s) | Función |
| :--- | :--- | :--- | :--- |
| `api` | `uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload` | `8000:8000` | API REST FastAPI |
| `worker` | `python -m worker.scheduler` | — | Tareas programadas (APScheduler) |
| `postgres` | `postgres:16-alpine` (`abogator`/`abogator`/`abogator`) | `5432:5432` | Base de datos relacional |
| `redis` | `redis:7-alpine` | `6379:6379` | Rate limiting y candados distribuidos |
| `mailpit` | `axllent/mailpit:latest` | `1025` (SMTP), `8025` (Web UI) | Bandeja de correo local para recuperación |

---

## 2. Variables de Entorno y Configuración

Definidas en `app/core/config.py` (`Configuracion`, insensible a mayúsculas, `extra="ignore"`):

| Variable | Tipo | Valor por defecto | Descripción |
| :--- | :--- | :--- | :--- |
| `DATABASE_URL` | `str` | `postgresql+asyncpg://abogator:abogator@localhost:5432/abogator` | URL async de PostgreSQL |
| `REDIS_URL` | `str` | `redis://localhost:6379/0` | URL de Redis |
| `JWT_SECRET` | `str` | `"dev-secret-cambiar-en-produccion-jwt-32chars"` | Clave de firma HS256 (mín. 32 chars en prod) |
| `PAQUETE_SECRET` | `str` | `"dev-secret-cambiar-en-produccion-paquete"` | Secreto maestro HMAC-SHA256 para paquetes offline |
| `API_BASE_URL` | `str` | `""` | Base URL pública del API |
| `FRONTEND_URL` | `str` | `"abogator://"` | Base URL / deep-link del cliente usada para el enlace de recuperación (`{FRONTEND_URL}/restablecer?token=...`) |
| `CORS_ORIGINS` | `list[str]` | `["http://localhost:3000"]` | Lista de orígenes permitidos en `CORSMiddleware` |
| `MULTIPLICADOR_PUNTAJE` | `int` (>=1) | `1` | Multiplicador de XP base por tarjeta correcta (`10 * MULTIPLICADOR_PUNTAJE`) |
| `XP_POR_NIVEL` | `int` (>=1) | `100` | XP requerida por nivel (`nivel = 1 + xp // XP_POR_NIVEL`) |
| `VIDAS_MAX` | `int` (>=1) | `5` | Máximo de vidas simultáneas |
| `VIDA_REGEN_SEGUNDOS` | `int` (>=1) | `7200` (2 h) | Tiempo de regeneración de 1 vida |
| `EXAMEN_SEGUNDOS_DECISION` | `int` (>=1) | `15` | Límite base de decisión en examen (si el escenario no lo define) |
| `EXAMEN_SEGUNDOS_CONTRA` | `int` (>=1) | `8` | Límite base de contraargumento en examen |
| `EXAMEN_TOLERANCIA_RED_S` | `int` (>=0) | `2` | Margen de tolerancia de red añadido al límite |
| `EXAMEN_TIEMPO_EXTENDIDO` | `float` (>=1.0) | `1.5` | Multiplicador de accesibilidad `tiempo_extendido` |
| `EXAMEN_PAUSA_MAX_S` | `int` (>=0) | `600` (10 min) | Tiempo máximo acumulado de pausa por examen |
| `APELACION_DIAS` | `list[int]` | `[3, 7, 14]` | Intervalos de revisión en días para etapas 1, 2 y 3 |
| `SOSPECHA_MIN_ACIERTOS` | `int` (>=1) | `5` | Número de aciertos rápidos para marcar `marcado_revision=True` |
| `SOSPECHA_SEGUNDOS` | `float` (>=0.1) | `2.0` | Umbral en segundos para considerar un acierto sospechosamente rápido |
| `ACCESS_TOKEN_MIN` | `int` (>=1) | `15` | Vigencia del JWT de acceso en minutos |
| `REFRESH_TOKEN_DIAS` | `int` (>=1) | `30` | Vigencia de la sesión de refresh token en días |
| `LOGIN_MAX_INTENTOS` | `int` (>=1) | `10` | Intentos máximos de login por IP+correo |
| `LOGIN_VENTANA_MIN` | `int` (>=1) | `15` | Ventana de rate limit para login en minutos |
| `RATE_LIMIT_USUARIO_MIN` | `int` (>=1) | `120` | Peticiones máximas por minuto por usuario autenticado |
| `ANONIMIZAR_DESPUES_DIAS` | `int` (>=1) | `30` | Días tras soft-delete para anonimizar datos personales |
| `VERSION_AVISO_PRIVACIDAD` | `str` | `"v0-prueba"` | Versión exacta exigida en `POST /v1/auth/registro` |
| `VERSION_TERMINOS` | `str` | `"v0-prueba"` | Versión exacta exigida en `POST /v1/auth/registro` |
| `ADMIN_EMAIL` | `str` | `""` | Correo del superadmin para `scripts/create_superadmin.py` |
| `ADMIN_PASSWORD` | `str` | `""` | Contraseña del superadmin para `scripts/create_superadmin.py` |
| `PUSH_BACKEND` | `"simulado" \| "real"` | `"simulado"` (`"real"` en `.env.example`) | Backend de notificaciones push (`real` usa `firebase-admin` FCM HTTP v1) |
| `FIREBASE_CREDENTIALS_PATH` | `str` | `""` | Ruta al JSON de Service Account de Firebase (ej. `/app/secrets/firebase-service-account.json`) |
| `FIREBASE_CREDENTIALS_JSON` | `str` | `""` | Alternativa sin archivo: JSON de credenciales serializado en una línea |
| `CORREO_BACKEND` | `"mailpit" \| "ses"` | `"mailpit"` | Backend de correo (`ses` lanza `NotImplementedError` en `app/core/correo.py`) |
| `MAILPIT_HOST` | `str` | `"mailpit"` | Host SMTP de Mailpit |
| `MAILPIT_PORT` | `int` | `1025` | Puerto SMTP de Mailpit |
| `CORREO_REMITENTE` | `str` | `"noreply@abogator.local"` | Dirección remitente de correos |

> **Nota:** `.env.example` lista `CORS_ORIGINS=["http://localhost:3000"]`, pero esta variable **no está declarada** en `app/core/config.py` ni utilizada en `app/main.py` (ver §11.1).

---

## 3. Convenciones Globales de la API

### Headers HTTP
- **Request:**
  - `Content-Type: application/json` en todos los `POST`, `PUT` y `PATCH` con cuerpo.
  - `Authorization: Bearer <access_token>` en todos los endpoints protegidos.
  - `X-Request-ID` *(opcional)*: Si el cliente lo envía, el backend lo preserva y lo refleja; si no, genera `req_<8_hex_chars>`.
  - `X-Forwarded-For` *(opcional / proxy)*: Usado en `/v1/auth/registro` (auditoría de consentimiento) y `/v1/auth/login` (clave de rate limit). Se toma la primera IP separada por coma.
- **Response:**
  - `X-Request-ID`: Siempre presente en todas las respuestas (exitosas o de error).
  - `Retry-After`: Presente en respuestas `429 DEMASIADAS_PETICIONES` con los segundos restantes hasta que expire la ventana en Redis.

### Validación Estricta de Payloads (`extra="forbid"`)
Todos los esquemas de entrada Pydantic usan `model_config = ConfigDict(extra="forbid")`. **Cualquier campo extra o mal escrito devuelve `422 Unprocessable Entity` con código `VALIDACION`.**

### Formato de Fechas, Zonas Horarias e Identificadores
- **Timestamps:** ISO-8601 con zona horaria UTC (`datetime` aware), ej. `"2026-11-29T06:25:00+00:00"` o `"2026-11-29T06:25:00Z"`.
- **Fechas sin hora (`fecha_reto`):** ISO-8601 `YYYY-MM-DD`, calculada en la zona horaria del usuario (`zona_horaria`, IANA, default `"America/Mexico_City"`).
- **IDs:**
  - `UUID v4` para `usuario`, `sesion_refresh`, `dispositivo_push`, `tarjeta`, `intento`, `respuesta`, `apelacion`, `juicio`, `certificado`.
  - `int` autoincremental para `modulo`, `sprint`, `movimiento_economia`.
  - `str` clave semántica para `comodin` (`"lupa"`, `"abogado"`, `"amparo"`, `"congelar_racha"`) e `insignia`.

### Idempotencia generada por cliente
Los siguientes endpoints aceptan un campo `id` (`UUID v4`) opcional en el cuerpo (si se omite, el servidor genera uno nuevo). Si se envía el mismo `id` en un reintento de red, el servidor devuelve el resultado existente sin duplicar efectos:
- `POST /v1/sprints/{id}/intentos` (`datos.id`)
- `POST /v1/examenes/{sprint_id}/intentos` (`datos.id`)
- `POST /v1/intentos/{id}/respuestas` (`datos.id`)
- `POST /v1/apelaciones/{id}/juicios` (`datos.id`)
- `POST /v1/sync/respuestas` (`respuestas[].id`, obligatorio en sync)

---

## 4. Autenticación, Autorización y Seguridad

### Access Token (JWT)
- **Algoritmo:** `HS256` firmado con `JWT_SECRET`.
- **Duración:** `ACCESS_TOKEN_MIN` (15 minutos por defecto).
- **Claims del payload:**
  ```json
  {
    "sub": "550e8400-e29b-41d4-a716-446655440000",
    "rol": "jugador",
    "perfil": "desarrollador",
    "exp": 1795934400
  }
  ```
- **Roles:** `"jugador"` | `"admin"`. Los endpoints `/v1/admin/*` exigen `rol == "admin"` (si no, devuelven `403 SIN_PERMISO`).
- **Validación:** Stateless sobre el JWT en `app/core/deps.py` (no consulta BD en la dependencia; sí verifica rate limit en Redis).

### Refresh Token y Rotación con Detección de Reutilización
- **Formato:** 32 bytes aleatorios en hexadecimal (64 caracteres).
- **Almacenamiento en BD:** Solo su hash `SHA-256` en `sesiones_refresh.token_hash`.
- **Duración:** `REFRESH_TOKEN_DIAS` (30 días por defecto).
- **Rotación:** Cada llamada a `POST /v1/auth/renovar` revoca el refresh token actual (`revocado_en`, `reemplazado_por`) y emite un par nuevo `(access_token, refresh_token)`.
- **Detección de reutilización:** Si se presenta un refresh token **ya revocado**, el backend **revoca TODAS las sesiones activas del usuario** y responde `401 NO_AUTENTICADO`.

### Contraseñas
- Regla de validación: mínimo **8 caracteres** y al menos **1 dígito numérico** (`0-9`).
- Hash: `bcrypt` con **12 rounds**.

### Rate Limiting (Redis — Ventana Fija)
| Ámbito | Clave Redis | Límite por defecto | Respuesta al exceder |
| :--- | :--- | :--- | :--- |
| Login | `rl:login:{ip}:{correo.lower()}` | 10 intentos / 15 min | `429 DEMASIADAS_PETICIONES` + header `Retry-After` |
| Usuario autenticado | `rl:usr:{usuario_id}` | 120 req / 60 seg | `429 DEMASIADAS_PETICIONES` + header `Retry-After` |

---

## 5. Catálogo Completo de Errores

Todas las respuestas de error siguen exactamente este sobre JSON:

```json
{
  "error": {
    "codigo": "CODIGO_DE_ERROR",
    "mensaje": "Mensaje legible para usuario o desarrollador.",
    "detalle": null,
    "request_id": "req_a1b2c3d4"
  }
}
```

### Tabla completa de códigos de error

| HTTP | `error.codigo` | Mensaje por defecto | Cuándo ocurre y estructura de `detalle` |
| :---: | :--- | :--- | :--- |
| `400` | `PETICION_INVALIDA` | `"La petición no es válida."` | Reglas de validación de negocio (consentimientos faltantes/versión distinta, token de recuperación inválido/usado/vencido, veredicto no reconocido, apelación no vencida, examen pausado, contraargumento pendiente, tarjeta no pertenece al intento, etc.). `detalle` suele ser `{"motivo": "..."}` o `{"campo": "...", "motivo": "..."}`. |
| `401` | `NO_AUTENTICADO` | `"Autenticación requerida."` | Falta header `Authorization: Bearer ...`, token malformado/firma inválida, o refresh token inexistente/expirado/reutilizado. |
| `401` | `TOKEN_EXPIRADO` | `"El token ha expirado."` | El JWT `access_token` superó su claim `exp`. El cliente debe invocar `POST /v1/auth/renovar`. |
| `401` | `CREDENCIALES_INVALIDAS` | `"Correo o contraseña incorrectos."` | Correo inexistente, contraseña incorrecta o `estado_cuenta != "activo"` en `POST /v1/auth/login`. |
| `403` | `SIN_VIDAS` | `"No tienes vidas disponibles."` | Intento de iniciar sprint o examen con `vidas_efectivas <= 0`. `detalle`: `{"proxima_vida_en": "<ISO-8601 | null>"}`. |
| `403` | `SPRINT_BLOQUEADO` | `"No puedes iniciar este sprint."` | Sprint no encontrado, bloqueado para el usuario, tipo incorrecto (sprint vs examen), sin suficientes tarjetas activas (`{"motivo": "contenido_insuficiente"}`), escenario de examen faltante (`{"motivo": "escenario_no_cargado"}`), <5 sprints previos completados (`{"motivo": "sprints_previos_incompletos"}`) o examen ya aprobado (`{"motivo": "examen_ya_aprobado"}`). |
| `403` | `SIN_PERMISO` | `"No tienes permiso para esta acción."` | Usuario no `admin` accediendo a `/v1/admin/*`, uso de comodines en intento de examen, o contraargumento en intento que no es examen. |
| `403` | `PAUSA_NO_PERMITIDA` | `"La pausa solo está disponible con tiempo extendido."` | Llamada a `POST /v1/intentos/{id}/pausa` cuando `preferencias.tiempo_extendido == false`. |
| `404` | `NO_ENCONTRADO` | `"Recurso no encontrado."` | Usuario, módulo, sprint, intento (o pertenece a otro usuario), tarjeta, apelación o comodín inexistente/inactivo. |
| `409` | `INTENTO_EN_CURSO` | `"Ya tienes un intento en curso."` | El usuario ya tiene otro intento en estado `en_curso`. `detalle`: `{"intento_id": "<uuid>"}`. |
| `409` | `INTENTO_CERRADO` | `"El intento ya está cerrado."` | Intento de enviar respuesta, usar comodín, abandonar o enviar contraargumento sobre un intento con `estado != "en_curso"`. |
| `409` | `YA_RESPONDIDA` | `"Esta tarjeta ya fue respondida en el intento."` | Se intenta responder por segunda vez (con distinto `respuesta.id`) una misma `tarjeta_id` dentro del mismo intento. |
| `409` | `EMAIL_EN_USO` | `"Este correo ya está registrado."` | Registro con un correo ya existente (comparación case-insensitive por `CITEXT` en PostgreSQL). |
| `409` | `COMODIN_YA_USADO` | `"Ya usaste este comodín en esta tarjeta o ya tienes uno activo."` | Se intenta activar `amparo` cuando `amparo_activo == true`, o reutilizar `lupa`/`abogado` en la misma tarjeta del intento. |
| `409` | `SALDO_INSUFICIENTE` | `"No tienes suficiente saldo para esta operación."` | Monedas insuficientes en compra (`detalle`: `{"monedas_actuales": int, "total_requerido": int}`) o inventario 0 al usar comodín (`detalle`: `{"comodin": str}`). |
| `409` | `PAUSA_AGOTADA` | `"Has agotado el tiempo de pausa para este examen."` | Al reanudar un examen se superó `EXAMEN_PAUSA_MAX_S` (600 s). El intento queda cerrado automáticamente como `abandonado`. |
| `422` | `VALIDACION` | `"Los datos enviados son inválidos."` | Error de validación Pydantic/FastAPI (tipo incorrecto, campo faltante, campo extra prohibido, patrón incumplido). `detalle`: `{"campos": [{"campo": "body -> correo", "error": "..."}]}`. |
| `429` | `DEMASIADAS_PETICIONES` | `"Demasiadas peticiones. Intenta más tarde."` | Rate limit superado. `detalle`: `{"retry_after": <int_segundos>}` + header `Retry-After`. |
| `500` | `ERROR_INTERNO` | `"Ocurrió un error interno. Intenta más tarde."` | Excepción no controlada. `detalle: null`. |

---

## 6. Catálogo Completo de Endpoints (47 Endpoints)

### Resumen Rápido de Rutas

| # | Método | Ruta | Auth | Status Éxito | Descripción |
| :---: | :---: | :--- | :---: | :---: | :--- |
| 1 | `GET` | `/v1/salud` | Pública | `200` / `503` | Health check (API, PostgreSQL, Redis) |
| 2 | `POST` | `/v1/auth/registro` | Pública | `201` | Registro de cuenta + consentimientos |
| 3 | `POST` | `/v1/auth/login` | Pública | `200` | Inicio de sesión (rate-limited) |
| 4 | `POST` | `/v1/auth/renovar` | Pública | `200` | Rotación de refresh token |
| 5 | `POST` | `/v1/auth/logout` | Pública | `200` | Cierre de sesión (revoca refresh token) |
| 6 | `POST` | `/v1/auth/recuperar` | Pública | `200` | Solicita correo de recuperación |
| 7 | `POST` | `/v1/auth/restablecer` | Pública | `200` | Cambia contraseña con token de correo |
| 8 | `GET` | `/v1/me` | Bearer | `200` | Datos de cuenta del usuario autenticado |
| 9 | `PATCH` | `/v1/me` | Bearer | `200` | Actualiza nombre, perfil o zona horaria |
| 10 | `DELETE` | `/v1/me` | Bearer | `204` | Solicita borrado de cuenta (soft-delete) |
| 11 | `GET` | `/v1/me/estado` | Bearer | `200` | Vidas (regen lazy), monedas, XP, nivel, racha, amparo |
| 12a | `GET` | `/v1/me/preferencias` | Bearer | `200` | Obtiene las preferencias guardadas del usuario |
| 12b | `PUT` | `/v1/me/preferencias` | Bearer | `200` | Guarda preferencias de accesibilidad/notificaciones |
| 13 | `POST` | `/v1/me/dispositivos` | Bearer | `201` | Registra/reactiva token de push (`android`/`ios`) |
| 14 | `GET` | `/v1/me/datos` | Bearer | `200` | Exportación de datos personales (ARCO) |
| 15 | `GET` | `/v1/me/inventario` | Bearer | `200` | Inventario de comodines |
| 16 | `GET` | `/v1/me/movimientos` | Bearer | `200` | Historial paginado de economía |
| 17 | `GET` | `/v1/me/perfil` | Bearer | `200` | Estadísticas de rendimiento del jugador |
| 18 | `GET` | `/v1/me/insignias` | Bearer | `200` | Catálogo de insignias con estado obtenida/pendiente |
| 19 | `GET` | `/v1/me/certificados` | Bearer | `200` | Certificados emitidos al usuario |
| 20 | `GET` | `/v1/retos/hoy` | Bearer | `200` | Reto diario (asignación lazy por zona horaria) |
| 21 | `GET` | `/v1/modulos` | Bearer | `200` | Lista módulos activos con progreso |
| 22 | `GET` | `/v1/modulos/{id}/sprints` | Bearer | `200` | Sprints de un módulo con progreso |
| 23 | `GET` | `/v1/sprints/{id}` | Bearer | `200` | Detalle e indicadores iniciales de un sprint |
| 24 | `POST` | `/v1/sprints/{id}/intentos` | Bearer | `201` | Inicia sprint y entrega paquete cifrado de 10 tarjetas |
| 25 | `POST` | `/v1/intentos/{id}/respuestas` | Bearer | `200` | Envía respuesta (sprint normal o decisión de examen) |
| 26 | `GET` | `/v1/intentos/{id}` | Bearer | `200` | Estado actual de un intento |
| 27 | `POST` | `/v1/intentos/{id}/abandonar` | Bearer | `200` | Abandona intento en curso |
| 28 | `POST` | `/v1/intentos/{id}/comodines` | Bearer | `200` | Usa comodín (`lupa`, `abogado`, `amparo`) en sprint |
| 29 | `POST` | `/v1/examenes/{sprint_id}/intentos` | Bearer | `201` | Inicia examen final (jefe de crisis) |
| 30 | `POST` | `/v1/intentos/{id}/contraargumento` | Bearer | `200` | Responde contraargumento del jefe en examen |
| 31 | `POST` | `/v1/intentos/{id}/pausa` | Bearer | `200` | Pausa examen (requiere `tiempo_extendido`) |
| 32 | `POST` | `/v1/intentos/{id}/reanudar` | Bearer | `200` | Reanuda examen pausado |
| 33 | `POST` | `/v1/sync/respuestas` | Bearer | `200` | Sincronización por lote (máx. 50 respuestas offline) |
| 34 | `GET` | `/v1/tienda` | Bearer | `200` | Catálogo de comodines activos en tienda |
| 35 | `POST` | `/v1/tienda/compras` | Bearer | `200` | Compra 1..10 unidades de un comodín |
| 36 | `GET` | `/v1/apelaciones` | Bearer | `200` | Buzón de apelaciones (`vencidas` y `proximas`) |
| 37 | `GET` | `/v1/apelaciones/{id}` | Bearer | `200` | Detalle de tarjeta para apelación vencida |
| 38 | `POST` | `/v1/apelaciones/{id}/juicios` | Bearer | `200` | Resuelve juicio de apelación |
| 39 | `GET` | `/v1/admin/tarjetas` | Admin | `200` | Lista tarjetas con filtros |
| 40 | `POST` | `/v1/admin/tarjetas` | Admin | `201` | Crea nueva tarjeta (v1, inactiva) |
| 41 | `PUT` | `/v1/admin/tarjetas/{id}` | Admin | `200` | Edita tarjeta activa creando nueva versión (v+1) |
| 42 | `PATCH` | `/v1/admin/tarjetas/{id}/estado` | Admin | `200` | Activa o desactiva una tarjeta |
| 43 | `POST` | `/v1/admin/escenarios` | Admin | `200` | Carga escenario de jefe en un sprint de examen |
| 44 | `PUT` | `/v1/admin/escenarios/{id}` | Admin | `200` | Reemplaza escenario de jefe de un sprint de examen |
| 45 | `PUT` | `/v1/admin/comodines/{id}` | Admin | `200` | Actualiza precio o estado activo de un comodín |
| 46 | `GET` | `/v1/admin/metricas` | Admin | `200` | Métricas agregadas de contenido y quiebras |

---

### 6.1 Infraestructura

#### 1. `GET /v1/salud`
- **Auth:** Pública.
- **Descripción:** Verifica conectividad con PostgreSQL (`SELECT 1`, timeout 1s) y Redis (`PING`, timeout 1s).
- **Respuesta `200 OK`** (si todo es `"ok"`) o **`503 Service Unavailable`** (si BD o Redis fallan):
  ```json
  {
    "api": "ok",
    "base_datos": "ok",
    "redis": "ok"
  }
  ```

---

### 6.2 Autenticación (`/v1/auth`)

#### 2. `POST /v1/auth/registro`
- **Auth:** Pública.
- **Status éxito:** `201 Created`.
- **Body (`RegistroInput`, `extra="forbid"`):**
  ```json
  {
    "nombre": "Ana López",
    "correo": "ana@ejemplo.com",
    "contrasena": "Password123",
    "perfil": "desarrollador",
    "consentimientos": [
      { "documento": "aviso_privacidad", "version": "v0-prueba" },
      { "documento": "terminos", "version": "v0-prueba" }
    ]
  }
  ```
- **Reglas de validación:**
  - `nombre`: `str`, longitud `1..80`.
  - `correo`: `EmailStr` válido, único (case-insensitive en BD).
  - `contrasena`: mínimo 8 caracteres y al menos 1 dígito.
  - `perfil`: opcional (default `"desarrollador"`). Valores permitidos: `"estudiante" | "desarrollador" | "legal"`.
  - `consentimientos`: lista de exactamente 2 objetos (`min_length=2, max_length=2`). Deben incluir `"aviso_privacidad"` y `"terminos"` con las versiones exactas configuradas en el servidor (`VERSION_AVISO_PRIVACIDAD` y `VERSION_TERMINOS`, default `"v0-prueba"`).
- **Efectos secundarios:** Crea usuario (`rol="jugador"`, `vidas=5`, `monedas=0`, `xp=0`, `nivel=1`, `zona_horaria="America/Mexico_City"`, preferencias por defecto, inventario en cero, reto del día), registra 2 consentimientos con IP, desbloquea Sprint 1 del Módulo 1 (`progreso_sprints.estado="disponible"`) y crea sesión refresh.
- **Respuesta `201 Created` (`TokensRespuesta`):**
  ```json
  {
    "access_token": "<jwt>",
    "refresh_token": "<64-hex-chars>",
    "token_type": "bearer"
  }
  ```
- **Errores:** `400 PETICION_INVALIDA` (consentimiento faltante o versión incorrecta), `409 EMAIL_EN_USO`, `422 VALIDACION`.

#### 3. `POST /v1/auth/login`
- **Auth:** Pública. Rate limit: 10 intentos / 15 min por `(IP, correo.lower())`.
- **Status éxito:** `200 OK`.
- **Body (`LoginInput`, `extra="forbid"`):**
  ```json
  {
    "correo": "ana@ejemplo.com",
    "contrasena": "Password123",
    "dispositivo": "iPhone 15 · iOS 18"
  }
  ```
  - `dispositivo`: opcional (`str | null`, máx. 80 chars).
- **Respuesta `200 OK` (`TokensRespuesta`):** Igual que registro.
- **Errores:** `401 CREDENCIALES_INVALIDAS` (también si `estado_cuenta != "activo"`), `422 VALIDACION`, `429 DEMASIADAS_PETICIONES`.

#### 4. `POST /v1/auth/renovar`
- **Auth:** Pública.
- **Status éxito:** `200 OK`.
- **Body (`RenovarInput`, `extra="forbid"`):**
  ```json
  {
    "refresh_token": "<64-hex-chars>"
  }
  ```
- **Comportamiento:** Rota el refresh token (revoca el anterior y genera uno nuevo con 30 días de vigencia). **Si el token enviado ya estaba revocado, revoca TODAS las sesiones activas del usuario y retorna `401`.**
- **Respuesta `200 OK` (`TokensRespuesta`):** Nuevo `access_token` y nuevo `refresh_token`.
- **Errores:** `401 NO_AUTENTICADO`, `422 VALIDACION`.

#### 5. `POST /v1/auth/logout`
- **Auth:** Pública. Idempotente.
- **Status éxito:** `200 OK`.
- **Body (`LogoutInput`, `extra="forbid"`):**
  ```json
  {
    "refresh_token": "<64-hex-chars>"
  }
  ```
- **Respuesta `200 OK` (`MensajeRespuesta`):**
  ```json
  { "mensaje": "Sesión cerrada correctamente." }
  ```

#### 6. `POST /v1/auth/recuperar`
- **Auth:** Pública. Siempre responde `200 OK` con el mismo mensaje (exista o no el correo) para evitar enumeración de usuarios.
- **Body (`RecuperarInput`, `extra="forbid"`):**
  ```json
  { "correo": "ana@ejemplo.com" }
  ```
- **Comportamiento:** Si existe el correo, invalida tokens de recuperación previos, genera uno nuevo válido por **30 minutos** y envía correo con enlace basado en `FRONTEND_URL` (p. ej. `abogator://restablecer?token={token_raw}` o `{FRONTEND_URL}/restablecer?token={token_raw}`).
- **Respuesta `200 OK` (`MensajeRespuesta`):**
  ```json
  { "mensaje": "Si el correo existe, recibirás un enlace en los próximos minutos." }
  ```

#### 7. `POST /v1/auth/restablecer`
- **Auth:** Pública.
- **Body (`RestablecerInput`, `extra="forbid"`):**
  ```json
  {
    "token": "<token_urlsafe>",
    "nueva_contrasena": "NuevaPassword9"
  }
  ```
- **Comportamiento:** Valida token (no usado, no vencido), actualiza contraseña con bcrypt y **revoca todas las sesiones refresh activas del usuario**.
- **Respuesta `200 OK` (`MensajeRespuesta`):**
  ```json
  { "mensaje": "Contraseña actualizada correctamente." }
  ```
- **Errores:** `400 PETICION_INVALIDA` (token inválido/usado/vencido), `422 VALIDACION`.

---

### 6.3 Cuenta, Perfil, Economía y Reto Diario

Todos los endpoints de esta sección requieren `Authorization: Bearer <access_token>`.

#### 8. `GET /v1/me`
- **Respuesta `200 OK` (`UsuarioRespuesta`):**
  ```json
  {
    "id": "550e8400-e29b-41d4-a716-446655440000",
    "nombre": "Ana López",
    "correo": "ana@ejemplo.com",
    "perfil": "desarrollador",
    "rol": "jugador",
    "estado_cuenta": "activo",
    "zona_horaria": "America/Mexico_City",
    "nivel": 1,
    "xp": 0,
    "monedas": 0,
    "racha_actual": 0,
    "racha_maxima": 0,
    "creado_en": "2026-11-29T06:00:00+00:00",
    "ultimo_acceso": "2026-11-29T06:10:00+00:00"
  }
  ```
- **Errores:** `401`, `404 NO_ENCONTRADO`, `429`.

#### 9. `PATCH /v1/me`
- **Body (`ActualizarCuentaInput`, `extra="forbid"`):** Todos los campos son opcionales (actualización parcial).
  ```json
  {
    "nombre": "Ana M. López",
    "perfil": "legal",
    "zona_horaria": "America/Monterrey"
  }
  ```
  - `nombre`: `1..80` chars.
  - `perfil`: `"estudiante" | "desarrollador" | "legal"`.
  - `zona_horaria`: máx. `60` chars (IANA recomendada, ej. `"America/Mexico_City"`, `"Europe/Madrid"`).
- **Respuesta `200 OK` (`UsuarioRespuesta`):** Usuario actualizado.
- **Errores:** `401`, `404`, `422`, `429`.

#### 10. `DELETE /v1/me`
- **Descripción:** Solicita borrado de cuenta (soft-delete). Cambia `estado_cuenta = "pendiente_borrado"`, registra `eliminado_en = now()` y revoca todas las sesiones refresh. El worker anonimizará los datos tras `ANONIMIZAR_DESPUES_DIAS` (30 días).
- **Respuesta:** `204 No Content` (cuerpo vacío).
- **Errores:** `401`, `404`, `429`.

#### 11. `GET /v1/me/estado`
- **Descripción:** Devuelve economía y vidas con cálculo **lazy** de regeneración (no escribe en BD).
- **Respuesta `200 OK` (`EstadoRespuesta`):**
  ```json
  {
    "vidas": 4,
    "vidas_max": 5,
    "proxima_vida_en": "2026-11-29T08:12:30+00:00",
    "monedas": 120,
    "xp": 240,
    "nivel": 3,
    "racha_actual": 4,
    "amparo_activo": false
  }
  ```
  - `proxima_vida_en`: `null` cuando `vidas == vidas_max`.

#### 12a. `GET /v1/me/preferencias`
- **Descripción:** Devuelve las preferencias actuales del usuario (o valores por defecto si estuviera vacío).
- **Respuesta `200 OK` (`Preferencias`):**
  ```json
  {
    "modo_oscuro": false,
    "escala_texto": 1.0,
    "etiquetas_lector": false,
    "botones_en_lugar_de_deslizar": false,
    "haptica": true,
    "tiempo_extendido": false,
    "reducir_animaciones": false,
    "notif_racha": true,
    "notif_apelaciones": true,
    "notif_vidas": true
  }
  ```

#### 12b. `PUT /v1/me/preferencias`
- **Descripción:** Reemplaza el objeto JSONB `preferencias` del usuario (los campos omitidos toman su valor por defecto).
- **Body (`Preferencias`, `extra="forbid"`):** Igual que `GET /v1/me/preferencias`.
  - `escala_texto`: `float`, rango `1.0 .. 2.0`.
  - `tiempo_extendido`: habilita multiplicador `1.5x` en relojes de examen y permite `POST /v1/intentos/{id}/pausa`.
- **Respuesta `200 OK` (`Preferencias`):** El mismo objeto guardado.

#### 13. `POST /v1/me/dispositivos`
- **Status éxito:** `201 Created`.
- **Body (`DispositivoInput`, `extra="forbid"`):**
  ```json
  {
    "plataforma": "android",
    "token": "fcm_token_largo_aqui"
  }
  ```
  - `plataforma`: regex `^(android|ios)$`.
  - `token`: `str`, `min_length=1`.
- **Comportamiento:** Si el `token` ya existe, lo reactiva (`activo=True`); si no, crea el registro.
- **Respuesta `201 Created` (`DispositivoRespuesta`):**
  ```json
  {
    "id": "550e8400-e29b-41d4-a716-446655440001",
    "plataforma": "android",
    "activo": true
  }
  ```

#### 14. `GET /v1/me/datos`
- **Descripción:** Exportación de datos personales (derechos ARCO).
- **Respuesta `200 OK` (`DatosPersonalesRespuesta`):**
  ```json
  {
    "id": "550e8400-e29b-41d4-a716-446655440000",
    "nombre": "Ana López",
    "correo": "ana@ejemplo.com",
    "perfil": "desarrollador",
    "zona_horaria": "America/Mexico_City",
    "creado_en": "2026-11-29T06:00:00+00:00",
    "consentimientos": [
      {
        "documento": "aviso_privacidad",
        "version": "v0-prueba",
        "aceptado_en": "2026-11-29T06:00:00+00:00",
        "ip": "127.0.0.1"
      }
    ],
    "dispositivos_push": [
      {
        "id": "550e8400-e29b-41d4-a716-446655440001",
        "plataforma": "android",
        "activo": true,
        "actualizado_en": "2026-11-29T06:05:00+00:00"
      }
    ]
  }
  ```

#### 15. `GET /v1/me/inventario`
- **Respuesta `200 OK` (`InventarioRespuesta`):**
  ```json
  {
    "inventario": {
      "lupa": 2,
      "abogado": 1,
      "amparo": 0,
      "congelar_racha": 1
    }
  }
  ```

#### 16. `GET /v1/me/movimientos`
- **Query Params:**
  - `pagina`: `int`, default `1`, `>= 1`.
  - `por_pagina`: `int`, default `20`, `1 .. 100`.
- **Ordenamiento:** `creado_en DESC`.
- **Respuesta `200 OK` (`MovimientosPaginados`):**
  ```json
  {
    "items": [
      {
        "id": 15,
        "recurso": "monedas",
        "cantidad": -60,
        "saldo_resultante": 40,
        "motivo": "compra",
        "detalle": {
          "comodin": "lupa",
          "cantidad_comprada": 1,
          "precio_unitario": 60
        },
        "creado_en": "2026-11-29T06:15:00+00:00"
      }
    ],
    "total": 1,
    "pagina": 1,
    "por_pagina": 20
  }
  ```
- **Valores posibles de `recurso`:** `"vidas" | "monedas" | "xp"`.
- **Valores emitidos de `motivo`:** `"compra"`, `"sprint"`, `"examen"`, `"error_tarjeta"`, `"error_examen"`, `"error_contraargumento"`, `"apelacion_ganada"`, `"reto_diario"`.

#### 17. `GET /v1/me/perfil`
- **Respuesta `200 OK` (`PerfilRespuesta`):**
  ```json
  {
    "precision_global": 84.5,
    "racha_actual": 4,
    "racha_maxima": 9,
    "sprints_perfectos": 2,
    "progreso_modulos": [
      {
        "modulo_id": 1,
        "numero": 1,
        "titulo": "Protección de datos",
        "sprints_completados": 3,
        "total_sprints": 6,
        "examen_aprobado": false
      }
    ]
  }
  ```
- **Notas:**
  - `precision_global`: porcentaje `0.0 .. 100.0` redondeado a 2 decimales (`aciertos / (aciertos + parciales + errores) * 100`).
  - `progreso_modulos`: calculado dinámicamente desde `ContenidoServicio.listar_modulos_con_progreso`.

#### 18. `GET /v1/me/insignias`
- **Respuesta `200 OK` (`list[InsigniaRespuesta]`):** Lista TODAS las insignias del catálogo indicando si el usuario la obtuvo.
  ```json
  [
    {
      "clave": "primer_sprint",
      "nombre": "Primer sprint",
      "descripcion": "Completar su primer sprint",
      "icono": "primer_sprint",
      "obtenida": true,
      "obtenida_en": "2026-11-29T06:20:00+00:00"
    }
  ]
  ```

#### 19. `GET /v1/me/certificados`
- **Respuesta `200 OK` (`list[CertificadoRespuesta]`):**
  ```json
  [
    {
      "folio": "AG-2026-1-000001",
      "modulo_numero": 1,
      "modulo_titulo": "Protección de datos",
      "emitido_en": "2026-11-29T06:45:00+00:00",
      "nombre_usuario": "Ana López"
    }
  ]
  ```

#### 20. `GET /v1/retos/hoy`
- **Descripción:** Obtiene el reto diario del usuario. Si `fecha_reto != hoy` (en `usuario.zona_horaria`), asigna y persiste automáticamente el reto correspondiente según `dia_del_anio % 4`.
- **Respuesta `200 OK` (`RetoRespuesta`):**
  ```json
  {
    "fecha_reto": "2026-11-29",
    "tipo": "aciertos_seguidos",
    "descripcion": "Acierta 3 tarjetas seguidas",
    "meta": 3,
    "avance": 1,
    "completado": false,
    "recompensa_monedas": 15
  }
  ```
- **Plantillas de `tipo`:**
  - `"aciertos_seguidos"` (meta: `3`, recompensa: `15`)
  - `"sprints_completados"` (meta: `1`, recompensa: `15`)
  - `"por_que_correctos"` (meta: `2`, recompensa: `15`)
  - `"evidencias_inspeccionadas"` (meta: `1`, recompensa: `15`)

---

### 6.4 Contenido y Progreso

Todos requieren `Authorization: Bearer <access_token>`.

#### 21. `GET /v1/modulos`
- **Descripción:** Lista módulos activos ordenados por `numero ASC` con el progreso del usuario autenticado.
- **Respuesta `200 OK` (`list[ModuloProgresoRespuesta]`):**
  ```json
  [
    {
      "id": 1,
      "numero": 1,
      "titulo": "Protección de datos",
      "etapa_startup": "Del Garage al MVP",
      "color_token": "modulo-1",
      "activo": true,
      "sprints_completados": 2,
      "total_sprints": 6,
      "examen_aprobado": false
    }
  ]
  ```
  - Nota: `total_sprints` incluye el examen final (6 por módulo en la semilla), y `sprints_completados` cuenta todos los registros con `estado == "completado"` (incluyendo el examen si está aprobado).

#### 22. `GET /v1/modulos/{id}/sprints`
- **Path Param:** `id: int` (ID del módulo).
- **Respuesta `200 OK` (`list[SprintRespuesta]`):** Ordenados por `orden ASC` (`1..5` sprints normales, `6` examen).
  ```json
  [
    {
      "id": 1,
      "modulo_id": 1,
      "orden": 1,
      "es_examen": false,
      "titulo": "Módulo 1 · Sprint 1",
      "objetivo": "Aprende los fundamentos del sprint 1 del módulo 1.",
      "estado": "disponible",
      "estrellas": 0,
      "mejor_aciertos": 0,
      "perfecto": false
    }
  ]
  ```
  - `estado`: `"bloqueado" | "disponible" | "completado"`.
- **Errores:** `404 NO_ENCONTRADO` (si el módulo no existe).

#### 23. `GET /v1/sprints/{id}`
- **Path Param:** `id: int` (ID del sprint).
- **Respuesta `200 OK` (`SprintIntroRespuesta`):**
  ```json
  {
    "id": 1,
    "modulo_id": 1,
    "orden": 1,
    "es_examen": false,
    "titulo": "Módulo 1 · Sprint 1",
    "objetivo": "Aprende los fundamentos del sprint 1 del módulo 1.",
    "ini_presupuesto": 70,
    "ini_reputacion": 60,
    "ini_velocidad": 50,
    "ini_riesgo": 25,
    "monedas_max": 60
  }
  ```
- **Errores:** `404 NO_ENCONTRADO`.

---

### 6.5 Juego: Sprints

Todos requieren `Authorization: Bearer <access_token>`.

#### 24. `POST /v1/sprints/{id}/intentos`
- **Path Param:** `id: int` (ID de un sprint normal, `es_examen == false`).
- **Status éxito:** `201 Created`.
- **Body (`IniciarSprintInput`, opcional, default `{}`):**
  ```json
  {
    "id": "11111111-2222-3333-4444-555555555555"
  }
  ```
  - `id`: UUID opcional para idempotencia. Si ya existe un intento con ese `id` perteneciente al usuario, reconstruye y devuelve el mismo paquete sin crear uno nuevo.
- **Precondiciones:**
  1. `vidas_efectivas > 0` (si no -> `403 SIN_VIDAS`).
  2. Sprint existe y `es_examen == false` (si no -> `403 SPRINT_BLOQUEADO`).
  3. `progreso_sprints.estado != "bloqueado"` (si no -> `403 SPRINT_BLOQUEADO`).
  4. No existe otro intento `en_curso` del usuario (si existe -> `409 INTENTO_EN_CURSO` con `detalle.intento_id`).
  5. El sprint tiene al menos **6 tarjetas `normal`**, **3 `evidencia`** y **1 `justificacion`** activas (si no -> `403 SPRINT_BLOQUEADO`, `detalle: {"motivo": "contenido_insuficiente"}`).
- **Selección de tarjetas:** Selecciona 6 normales + 3 evidencia + 1 justificación (priorizando tarjetas no vistas en los últimos 2 intentos de ese sprint) y mezcla el orden (1..10).
- **Respuesta `201 Created` (`PaqueteSprintRespuesta`):**
  ```json
  {
    "intento_id": "11111111-2222-3333-4444-555555555555",
    "clave_intento": "<base64 de 32 bytes AES-256>",
    "vidas": 5,
    "indicadores": {
      "presupuesto": 70,
      "reputacion": 60,
      "velocidad": 50,
      "riesgo_legal": 25
    },
    "tarjetas": [
      {
        "orden": 1,
        "tarjeta_id": "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
        "version": 1,
        "tipo": "evidencia",
        "categoria": "privacidad",
        "personaje_nombre": "Personaje 7",
        "personaje_rol": "Ingeniero de Software",
        "iniciales": "P7",
        "texto": "Situación 7: ...",
        "evidencia": {
          "formato": "codigo",
          "nombre_archivo": "tracker.js",
          "contenido_texto": "const tracker = new Analytics();\ntracker.recordKeystrokes();\ntracker.sendData();"
        },
        "micro_pregunta": {
          "tipo": "por_que",
          "enunciado": "¿Por qué esta acción es contraria a la ley?",
          "opciones": [
            { "id": 1, "texto": "Opción A" },
            { "id": 2, "texto": "Opción B" }
          ]
        },
        "resolucion_cifrada": "<base64 de nonce(12) || ciphertext || tag(16)>"
      }
    ]
  }
  ```
  - `evidencia` es `null` para tarjetas `normal` y `justificacion`.
  - Las opciones de `micro_pregunta` **no** incluyen `es_correcta` en texto claro; viene cifrado dentro de `resolucion_cifrada` (ver §10).
- **Errores:** `401`, `403 SIN_VIDAS`, `403 SPRINT_BLOQUEADO`, `404 NO_ENCONTRADO`, `409 INTENTO_EN_CURSO`, `422`.

#### 25. `POST /v1/intentos/{id}/respuestas`
- **Path Param:** `id: UUID` (ID del intento, aplica tanto a `sprint` como a `examen`).
- **Status éxito:** `200 OK`.
- **Body (`EnviarRespuestaInput`, `extra="forbid"`):**
  ```json
  {
    "id": "99999999-8888-7777-6666-555555555555",
    "tarjeta_id": "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
    "veredicto": "ilegal",
    "segundos": 6.4,
    "por_que_opcion_id": 1,
    "lineas_subrayadas": [2],
    "justificacion_opcion_id": null,
    "respondido_en": "2026-11-29T06:22:10+00:00"
  }
  ```
  - `id`: UUID opcional (default generado por servidor). Usar UUID generado en cliente para idempotencia.
  - `tarjeta_id`: UUID de la tarjeta respondida (debe estar en `tarjetas_asignadas` del intento).
  - `veredicto`: `"legal" | "ilegal" | "condicional" | "escalar"` (aunque el tipo Pydantic permite `None`, el servicio rechaza `None` o valores fuera de los 4 veredictos con `400 PETICION_INVALIDA`).
  - `segundos`: `float >= 0.0`. **Atención:** en PostgreSQL la columna `respuestas.segundos` es `NUMERIC(5, 2)` (valor máximo `999.99`); enviar `>= 1000.0` lanza `500 ERROR_INTERNO` (ver §11.14).
  - `por_que_opcion_id`: `int | null` (evaluado si el veredicto es `correcto`).
  - `lineas_subrayadas`: `list[int] | null` (1-indexed, evaluado en tarjetas `evidencia` si el veredicto es `correcto`; debe coincidir exactamente como conjunto con `lineas_infractoras`).
  - `justificacion_opcion_id`: `int | null` (evaluado en tarjetas `justificacion` si el veredicto es `correcto`).
  - `respondido_en`: `datetime | null` (timestamp local opcional del cliente).
- **Respuesta `200 OK` (`RespuestaEnvioRespuesta`):**
  ```json
  {
    "resultado": "correcto",
    "veredicto_correcto": "ilegal",
    "explicacion": "El monitoreo secreto viola...",
    "impacto": {
      "presupuesto": -5,
      "reputacion": 5,
      "velocidad": -10,
      "riesgo_legal": -20
    },
    "indicadores": {
      "presupuesto": 65,
      "reputacion": 65,
      "velocidad": 40,
      "riesgo_legal": 5
    },
    "recompensa": {
      "xp": 20,
      "monedas": 5,
      "bonos": ["por_que", "evidencia"]
    },
    "vidas": 5,
    "amparo_usado": false,
    "estado_intento": "en_curso",
    "siguiente_orden": 2,
    "cierre": null,
    "contraargumento": null,
    "siguiente_decision": null
  }
  ```
- **Cuando el intento cierra (10ª tarjeta o quiebra por `riesgo_legal >= 100` o `presupuesto <= 0`):**
  ```json
  "cierre": {
    "estado": "completado",
    "estrellas": 3,
    "xp_acreditada": 165,
    "monedas_acreditadas": 55,
    "indicadores": {
      "presupuesto": 65,
      "reputacion": 80,
      "velocidad": 45,
      "riesgo_legal": 10
    },
    "insignias_nuevas": ["primer_sprint", "sprint_perfecto"]
  }
  ```
  - En `quebrado`: `estrellas: 0`, `xp_acreditada: intento.xp_ganada`, `monedas_acreditadas: 0`, `insignias_nuevas: []`.
- **Diferencias en Examen Final:**
  - `impacto` es todo `0`, `bonos` es `[]`, `amparo_usado` es `false`.
  - Si `resultado == "correcto"`: devuelve **`contraargumento`** (`{ replica_jefe, fundamentos: [{ id, texto }], segundos_limite }`, sin exponer `es_correcta`) y `siguiente_decision: null`.
  - Si `resultado` es `"parcial"`, `"incorrecto"` o `"tiempo_agotado"` y el examen continúa (`cierre == null`): devuelve **`siguiente_decision`** (`DecisionExamen` con la siguiente tarjeta y `segundos_limite`) y `contraargumento: null`.
  - Si se excede el reloj del servidor devuelve `resultado: "tiempo_agotado"` y resta 1 vida.
- **Errores:** `400 PETICION_INVALIDA`, `401`, `404 NO_ENCONTRADO`, `409 INTENTO_CERRADO`, `409 YA_RESPONDIDA`, `422`.

#### 26. `GET /v1/intentos/{id}`
- **Path Param:** `id: UUID`.
- **Respuesta `200 OK` (`EstadoIntentoRespuesta`):**
  ```json
  {
    "id": "11111111-2222-3333-4444-555555555555",
    "sprint_id": 1,
    "tipo": "sprint",
    "estado": "en_curso",
    "vidas": 5,
    "indicadores": {
      "presupuesto": 65,
      "reputacion": 65,
      "velocidad": 40,
      "riesgo_legal": 5
    },
    "respuestas_completadas": 3,
    "total_tarjetas": 10,
    "xp_ganada": 40,
    "monedas_ganadas": 15,
    "clave_intento": "<base64>"
  }
  ```
- **Errores:** `401`, `404 NO_ENCONTRADO`.

#### 27. `POST /v1/intentos/{id}/abandonar`
- **Path Param:** `id: UUID`.
- **Descripción:** Cierra el intento como `abandonado` sin acreditar XP ni monedas acumuladas.
- **Respuesta `200 OK` (`AbandonarRespuesta`):**
  ```json
  {
    "id": "11111111-2222-3333-4444-555555555555",
    "estado": "abandonado",
    "mensaje": "El intento ha sido abandonado sin acreditación de puntos."
  }
  ```
- **Errores:** `401`, `404`, `409 INTENTO_CERRADO`.

#### 28. `POST /v1/intentos/{id}/comodines`
- **Path Param:** `id: UUID` (solo intentos de tipo `sprint`).
- **Body (`UsarComodinInput`, `extra="forbid"`):**
  ```json
  {
    "comodin": "lupa",
    "tarjeta_orden": 3
  }
  ```
  - `comodin`: `"lupa" | "abogado" | "amparo"` (`congelar_racha` NO se usa por endpoint; lo consume automáticamente el worker).
  - `tarjeta_orden`: `int (1..10)` — obligatorio para `"lupa"` y `"abogado"`, ignorado para `"amparo"`.
- **Respuesta `200 OK` (`UsarComodinRespuesta`):**
  - Para `"lupa"`:
    ```json
    {
      "comodin": "lupa",
      "efecto": {
        "palabras_trampa": ["secreto", "sin notificar"],
        "array_palabras_trampa": ["secreto", "sin notificar"]
      },
      "inventario": { "lupa": 1, "abogado": 1, "amparo": 0, "congelar_racha": 0 },
      "amparo_activo": false
    }
    ```
  - Para `"abogado"`:
    ```json
    {
      "comodin": "abogado",
      "efecto": { "nota_abogado": "El consentimiento expreso es indispensable..." },
      "inventario": { "lupa": 1, "abogado": 0, "amparo": 0, "congelar_racha": 0 },
      "amparo_activo": false
    }
    ```
  - Para `"amparo"`:
    ```json
    {
      "comodin": "amparo",
      "efecto": { "amparo_activo": true },
      "inventario": { "lupa": 1, "abogado": 0, "amparo": 0, "congelar_racha": 0 },
      "amparo_activo": true
    }
    ```
- **Errores:** `400 PETICION_INVALIDA`, `401`, `403 SIN_PERMISO` (si es examen), `404`, `409 INTENTO_CERRADO`, `409 SALDO_INSUFICIENTE`, `409 COMODIN_YA_USADO`.

---

### 6.6 Juego: Exámenes Finales (Jefe de Crisis)

Todos requieren `Authorization: Bearer <access_token>`.

#### 29. `POST /v1/examenes/{sprint_id}/intentos`
- **Path Param:** `sprint_id: int` (ID de un sprint con `es_examen == true`, ej. `6, 12, 18, 24`).
- **Status éxito:** `201 Created`.
- **Body (`IniciarExamenInput`, opcional, default `{}`):**
  ```json
  { "id": "22222222-3333-4444-5555-666666666666" }
  ```
- **Precondiciones:**
  1. `vidas_efectivas > 0` (`403 SIN_VIDAS`).
  2. Sprint existe y `es_examen == true` (`403 SPRINT_BLOQUEADO`).
  3. `sprint.escenario_jefe` cargado y con `decisiones` (`403 SPRINT_BLOQUEADO`, `motivo: "escenario_no_cargado"`).
  4. Al menos **5 sprints normales completados** en ese módulo (`403 SPRINT_BLOQUEADO`, `motivo: "sprints_previos_incompletos"`).
  5. Sin certificado previo para ese módulo (`403 SPRINT_BLOQUEADO`, `motivo: "examen_ya_aprobado"`).
  6. Sin otro intento `en_curso` (`409 INTENTO_EN_CURSO`).
- **Orden de decisiones:** Agrupa las 10 decisiones por `hora_crisis` en orden creciente `(0, 6, 24, 72)` y mezcla aleatoriamente dentro de cada grupo.
- **Respuesta `201 Created` (`IniciarExamenRespuesta`):**
  ```json
  {
    "intento_id": "22222222-3333-4444-5555-666666666666",
    "hp_jefe": 100,
    "vidas": 5,
    "titulo_crisis": "Brecha de Datos en Producción",
    "descripcion_crisis": "Descripción de la crisis...",
    "decision": {
      "orden": 1,
      "hora_crisis": 0,
      "tarjeta": {
        "id": "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
        "version": 1,
        "tipo": "normal",
        "categoria": "privacidad",
        "personaje_nombre": "Inspectora Vega",
        "personaje_rol": "Jefa de Crisis",
        "iniciales": "VEG",
        "texto": "Situación...",
        "evidencia": null
      },
      "segundos_limite": 17.0
    }
  }
  ```
  - `segundos_limite = segundos_decision * (1.5 si tiempo_extendido else 1.0) + EXAMEN_TOLERANCIA_RED_S`.

#### 30. `POST /v1/intentos/{id}/contraargumento`
- **Path Param:** `id: UUID` (intento de examen `en_curso`, no pausado).
- **Body (`ContraargumentoInput`, `extra="forbid"`):**
  ```json
  {
    "respuesta_id": "99999999-8888-7777-6666-555555555555",
    "fundamento_id": 1
  }
  ```
  - `respuesta_id`: UUID de la respuesta previa (la que acertó el veredicto).
  - `fundamento_id`: `int` (ID de uno de los 2 fundamentos de esa decisión).
- **Evaluación:**
  - Límite de tiempo: `segundos_contraargumento * (1.5 si tiempo_extendido else 1.0) + 2.0`.
  - Si `fund.es_correcta == true` y `elapsed <= limite_s`: `contraargumento_ok = true`, reduce `hp_jefe` en `dano_por_golpe` (mínimo `0`).
  - Si falla o excede el tiempo: `contraargumento_ok = false`, resta `1` vida y registra movimiento `"error_contraargumento"`.
- **Condiciones de cierre:**
  - `hp_jefe == 0` -> **Aprobado** (`estado: "completado"`, `estrellas: 3`, acredita XP y monedas, emite `Certificado` con folio `AG-{año}-{num_modulo}-{seq:06d}`, desbloquea Sprint 1 del siguiente módulo, otorga insignia `modulo_aprobado` y evalúa `racha_7`).
  - `vidas == 0` o se acaban las 10 decisiones con `hp_jefe > 0` -> **Reprobado** (`estado: "reprobado"`, acredita solo XP, `monedas_acreditadas: 0`).
- **Respuesta `200 OK` (`ContraargumentoRespuesta`):**
  ```json
  {
    "hp_jefe": 80,
    "vidas": 5,
    "contraargumento_ok": true,
    "siguiente_decision": {
      "orden": 2,
      "hora_crisis": 0,
      "tarjeta": { "...": "..." },
      "segundos_limite": 17.0
    },
    "cierre": null
  }
  ```
- **Idempotencia:** Si `resp.contraargumento_ok` ya no es `null`, devuelve el estado actual con `siguiente_decision: null` y `cierre: null`.
- **Errores:** `400 PETICION_INVALIDA`, `401`, `403 SIN_PERMISO`, `404`, `409 INTENTO_CERRADO`.

#### 31. `POST /v1/intentos/{id}/pausa`
- **Path Param:** `id: UUID`.
- **Precondición:** `usuario.preferencias.tiempo_extendido == true` (si no -> `403 PAUSA_NO_PERMITIDA`), intento es examen `en_curso` y no está pausado.
- **Respuesta `200 OK` (`PausaRespuesta`):**
  ```json
  {
    "pausado": true,
    "pausado_en": "2026-11-29T06:30:00+00:00",
    "pausa_acumulada_s": 0
  }
  ```
- **Errores:** `400 PETICION_INVALIDA`, `401`, `403 PAUSA_NO_PERMITIDA`, `404`.

#### 32. `POST /v1/intentos/{id}/reanudar`
- **Path Param:** `id: UUID`.
- **Comportamiento:** Suma el tiempo pausado a `pausa_acumulada_s`. Si supera `EXAMEN_PAUSA_MAX_S` (600s), cierra el intento como `abandonado` y responde `409 PAUSA_AGOTADA`. De lo contrario, descuenta el tiempo pausado del reloj de la decisión activa y la devuelve junto con `segundos_restantes`.
- **Respuesta `200 OK` (`ReanudarRespuesta`):**
  ```json
  {
    "pausado": false,
    "decision": {
      "orden": 1,
      "hora_crisis": 0,
      "tarjeta": { "...": "..." },
      "segundos_limite": 24.5
    },
    "segundos_restantes": 18.3
  }
  ```
- **Errores:** `400 PETICION_INVALIDA`, `401`, `404`, `409 PAUSA_AGOTADA`.

---

### 6.7 Sincronización Offline

#### 33. `POST /v1/sync/respuestas`
- **Auth:** Bearer.
- **Descripción:** Procesa secuencialmente un lote de hasta **50 respuestas** capturadas sin conexión (sprints normales) y devuelve el estado consolidado del jugador y los intentos afectados.
- **Body (`SyncRespuestasInput`, `extra="forbid"`):**
  ```json
  {
    "respuestas": [
      {
        "intento_id": "11111111-2222-3333-4444-555555555555",
        "id": "99999999-8888-7777-6666-555555555555",
        "tarjeta_id": "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
        "veredicto": "ilegal",
        "segundos": 5.2,
        "por_que_opcion_id": 1,
        "lineas_subrayadas": null,
        "justificacion_opcion_id": null,
        "respondido_en": "2026-11-29T06:20:00+00:00"
      }
    ]
  }
  ```
  - `respuestas`: lista de `0..50` elementos (`max_length=50`). **Debe enviarse en orden cronológico** para respetar quiebras y orden de cartas.
- **Respuesta `200 OK` (`SyncRespuestasRespuesta`):**
  ```json
  {
    "resultados": [
      {
        "id": "99999999-8888-7777-6666-555555555555",
        "estado": "aplicada",
        "resultado": "correcto",
        "motivo": null
      },
      {
        "id": "99999999-8888-7777-6666-555555555556",
        "estado": "duplicada",
        "resultado": null,
        "motivo": null
      },
      {
        "id": "99999999-8888-7777-6666-555555555557",
        "estado": "rechazada",
        "resultado": null,
        "motivo": "INTENTO_CERRADO"
      }
    ],
    "jugador": {
      "vidas": 5,
      "monedas": 55,
      "xp": 165,
      "nivel": 2,
      "racha_actual": 1,
      "amparo_activo": false
    },
    "intentos": [
      {
        "id": "11111111-2222-3333-4444-555555555555",
        "estado": "completado",
        "indicadores": {
          "presupuesto": 65,
          "reputacion": 75,
          "velocidad": 45,
          "riesgo_legal": 15
        },
        "cierre": {
          "estado": "completado",
          "estrellas": 3,
          "xp_acreditada": 165,
          "monedas_acreditadas": 55,
          "indicadores": {
            "presupuesto": 65,
            "reputacion": 75,
            "velocidad": 45,
            "riesgo_legal": 15
          },
          "insignias_nuevas": ["primer_sprint"]
        }
      }
    ]
  }
  ```
  - Valores de `resultados[].estado`: `"aplicada" | "duplicada" | "rechazada"`.
  - Si un elemento falla con error de negocio, no aborta el lote: marca ese ítem como `"rechazada"` con `motivo: exc.codigo`.

---

### 6.8 Tienda

Todos requieren `Authorization: Bearer <access_token>`.

#### 34. `GET /v1/tienda`
- **Descripción:** Lista los comodines activos ordenados por `precio ASC`.
- **Respuesta `200 OK` (`list[ComodinTiendaRespuesta]`):**
  ```json
  [
    {
      "clave": "lupa",
      "nombre": "Lupa de Auditor",
      "descripcion": "Lupa — resalta las palabras trampa de la tarjeta",
      "precio": 60,
      "permitido_en_examen": false
    },
    {
      "clave": "abogado",
      "nombre": "Abogado Senior",
      "descripcion": "Abogado — muestra el artículo o licencia exacta del caso",
      "precio": 90,
      "permitido_en_examen": false
    },
    {
      "clave": "congelar_racha",
      "nombre": "Congelar racha",
      "descripcion": "Congelar racha — conserva la racha un día sin jugar",
      "precio": 100,
      "permitido_en_examen": false
    },
    {
      "clave": "amparo",
      "nombre": "Amparo / Fianza",
      "descripcion": "Amparo — el siguiente error no quita vida",
      "precio": 120,
      "permitido_en_examen": false
    }
  ]
  ```

#### 35. `POST /v1/tienda/compras`
- **Body (`ComprarComodinInput`, `extra="forbid"`):**
  ```json
  {
    "comodin": "lupa",
    "cantidad": 2
  }
  ```
  - `comodin`: `^(lupa|abogado|amparo|congelar_racha)$`.
  - `cantidad`: `int`, `1..10`.
- **Respuesta `200 OK` (`CompraRespuesta`):**
  ```json
  {
    "monedas": 80,
    "inventario": {
      "lupa": 2,
      "abogado": 0,
      "amparo": 0,
      "congelar_racha": 0
    }
  }
  ```
- **Errores:** `401`, `404 NO_ENCONTRADO` (comodín inactivo/inexistente), `409 SALDO_INSUFICIENTE`, `422`.

---

### 6.9 Apelaciones (Repetición Espaciada)

Todos requieren `Authorization: Bearer <access_token>`.

#### 36. `GET /v1/apelaciones`
- **Descripción:** Buzón de apelaciones en estado `pendiente`, separadas en `vencidas` (`proxima_revision <= now()`) y `proximas` (`proxima_revision > now()`), ordenadas por `proxima_revision ASC`.
- **Respuesta `200 OK` (`BuzonApelacionesRespuesta`):**
  ```json
  {
    "vencidas": [
      {
        "id": "33333333-4444-5555-6666-777777777777",
        "tarjeta_id": "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
        "tarjeta_version": 1,
        "etapa": 1,
        "proxima_revision": "2026-11-28T10:00:00+00:00",
        "estado": "pendiente"
      }
    ],
    "proximas": []
  }
  ```

#### 37. `GET /v1/apelaciones/{id}`
- **Path Param:** `id: UUID`.
- **Precondición:** La apelación debe pertenecer al usuario y estar vencida (`proxima_revision <= now()`); si aún no vence -> `400 PETICION_INVALIDA`.
- **Respuesta `200 OK` (`DetalleApelacionRespuesta`):**
  ```json
  {
    "id": "33333333-4444-5555-6666-777777777777",
    "etapa": 1,
    "tarjeta_id": "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
    "tarjeta_version": 1,
    "texto": "Situación...",
    "categoria": "privacidad",
    "personaje_nombre": "Personaje 1",
    "personaje_rol": "Ingeniero de Software",
    "iniciales": "P1",
    "evidencia": null
  }
  ```
- **Errores:** `400 PETICION_INVALIDA` (no vencida todavía), `401`, `404 NO_ENCONTRADO`.

#### 38. `POST /v1/apelaciones/{id}/juicios`
- **Path Param:** `id: UUID`.
- **Body (`EnviarJuicioInput`, `extra="forbid"`):**
  ```json
  {
    "id": "44444444-5555-6666-7777-888888888888",
    "veredicto": "ilegal"
  }
  ```
  - `id`: UUID opcional para idempotencia.
  - `veredicto`: `^(legal|ilegal|condicional|escalar)$`.
- **Mecánica de repetición espaciada (`APELACION_DIAS = [3, 7, 14]`):**
  - Si `resultado == "correcto"`:
    - Etapa 1 -> pasa a Etapa 2, `proxima_revision = now() + 7 días`.
    - Etapa 2 -> pasa a Etapa 3, `proxima_revision = now() + 14 días`.
    - Etapa 3 -> `estado = "ganada"`, `proxima_revision = null` en respuesta; si `vidas < VIDAS_MAX`, recupera `+1` vida (`vida_recuperada = true`).
  - Si `resultado != "correcto"` (`parcial` o `incorrecto`):
    - Reinicia a Etapa 1, `proxima_revision = now() + 3 días`.
  - **Racha:** Resolver un juicio actualiza la racha diaria del usuario (`_actualizar_racha`).
- **Respuesta `200 OK` (`JuicioRespuesta`):**
  ```json
  {
    "resultado": "correcto",
    "vida_recuperada": false,
    "etapa": 2,
    "proxima_revision": "2026-12-06T06:25:00+00:00",
    "estado": "pendiente",
    "vidas": 4
  }
  ```
- **Errores:** `400 PETICION_INVALIDA` (no vencida o veredicto inválido), `401`, `404`, `422`.

---

### 6.10 Administración (`/v1/admin`)

Todos los endpoints de esta sección requieren `Authorization: Bearer <access_token>` con claim `rol == "admin"` (si no -> `403 SIN_PERMISO`). Todas las operaciones de escritura registran una entrada en `auditoria_admin`.

#### 39. `GET /v1/admin/tarjetas`
- **Query Params (todos opcionales):**
  - `sprint_id: int`
  - `tipo: str` (`"normal" | "evidencia" | "justificacion"`)
  - `activa: bool`
  - `version: int`
- **Orden:** `sprint_id ASC, version DESC`.
- **Respuesta `200 OK` (`list[TarjetaAdminRespuesta]`):**
  ```json
  [
    {
      "id": "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
      "version": 1,
      "sprint_id": 1,
      "tipo": "normal",
      "categoria": "privacidad",
      "personaje_nombre": "Personaje 1",
      "personaje_rol": "Ingeniero de Software",
      "iniciales": "P1",
      "texto": "Situación...",
      "explicacion": "Explicación...",
      "nota_abogado": "Nota...",
      "array_palabras_trampa": ["secreto", "sin notificar"],
      "contenido_interactivo": { "...": "..." },
      "activa": true,
      "actualizado_en": "2026-11-29T06:00:00+00:00"
    }
  ]
  ```

#### 40. `POST /v1/admin/tarjetas`
- **Status éxito:** `201 Created`.
- **Body (`CrearTarjetaInput`, `extra="forbid"`):**
  ```json
  {
    "sprint_id": 1,
    "tipo": "evidencia",
    "categoria": "privacidad",
    "personaje_nombre": "Carlos Ruiz",
    "personaje_rol": "Tech Lead",
    "iniciales": "CR",
    "texto": "El equipo propone registrar pulsaciones de teclado sin aviso.",
    "explicacion": "Viola el consentimiento informado según LFPDPPP.",
    "nota_abogado": "Art. 8 y 16 LFPDPPP.",
    "array_palabras_trampa": ["sin aviso"],
    "contenido_interactivo": {
      "veredictos": {
        "legal": { "resultado": "incorrecto", "d_presupuesto": 0, "d_reputacion": -5, "d_velocidad": 10, "d_riesgo": 25 },
        "ilegal": { "resultado": "correcto", "d_presupuesto": -5, "d_reputacion": 5, "d_velocidad": -10, "d_riesgo": -20 },
        "condicional": { "resultado": "parcial", "d_presupuesto": 0, "d_reputacion": 0, "d_velocidad": 0, "d_riesgo": 5 },
        "escalar": { "resultado": "incorrecto", "d_presupuesto": -10, "d_reputacion": 0, "d_velocidad": -5, "d_riesgo": 0 }
      },
      "evidencia": {
        "requerida": true,
        "formato": "codigo",
        "nombre_archivo": "tracker.js",
        "contenido_texto": "const t = new Tracker();\nt.recordKeys();\nt.send();",
        "lineas_infractoras": [2]
      },
      "micro_pregunta": {
        "tipo": "por_que",
        "enunciado": "¿Por qué es ilegal?",
        "opciones": [
          { "id": 1, "texto": "Falta consentimiento informado.", "es_correcta": true },
          { "id": 2, "texto": "Consume demasiada RAM.", "es_correcta": false }
        ]
      }
    }
  }
  ```
- **Reglas estrictas de `ContenidoInteractivo`:**
  - `veredictos`: exactamente 1 `"correcto"` y máximo 2 `"parcial"`. Deltas en `-100..100`.
  - `micro_pregunta.opciones`: exactamente 2 opciones, IDs únicos, exactamente 1 con `es_correcta: true`.
  - Coherencia según `tipo`:
    - `normal`: `evidencia` debe ser `null`, `micro_pregunta.tipo == "por_que"`.
    - `evidencia`: `evidencia` obligatoria con `requerida == true`, `lineas_infractoras` dentro de `1..num_lineas`, `micro_pregunta.tipo == "por_que"`.
    - `justificacion`: `evidencia` debe ser `null`, `micro_pregunta.tipo == "justificacion"`.
- **Nota:** La tarjeta se crea con `version = 1` y **`activa = false`** (requiere `PATCH /v1/admin/tarjetas/{id}/estado` para activarla).
- **Respuesta `201 Created` (`TarjetaAdminRespuesta`).**

#### 41. `PUT /v1/admin/tarjetas/{id}`
- **Path Param:** `id: UUID` (debe ser una tarjeta con `activa == true`, si no -> `400 PETICION_INVALIDA`).
- **Body (`EditarTarjetaInput`, `extra="forbid"`):** Todos los campos de `CrearTarjetaInput` pero opcionales.
- **Comportamiento (versionado inmutable):** Desactiva la tarjeta original (`activa = false`) y crea una **nueva fila** con un **nuevo UUID**, `version = vieja.version + 1` y `activa = true`.
- **Respuesta `200 OK` (`TarjetaAdminRespuesta`):** La nueva tarjeta (con su nuevo `id` y `version`).

#### 42. `PATCH /v1/admin/tarjetas/{id}/estado`
- **Path Param:** `id: UUID`.
- **Body (`EstadoTarjetaInput`, `extra="forbid"`):**
  ```json
  { "activa": true }
  ```
- **Comportamiento:** Si `activa == true`, revalida `contenido_interactivo` contra `tipo` antes de activar.
- **Respuesta `200 OK` (`TarjetaAdminRespuesta`).**

#### 43. `POST /v1/admin/escenarios`
- **Body (`CargarEscenarioInput`, `extra="forbid"`):**
  ```json
  {
    "sprint_id": 6,
    "escenario": {
      "nombre_jefe": "Inspectora Vega",
      "titulo_crisis": "Brecha de Datos en Producción",
      "descripcion": "Se detectó exfiltración masiva...",
      "hp_inicial": 100,
      "dano_por_golpe": 20,
      "segundos_decision": 15,
      "segundos_contraargumento": 8,
      "decisiones": [
        {
          "orden": 1,
          "tarjeta_id": "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
          "hora_crisis": 0,
          "replica_jefe": "¿Con qué fundamento legal bloqueas el despliegue?",
          "fundamentos": [
            { "id": 1, "texto": "Art. 19 LFPDPPP (medidas de seguridad)", "es_correcta": true },
            { "id": 2, "texto": "Política interna de vacaciones", "es_correcta": false }
          ]
        }
      ]
    }
  }
  ```
- **Validaciones de `EscenarioJefe`:**
  - `sprint_id` debe existir y tener `es_examen == true`.
  - Exactamente **10 decisiones**, con `orden` consecutivo `1..10`.
  - `hora_crisis` en `{0, 6, 24, 72}` y monótonamente no decreciente.
  - Cada `tarjeta_id` debe existir y pertenecer a un sprint del **mismo módulo**.
  - Cada decisión tiene exactamente 2 `fundamentos` (IDs únicos, exactamente 1 `es_correcta: true`).
- **Respuesta `200 OK`:** `{ "mensaje": "Escenario cargado exitosamente." }`.

#### 44. `PUT /v1/admin/escenarios/{id}`
- **Path Param:** `id: int` (`sprint_id` de examen).
- **Body (`ReemplazarEscenarioInput`, `extra="forbid"`):** `{ "escenario": <EscenarioJefe> }`.
- **Respuesta `200 OK`:** `{ "mensaje": "Escenario actualizado exitosamente." }`.

#### 45. `PUT /v1/admin/comodines/{id}`
- **Path Param:** `id: str` (clave del comodín: `"lupa" | "abogado" | "amparo" | "congelar_racha"`).
- **Body (`ActualizarComodinInput`, `extra="forbid"`):**
  ```json
  { "precio": 75, "activo": true }
  ```
  - `precio`: opcional, `int >= 1`.
  - `activo`: opcional, `bool`.
- **Respuesta `200 OK` (`ComodinAdminRespuesta`):** Incluye `clave`, `nombre`, `descripcion`, `precio`, `permitido_en_examen`, `activo`.

#### 46. `GET /v1/admin/metricas`
- **Respuesta `200 OK` (`MetricasAdminRespuesta`):**
  ```json
  {
    "tasa_acierto_tarjetas": [
      { "tarjeta_id": "aaaaaaaa-...", "total": 42, "tasa_acierto": 76.19 }
    ],
    "quiebras_por_sprint": [
      { "sprint_id": 1, "quiebras": 5 }
    ],
    "retencion_apelaciones": {
      "tasa_retencion": 68.5,
      "total_apelaciones": 54,
      "apelaciones_ganadas": 37
    }
  }
  ```

---

## 7. Reglas de Negocio y Mecánicas de Juego

### Vidas y Regeneración Lazy
- Máximo: `VIDAS_MAX = 5`. Regeneración: `1` vida cada `VIDA_REGEN_SEGUNDOS = 7200` segundos (2 horas).
- Fórmula:
  - `delta_s = (ahora - vidas_base_en).total_seconds()`
  - `regeneradas = floor(delta_s / 7200)`
  - `vidas_efectivas = min(5, vidas + regeneradas)`
  - Si `vidas_efectivas < 5`: `proxima_vida_en = ahora + (7200 - (delta_s % 7200))`
- Al perder una vida desde el máximo (`5 -> 4`), se reinicia `vidas_base_en = ahora`.
- Si `amparo_activo == true` y el jugador falla una tarjeta en sprint normal: **no pierde vida**, no se crea apelación, `amparo_activo` vuelve a `false` y `amparo_usado = true`. *(En examen final el amparo NO aplica).*

### Indicadores del Sprint y Quiebra
- 4 indicadores acotados en `[0, 100]`: `presupuesto` (ini 70), `reputacion` (ini 60), `velocidad` (ini 50), `riesgo_legal` (ini 25).
- **Quiebra inmediata** si tras cualquier respuesta: `riesgo_legal >= 100` **o** `presupuesto <= 0`.
  - Al quebrar: el intento cierra como `"quebrado"`, acredita la XP ganada hasta ese momento, pero **0 monedas**, **0 estrellas**, y no desbloquea el siguiente sprint.

### Recompensas, Estrellas y Nivel
- **Por tarjeta en sprint normal:**
  - `correcto`: `10 * MULTIPLICADOR_PUNTAJE` XP + `5` monedas.
    - Bono `por_que` (`por_que_opcion_id` correcto): `+5` XP.
    - Bono `evidencia` (tarjeta tipo `evidencia` y conjunto exacto `lineas_subrayadas == lineas_infractoras`): `+5` XP.
    - Bono `justificacion` (tarjeta tipo `justificacion` y `justificacion_opcion_id` correcto): `monedas * 2` (`10` monedas).
  - `parcial`: `+3` XP, `0` monedas.
  - `incorrecto`: `0` XP, `0` monedas, `-1` vida (salvo amparo) y crea `Apelacion` (etapa 1, `+3 días`) si no existe ya una pendiente para esa tarjeta.
- **Tope de monedas por sprint:** `sprint.monedas_max` (`60` por defecto).
- **Acreditación:** XP y monedas se acumulan en el intento y se acreditan al `Usuario` **solo al cerrar el intento** (en `completado` acredita XP + monedas; en `quebrado`/`reprobado` solo XP; en `abandonado` nada).
- **Estrellas al completar sprint (10 respuestas sin quebrar):**
  - `3 estrellas` (`perfecto = true`): `aciertos == 10 && parciales == 0 && errores == 0`.
  - `2 estrellas`: `aciertos in (8, 9)`.
  - `1 estrella`: resto de casos completados.
- **Nivel:** `nivel = 1 + (xp // XP_POR_NIVEL)` (100 XP por nivel).

### Progresión y Desbloqueos
- Al registrarse: se desbloquea Módulo 1 · Sprint 1.
- Al completar un sprint de orden `N` (`1..5`): se desbloquea automáticamente el sprint de orden `N + 1` del mismo módulo.
- Para iniciar el Examen Final (orden 6): se requieren **5 sprints normales completados** del módulo y no haber aprobado el examen antes.
- Al aprobar el Examen Final (`hp_jefe == 0`): emite certificado `AG-{YYYY}-{modulo_num}-{seq:06d}` y desbloquea Sprint 1 del siguiente módulo (`modulo.numero + 1`).

### Insignias Otorgadas Automáticamente
| Clave | Condición de disparo |
| :--- | :--- |
| `primer_sprint` | Al completar cualquier sprint normal |
| `sprint_perfecto` | Al completar un sprint normal con 3 estrellas (10/10 sin parciales ni errores) |
| `racha_7` | Al cerrar un sprint normal o aprobar un examen con `racha_actual >= 7` |
| `modulo_aprobado` | Al aprobar un Examen Final |

### Detección Anti-Trampa (`marcado_revision`)
Si un usuario acumula `>= SOSPECHA_MIN_ACIERTOS` (`5`) respuestas `correcto` en un mismo intento con `segundos < SOSPECHA_SEGUNDOS` (`2.0`), el backend marca `intento.marcado_revision = True` silenciosamente (sin bloquear al usuario).

---

## 8. Esquema de Base de Datos y Datos Semilla

Definido en `migraciones/versions/0001_esquema.py` y `migraciones/versions/0002_semillas.py`.

### Extensión y Tipos ENUM de PostgreSQL (11)
- **Extensión:** `CREATE EXTENSION IF NOT EXISTS citext` (para correos únicos case-insensitive).
- **Tipos ENUM:**
  1. `perfil_usuario`: `'estudiante' | 'desarrollador' | 'legal'`
  2. `rol_usuario`: `'jugador' | 'admin'`
  3. `estado_cuenta`: `'activo' | 'suspendido' | 'pendiente_borrado'`
  4. `veredicto`: `'legal' | 'ilegal' | 'condicional' | 'escalar'`
  5. `resultado_respuesta`: `'correcto' | 'parcial' | 'incorrecto' | 'tiempo_agotado'`
  6. `tipo_tarjeta`: `'normal' | 'evidencia' | 'justificacion'`
  7. `tipo_intento`: `'sprint' | 'examen'`
  8. `estado_intento`: `'en_curso' | 'completado' | 'quebrado' | 'aprobado' | 'reprobado' | 'abandonado'`
  9. `estado_progreso`: `'bloqueado' | 'disponible' | 'completado'`
  10. `tipo_comodin`: `'lupa' | 'abogado' | 'amparo' | 'congelar_racha'`
  11. `estado_apelacion`: `'pendiente' | 'ganada' | 'cerrada'`

### Tablas (20)
1. `modulos`: `id (SmallInt PK)`, `numero (unique)`, `titulo (80)`, `etapa_startup (80)`, `color_token (40)`, `activo`.
2. `sprints`: `id (Int PK)`, `modulo_id FK`, `orden`, `unique(modulo_id, orden)`, `es_examen`, `titulo (120)`, `objetivo`, `ini_presupuesto/reputacion/velocidad/riesgo (0..100)`, `monedas_max (default 60)`, `escenario_jefe (JSONB, check solo si es_examen=true)`.
3. `tarjetas`: `id (UUID PK)`, `version (Int, default 1)`, `sprint_id FK`, `tipo`, `categoria (60)`, `personaje_nombre (60)`, `personaje_rol (60)`, `iniciales (3)`, `texto`, `explicacion`, `nota_abogado`, `array_palabras_trampa (TEXT[])`, `contenido_interactivo (JSONB)`, `activa (default false)`, `actualizado_en`. Índice `ix_tarjetas_sprint_activa_tipo`.
4. `usuarios`: `id (UUID PK)`, `nombre (80)`, `correo (CITEXT unique)`, `hash_contrasena (72)`, `perfil`, `rol`, `estado_cuenta`, `zona_horaria (60, default 'America/Mexico_City')`, `vidas (0..5)`, `vidas_base_en`, `monedas (>=0)`, `xp (>=0)`, `nivel (>=1)`, `racha_actual (>=0)`, `racha_maxima`, `ultimo_dia_racha (Date)`, `amparo_activo`, `preferencias (JSONB)`, `inventario (JSONB)`, `reto_diario (JSONB)`, `creado_en`, `ultimo_acceso`, `eliminado_en`.
5. `consentimientos`: `id (BigInt PK)`, `usuario_id FK`, `documento (30)`, `version (20)`, `aceptado_en`, `ip (INET)`.
6. `sesiones_refresh`: `id (UUID PK)`, `usuario_id FK`, `token_hash (64 unique)`, `dispositivo (80)`, `creado_en`, `expira_en`, `revocado_en`, `reemplazado_por (UUID)`. Índice `ix_sesiones_refresh_usuario_id`.
7. `restablecimientos_contrasena`: `id (UUID PK)`, `usuario_id FK`, `token_hash (64 unique)`, `expira_en`, `usado_en`.
8. `dispositivos_push`: `id (UUID PK)`, `usuario_id FK`, `plataforma (10)`, `token (Text unique)`, `activo`, `actualizado_en`.
9. `progreso_sprints`: PK compuesta `(usuario_id, sprint_id)`, `estado`, `estrellas (0..3)`, `mejor_aciertos`, `perfecto`, `completado_en`.
10. `intentos`: `id (UUID PK, sin default)`, `usuario_id FK`, `sprint_id FK`, `tipo`, `estado`, `ind_presupuesto/reputacion/velocidad/riesgo (0..100)`, `hp_jefe (null o 0..100)`, `aciertos`, `parciales`, `errores`, `xp_ganada`, `monedas_ganadas`, `tarjetas_asignadas (JSONB)`, `marcado_revision`, `pausado_en`, `pausa_acumulada_s (>=0)`, `iniciado_en`, `terminado_en`. Índice único parcial `ix_intentos_en_curso (usuario_id) WHERE estado = 'en_curso'`.
11. `respuestas`: `id (UUID PK, sin default)`, `intento_id FK`, `tarjeta_id FK`, `unique(intento_id, tarjeta_id)`, `veredicto`, `resultado`, `segundos (Numeric(5,2))`, `por_que_ok`, `evidencia_ok`, `justificacion_ok`, `contraargumento_ok`, `amparo_usado`, `d_presupuesto/reputacion/velocidad/riesgo`, `xp`, `monedas`, `vidas_delta`, `respondido_en`, `recibido_en`.
12. `comodines`: `id (SmallInt PK)`, `clave (tipo_comodin unique)`, `nombre (40)`, `descripcion`, `precio`, `permitido_en_examen`, `activo`.
13. `movimientos_economia`: `id (BigInt PK)`, `usuario_id FK`, `recurso (String(10), check IN ('vidas','monedas','xp'))`, `cantidad`, `saldo_resultante`, `motivo (30)`, `detalle (JSONB)`, `referencia_id (UUID)`, `creado_en`. Índice `ix_movimientos_hist (usuario_id, creado_en)`.
14. `apelaciones`: `id (UUID PK)`, `usuario_id FK`, `tarjeta_id FK`, `tarjeta_version`, `respuesta_origen_id FK`, `etapa (1..3)`, `proxima_revision`, `estado`, `creado_en`. Índice `ix_apelaciones_buzon` e índice único parcial `ix_apelacion_abierta (usuario_id, tarjeta_id) WHERE estado = 'pendiente'`.
15. `juicios_apelacion`: `id (UUID PK, sin default)`, `apelacion_id FK`, `veredicto`, `resultado`, `vida_recuperada`, `resuelto_en`.
16. `notificaciones`: `id (UUID PK)`, `usuario_id FK`, `tipo (20)`, `titulo (80)`, `cuerpo (200)`, `referencia_id (UUID)`, `programada_para`, `enviada_en`, `estado (12, default 'pendiente')`. Índice `ix_notificaciones_estado_programada`.
17. `insignias`: `id (SmallInt PK)`, `clave (40 unique)`, `nombre (60)`, `descripcion`, `icono (40)`.
18. `usuario_insignias`: PK compuesta `(usuario_id, insignia_id)`, `obtenida_en`.
19. `certificados`: `id (UUID PK)`, `usuario_id FK`, `modulo_id FK`, `intento_id FK`, `unique(usuario_id, modulo_id)`, `folio (20 unique)`, `emitido_en`.
20. `auditoria_admin`: `id (BigInt PK)`, `admin_id FK`, `entidad (40)`, `entidad_id (40)`, `accion (20)`, `cambios (JSONB)`, `creado_en`.

### Datos Semilla de la Migración `0002_semillas.py`
- **Secuencia:** `folio_certificado_seq` iniciando en `1`.
- **4 Módulos:**
  1. `id=1`: **Protección de datos** (*Del Garage al MVP*, `modulo-1`)
  2. `id=2`: **Licencias Open Source** (*Ronda Semilla*, `modulo-2`)
  3. `id=3`: **Delitos informáticos** (*Escalando el equipo*, `modulo-3`)
  4. `id=4`: **Contratos digitales** (*Serie A*, `modulo-4`)
- **24 Sprints:** 6 por módulo (`orden 1..5` sprints normales + `orden 6` examen final). IDs de examen: `6, 12, 18, 24`. Indicadores iniciales: `70 / 60 / 50 / 25`, `monedas_max: 60`.
- **4 Comodines:** `lupa` ($60), `abogado` ($90), `congelar_racha` ($100), `amparo` ($120). Todos `permitido_en_examen: false`.
- **4 Insignias:** `primer_sprint`, `racha_7`, `sprint_perfecto`, `modulo_aprobado`.

---

## 9. Worker de Tareas en Segundo Plano

Ejecutado mediante `python -m worker.scheduler` (APScheduler). Cada tarea usa un candado distribuido en Redis (`candado:<nombre>`).

| Tarea | Frecuencia | Función |
| :--- | :--- | :--- |
| `tarea_apelaciones_vencidas` | Cada 5 min | Crea notificación `tipo="apelacion"` para usuarios con apelaciones vencidas (`notif_apelaciones=true`, máx. 1 cada 24h, respetando ventana local 09:00–21:00). |
| `tarea_envio_push` | Cada 1 min | Envía hasta 100 notificaciones `pendiente` vencidas a dispositivos activos. Si el proveedor retorna `False`, desactiva el dispositivo (`activo=false`). |
| `tarea_vidas_llenas` | Cada 15 min | Notifica `tipo="vidas"` a usuarios que llegaron a 0 vidas y ya regeneraron a 5/5 (`notif_vidas=true`, ventana 09:00–21:00). |
| `tarea_cierre_racha` | Cada 1 hora | Revisa usuarios con `racha_actual > 0` cuyo `ultimo_dia_racha < ayer_local`. Si tienen `congelar_racha > 0`, consume 1 y preserva racha; si no, reinicia `racha_actual = 0`. |
| `tarea_recordatorio_racha` | Cada 1 hora | A las 19:00 hora local del usuario, si tiene racha > 0 y no ha jugado hoy (`notif_racha=true`), encola notificación `tipo="racha"`. |
| `tarea_intentos_abandonados` | Cada 1 hora | Marca como `abandonado` todo intento `en_curso` con más de 24 horas desde `iniciado_en`. |
| `tarea_pausas_examen_vencidas` | Cada 1 min | Marca como `abandonado` todo examen pausado cuya `pausa_acumulada_s + duracion_actual > EXAMEN_PAUSA_MAX_S` (600s). |
| `tarea_anonimizacion` | Diario 03:00 UTC | Anonimiza cuentas `pendiente_borrado` con más de `ANONIMIZAR_DESPUES_DIAS` (30 días): cambia nombre/correo/hash y borra `dispositivos_push` y `sesiones_refresh`. |

---

## 10. Cifrado de Paquetes Offline (AES-256-GCM)

Cuando se inicia un sprint normal (`POST /v1/sprints/{id}/intentos`), cada tarjeta incluye `resolucion_cifrada` (Base64) y la respuesta incluye `clave_intento` (Base64) para que el cliente pueda evaluar respuestas localmente sin conexión.

- **Algoritmo:** `AES-256-GCM` (clave de 32 bytes, nonce de 12 bytes, tag de autenticación de 16 bytes).
- **Derivación en servidor:** `clave_intento = HMAC-SHA256(PAQUETE_SECRET, str(intento_id))` -> enviada al cliente como Base64 en `clave_intento`.
- **Formato de `resolucion_cifrada` (tras decodificar Base64):**
  ```text
  [ bytes 0..11 : nonce (12 bytes) ] || [ bytes 12..(N-17) : ciphertext ] || [ últimos 16 bytes : auth tag ]
  ```
- **AAD (Additional Authenticated Data):** UTF-8 exacto de `"{intento_id}:{tarjeta_id}"` (ambos en formato UUID lowercase estándar).
- **JSON descifrado (UTF-8):**
  ```json
  {
    "veredictos": {
      "legal": { "resultado": "incorrecto", "d_presupuesto": 0, "d_reputacion": -5, "d_velocidad": 10, "d_riesgo": 25 },
      "ilegal": { "resultado": "correcto", "d_presupuesto": -5, "d_reputacion": 5, "d_velocidad": -10, "d_riesgo": -20 },
      "condicional": { "resultado": "parcial", "d_presupuesto": 0, "d_reputacion": 0, "d_velocidad": 0, "d_riesgo": 5 },
      "escalar": { "resultado": "incorrecto", "d_presupuesto": -10, "d_reputacion": 0, "d_velocidad": -5, "d_riesgo": 0 }
    },
    "explicacion": "Texto de retroalimentación jurídica...",
    "lineas_infractoras": [2],
    "opcion_correcta_micro_pregunta": 1
  }
  ```

---

## 11. Estado de Hallazgos y Notas Operativas del Backend

### Resueltos en la última revisión
- **CORS (`app/main.py`, `app/core/config.py`):** Corregido. `CORS_ORIGINS: list[str]` se lee de `.env` y se pasa directamente a `CORSMiddleware`.
- **Examen Final (`app/esquemas/juego.py`, `app/dominios/juego/servicio.py`):** Corregido. `RespuestaEnvioRespuesta` incluye `contraargumento` (sin `es_correcta`) al acertar y `siguiente_decision` al continuar tras parcial/error/timeout; `iniciar_examen` guarda la versión real de cada tarjeta.
- **Seed de demo (`scripts/seed_demo_cards.py`):** Corregido. Las tarjetas `evidencia` usan `micro_pregunta.tipo = "por_que"` y los exámenes `6, 12, 18, 24` generan escenarios validados contra `EscenarioJefe` con 10 UUIDs reales del módulo.
- **Preferencias (`GET /v1/me/preferencias`):** Agregado para recuperar preferencias al iniciar sesión en cualquier dispositivo.
- **Progreso de módulos en `/v1/me/perfil` y `retencion_apelaciones` en `/v1/admin/metricas`:** Implementados contra datos reales de BD.
- **Enlace de recuperación (`FRONTEND_URL`):** `app/dominios/auth/servicio.py` genera `{FRONTEND_URL}/restablecer?token=...` (por defecto `abogator://restablecer?token=...`).
- **Push reales con Firebase (`FCMAPNsProvider`):** Implementado con `firebase-admin` (FCM HTTP v1); solo desactiva el token en `dispositivos_push` ante `UnregisteredError` o `SenderIdMismatchError`, preservando tokens ante `PushErrorTransitorio`.
- **Bug de `GET /v1/me/movimientos` y overflow `Numeric(5, 2)` en `respuestas.segundos`:** Corregidos (lectura segura de `recurso` y clamp automático `<= 999.99` en backend).

### Notas remanentes para despliegue productivo
1. **URL de Swagger en `README.md`:** El README menciona `/docs`, pero la ruta real es `/v1/docs` y `/v1/openapi.json`.
2. **Correo en producción (`CORREO_BACKEND=ses`):** `CorreoSES` en `app/core/correo.py` sigue pendiente para producción real; en MVP/local se utiliza `CORREO_BACKEND=mailpit`.
3. **Consentimientos en registro:** `POST /v1/auth/registro` exige coincidencia exacta con `VERSION_AVISO_PRIVACIDAD` y `VERSION_TERMINOS` (`"v0-prueba"` por defecto). Sincronizar versión antes de rotarla en producción.
4. **Reintento idempotente de `POST /v1/intentos/{id}/respuestas`:** En replays idempotentes (`_armar_respuesta_guardada`), devuelve `bonos: []`, `siguiente_orden: null` y `cierre: null`; ante duda consultar `GET /v1/intentos/{id}`.
5. **Dispositivos push compartidos:** `UsuariosRepositorio.crear_o_reactivar_dispositivo` reactiva un token existente sin reasignar `usuario_id`.

---

## 12. Pruebas, CI/CD, Scripts Operativos y Benchmarks

### Scripts Operativos (`scripts/`)
- `python scripts/create_superadmin.py`: Crea un usuario `rol="admin"` idempotentemente a partir de `ADMIN_EMAIL` y `ADMIN_PASSWORD`.
- `python scripts/seed_demo_cards.py`: Inserta tarjetas de prueba en los 20 sprints normales y escenarios placeholder en los 4 exámenes (`6, 12, 18, 24`) — revisar §11.6 antes de usar en pruebas de exámenes o edición.

### Pipeline CI (`.github/workflows/ci.yml`)
Ejecutado en `push` a `main`/`develop` y `pull_request` a `main`:
1. **`lint-and-typecheck`:** Python 3.12, `ruff check .`, `ruff format --check .`, `mypy app` (reglas en `pyproject.toml`).
2. **`tests`:** Levanta PostgreSQL 16 (`abogator_test`) y Redis 7, corre `alembic upgrade head` y ejecuta `pytest --cov=app` (cobertura mínima configurada en `pyproject.toml`: `fail_under = 70%`).

### Suite de Pruebas (`pruebas/`)
- **Unidad (`pruebas/unidad/`):** `test_contenido_pydantic.py`, `test_errores.py`, `test_reloj.py`, `test_seguridad.py`, `test_vidas.py`.
- **Integración (`pruebas/integracion/`):** `test_salud.py`, `test_auth.py`, `test_cuenta.py`, `test_contenido.py`, `test_juego.py`, `test_examen.py`, `test_sync_offline.py`, `test_tienda_economia.py`, `test_apelaciones.py`, `test_admin.py`, `test_worker_tareas.py`, `test_concurrencia.py`, `test_contrato_openapi.py`.
- *Nota (`pruebas/conftest.py`):* El fixture `autouse` sobrescribe `get_sesion` con un `AsyncMock`, lo que explica por qué bugs dependientes de tipos reales de PostgreSQL (como `m.recurso.value` en `GET /v1/me/movimientos`) no se detectan en pruebas mockeadas.

### Benchmark de Carga (`benchmarks/carga_k6.js`)
- Prueba k6 sobre `GET /v1/salud`: `constant-arrival-rate` de **200 req/s durante 30s** (`preAllocatedVUs: 50`, `maxVUs: 150`), umbrales `p(95) < 300ms` y tasa de fallos `< 1%`.
