# AboGator — Guía Detallada de Integración Frontend ↔ Backend

> **Propósito:** Esta guía entrega las especificaciones prácticas, contratos TypeScript, manejo de sesión, cifrado offline, máquinas de estado, matriz de errores y alertas de integración necesarias para conectar cualquier cliente frontend (Web: React/Next.js/Vite/Vue o Mobile: React Native/Flutter/Capacitor) con el backend de **AboGator** minimizando errores en producción.  
> **Documento complementario:** [10-especificacion-backend-endpoints.md](./10-especificacion-backend-endpoints.md)

---

## Tabla de Contenido

1. [Puesta en Marcha del Entorno Local y Bloqueadores Iniciales](#1-puesta-en-marcha-del-entorno-local-y-bloqueadores-iniciales)
2. [Contratos TypeScript (DTOs Exactos del Backend)](#2-contratos-typescript-dtos-exactos-del-backend)
3. [Cliente HTTP, Interceptores y Rotación Segura de Tokens](#3-cliente-http-interceptores-y-rotación-segura-de-tokens)
4. [Reglas Críticas de Payloads y Validación](#4-reglas-críticas-de-payloads-y-validación)
5. [Guía de Integración por Flujo Funcional](#5-guía-de-integración-por-flujo-funcional)
   - [5.1 Autenticación, Registro y Bootstrap de Sesión](#51-autenticación-registro-y-bootstrap-de-sesión)
   - [5.2 Mapa de Módulos, Sprints y Progreso](#52-mapa-de-módulos-sprints-y-progreso)
   - [5.3 Gameplay de Sprint Normal (Online + Comodines)](#53-gameplay-de-sprint-normal-online--comodines)
   - [5.4 Modo Offline: Descifrado AES-256-GCM y Sincronización](#54-modo-offline-descifrado-aes-256-gcm-y-sincronización)
   - [5.5 Examen Final (Jefe de Crisis) y Pausas](#55-examen-final-jefe-de-crisis-y-pausas)
   - [5.6 Vidas (Countdown), Economía, Tienda y Reto Diario](#56-vidas-countdown-economía-tienda-y-reto-diario)
   - [5.7 Apelaciones (Repetición Espaciada)](#57-apelaciones-repetición-espaciada)
   - [5.8 Preferencias de Accesibilidad, Push, ARCO y Borrado](#58-preferencias-de-accesibilidad-push-arco-y-borrado)
   - [5.9 Panel de Administración](#59-panel-de-administración)
6. [Matriz de Manejo de Errores en UI](#6-matriz-de-manejo-de-errores-en-ui)
7. [Guía Específica de Implementación en Flutter / Dart](#7-guía-específica-de-implementación-en-flutter--dart)

---

## 1. Puesta en Marcha del Entorno Local y Bloqueadores Iniciales

### Levantar el backend para desarrollar el frontend
```bash
cp .env.example .env
docker compose up -d
docker compose exec api alembic upgrade head
docker compose exec api python scripts/create_superadmin.py
docker compose exec api python scripts/seed_demo_cards.py
```

### URLs útiles en local
| Recurso | URL real | Nota |
| :--- | :--- | :--- |
| API Base | `http://localhost:8000/v1` | Todas las rutas llevan prefijo `/v1` |
| Swagger UI | `http://localhost:8000/v1/docs` | **No** es `/docs` como dice el README |
| OpenAPI JSON | `http://localhost:8000/v1/openapi.json` | Útil para autogenerar clientes con `openapi-typescript` |
| Health Check | `http://localhost:8000/v1/salud` | Debe devolver `200` con `api/base_datos/redis: "ok"` |
| Mailpit Web UI | `http://localhost:8025` | Para ver correos de recuperación de contraseña en local |

### Configuración de CORS y Firebase en local
- **CORS:** Configurar `CORS_ORIGINS=["http://localhost:3000"]` (o el origen de Flutter Web) en `.env`; `app/main.py` ya consume `cfg.CORS_ORIGINS`.
- **Firebase Push (`PUSH_BACKEND=real`):** Colocar el JSON de Service Account en `./secrets/firebase-service-account.json` (ignorado en `.gitignore`), definir `FIREBASE_CREDENTIALS_PATH=/app/secrets/firebase-service-account.json` en `.env` y levantar con `docker compose up -d --build`.

---

## 2. Contratos TypeScript (DTOs Exactos del Backend)

Copia estas interfaces en `src/api/types.ts`. Reflejan 1:1 los esquemas Pydantic de `app/esquemas/*.py`:

```ts
// ── Enums ────────────────────────────────────────────────────────────────────
export type PerfilUsuario = "estudiante" | "desarrollador" | "legal";
export type RolUsuario = "jugador" | "admin";
export type EstadoCuenta = "activo" | "suspendido" | "pendiente_borrado";
export type Veredicto = "legal" | "ilegal" | "condicional" | "escalar";
export type ResultadoRespuesta = "correcto" | "parcial" | "incorrecto" | "tiempo_agotado";
export type ResultadoVeredicto = "correcto" | "parcial" | "incorrecto";
export type TipoTarjeta = "normal" | "evidencia" | "justificacion";
export type TipoIntento = "sprint" | "examen";
export type EstadoIntento =
  | "en_curso"
  | "completado"
  | "quebrado"
  | "aprobado"
  | "reprobado"
  | "abandonado";
export type EstadoProgreso = "bloqueado" | "disponible" | "completado";
export type TipoComodin = "lupa" | "abogado" | "amparo" | "congelar_racha";
export type ComodinUsableEnSprint = "lupa" | "abogado" | "amparo";
export type EstadoApelacion = "pendiente" | "ganada" | "cerrada";
export type TipoReto =
  | "aciertos_seguidos"
  | "sprints_completados"
  | "por_que_correctos"
  | "evidencias_inspeccionadas";

// ── Errores ──────────────────────────────────────────────────────────────────
export type CodigoErrorApi =
  | "VALIDACION"
  | "PETICION_INVALIDA"
  | "NO_AUTENTICADO"
  | "TOKEN_EXPIRADO"
  | "CREDENCIALES_INVALIDAS"
  | "SIN_VIDAS"
  | "SPRINT_BLOQUEADO"
  | "SIN_PERMISO"
  | "PAUSA_NO_PERMITIDA"
  | "NO_ENCONTRADO"
  | "INTENTO_EN_CURSO"
  | "INTENTO_CERRADO"
  | "YA_RESPONDIDA"
  | "EMAIL_EN_USO"
  | "COMODIN_YA_USADO"
  | "SALDO_INSUFICIENTE"
  | "PAUSA_AGOTADA"
  | "DEMASIADAS_PETICIONES"
  | "ERROR_INTERNO";

export interface ApiErrorEnvelope {
  error: {
    codigo: CodigoErrorApi;
    mensaje: string;
    detalle: Record<string, unknown> | null;
    request_id: string;
  };
}

// ── Auth ─────────────────────────────────────────────────────────────────────
export interface ConsentimientoInput {
  documento: "aviso_privacidad" | "terminos";
  version: string; // Por defecto en backend: "v0-prueba"
}

export interface RegistroInput {
  nombre: string; // 1..80
  correo: string;
  contrasena: string; // min 8 chars + >=1 dígito
  perfil?: PerfilUsuario; // default: "desarrollador"
  consentimientos: [ConsentimientoInput, ConsentimientoInput];
}

export interface LoginInput {
  correo: string;
  contrasena: string;
  dispositivo?: string | null; // max 80
}

export interface TokensRespuesta {
  access_token: string;
  refresh_token: string;
  token_type: "bearer";
}

export interface MensajeRespuesta {
  mensaje: string;
}

// ── Usuario / Cuenta / Economía ──────────────────────────────────────────────
export interface UsuarioRespuesta {
  id: string;
  nombre: string;
  correo: string;
  perfil: PerfilUsuario;
  rol: RolUsuario;
  estado_cuenta: EstadoCuenta;
  zona_horaria: string;
  nivel: number;
  xp: number;
  monedas: number;
  racha_actual: number;
  racha_maxima: number;
  creado_en: string;
  ultimo_acceso: string | null;
}

export interface ActualizarCuentaInput {
  nombre?: string | null;
  perfil?: PerfilUsuario | null;
  zona_horaria?: string | null;
}

export interface EstadoRespuesta {
  vidas: number;
  vidas_max: number;
  proxima_vida_en: string | null;
  monedas: number;
  xp: number;
  nivel: number;
  racha_actual: number;
  amparo_activo: boolean;
}

export interface Preferencias {
  modo_oscuro: boolean;
  escala_texto: number; // 1.0 .. 2.0
  etiquetas_lector: boolean;
  botones_en_lugar_de_deslizar: boolean;
  haptica: boolean;
  tiempo_extendido: boolean;
  reducir_animaciones: boolean;
  notif_racha: boolean;
  notif_apelaciones: boolean;
  notif_vidas: boolean;
}

export interface Inventario {
  lupa: number;
  abogado: number;
  amparo: number;
  congelar_racha: number;
}

export interface InventarioRespuesta {
  inventario: Inventario;
}

export interface DispositivoInput {
  plataforma: "android" | "ios";
  token: string;
}

export interface DispositivoRespuesta {
  id: string;
  plataforma: "android" | "ios";
  activo: boolean;
}

export interface MovimientoRespuesta {
  id: number;
  recurso: "vidas" | "monedas" | "xp";
  cantidad: number;
  saldo_resultante: number;
  motivo: string;
  detalle: Record<string, unknown> | null;
  creado_en: string;
}

export interface MovimientosPaginados {
  items: MovimientoRespuesta[];
  total: number;
  pagina: number;
  por_pagina: number;
}

export interface PerfilRespuesta {
  precision_global: number;
  racha_actual: number;
  racha_maxima: number;
  sprints_perfectos: number;
  progreso_modulos: Array<{
    modulo_id: number;
    numero: number;
    titulo: string;
    sprints_completados: number;
    total_sprints: number;
    examen_aprobado: boolean;
  }>; // NOTA: actualmente el backend devuelve [] -> usar GET /v1/modulos
}

export interface InsigniaRespuesta {
  clave: string;
  nombre: string;
  descripcion: string;
  icono: string;
  obtenida: boolean;
  obtenida_en: string | null;
}

export interface CertificadoRespuesta {
  folio: string;
  modulo_numero: number;
  modulo_titulo: string;
  emitido_en: string;
  nombre_usuario: string;
}

export interface RetoRespuesta {
  fecha_reto: string; // YYYY-MM-DD
  tipo: TipoReto;
  descripcion: string;
  meta: number;
  avance: number;
  completado: boolean;
  recompensa_monedas: number;
}

// ── Contenido ────────────────────────────────────────────────────────────────
export interface ModuloProgresoRespuesta {
  id: number;
  numero: number;
  titulo: string;
  etapa_startup: string;
  color_token: string;
  activo: boolean;
  sprints_completados: number;
  total_sprints: number;
  examen_aprobado: boolean;
}

export interface SprintRespuesta {
  id: number;
  modulo_id: number;
  orden: number;
  es_examen: boolean;
  titulo: string;
  objetivo: string;
  estado: EstadoProgreso;
  estrellas: number;
  mejor_aciertos: number;
  perfecto: boolean;
}

export interface SprintIntroRespuesta {
  id: number;
  modulo_id: number;
  orden: number;
  es_examen: boolean;
  titulo: string;
  objetivo: string;
  ini_presupuesto: number;
  ini_reputacion: number;
  ini_velocidad: number;
  ini_riesgo: number;
  monedas_max: number;
}

// ── Juego (Sprints y Exámenes) ───────────────────────────────────────────────
export interface Indicadores {
  presupuesto: number;
  reputacion: number;
  velocidad: number;
  riesgo_legal: number;
}

export interface EvidenciaPublica {
  formato: "codigo" | "clausula";
  nombre_archivo: string;
  contenido_texto: string;
}

export interface MicroPreguntaPublica {
  tipo: "por_que" | "justificacion" | string;
  enunciado: string;
  opciones: Array<{ id: number; texto: string }>;
}

export interface PaqueteTarjeta {
  orden: number;
  tarjeta_id: string;
  version: number;
  tipo: TipoTarjeta;
  categoria: string;
  personaje_nombre: string;
  personaje_rol: string;
  iniciales: string;
  texto: string;
  evidencia: EvidenciaPublica | null;
  micro_pregunta: MicroPreguntaPublica;
  resolucion_cifrada: string; // Base64 AES-256-GCM
}

export interface ResolucionDescifrada {
  veredictos: Record<
    Veredicto,
    {
      resultado: ResultadoVeredicto;
      d_presupuesto: number;
      d_reputacion: number;
      d_velocidad: number;
      d_riesgo: number;
    }
  >;
  explicacion: string;
  lineas_infractoras: number[] | null;
  opcion_correcta_micro_pregunta: number | null;
}

export interface PaqueteSprintRespuesta {
  intento_id: string;
  clave_intento: string; // Base64 32 bytes
  vidas: number;
  indicadores: Indicadores;
  tarjetas: PaqueteTarjeta[];
}

export interface EnviarRespuestaInput {
  id?: string; // UUID v4 generado en cliente (RECOMENDADO)
  tarjeta_id: string;
  veredicto: Veredicto;
  segundos: number; // >= 0
  por_que_opcion_id?: number | null;
  lineas_subrayadas?: number[] | null; // 1-indexed
  justificacion_opcion_id?: number | null;
  respondido_en?: string | null; // ISO-8601 UTC
}

export interface CierreIntentoRespuesta {
  estado: "completado" | "quebrado" | "reprobado";
  estrellas: number;
  xp_acreditada: number;
  monedas_acreditadas: number;
  indicadores: Indicadores;
  insignias_nuevas: string[];
}

export interface RespuestaEnvioRespuesta {
  resultado: ResultadoRespuesta;
  veredicto_correcto: Veredicto | "";
  explicacion: string;
  impacto: Indicadores;
  indicadores: Indicadores;
  recompensa: {
    xp: number;
    monedas: number;
    bonos: Array<"por_que" | "evidencia" | "justificacion">;
  };
  vidas: number;
  amparo_usado: boolean;
  estado_intento: EstadoIntento;
  siguiente_orden: number | null;
  cierre: CierreIntentoRespuesta | null;
  contraargumento: {
    replica_jefe: string;
    fundamentos: Array<{ id: number; texto: string }>;
    segundos_limite: number;
  } | null;
  siguiente_decision: DecisionExamen | null;
}

export interface EstadoIntentoRespuesta {
  id: string;
  sprint_id: number;
  tipo: TipoIntento;
  estado: EstadoIntento;
  vidas: number;
  indicadores: Indicadores;
  respuestas_completadas: number;
  total_tarjetas: number;
  xp_ganada: number;
  monedas_ganadas: number;
  clave_intento: string;
}

export interface UsarComodinInput {
  comodin: ComodinUsableEnSprint;
  tarjeta_orden?: number | null; // Requerido para lupa y abogado (1..10)
}

export interface UsarComodinRespuesta {
  comodin: ComodinUsableEnSprint;
  efecto: {
    palabras_trampa?: string[];
    array_palabras_trampa?: string[];
    nota_abogado?: string;
    amparo_activo?: boolean;
  };
  inventario: Inventario;
  amparo_activo: boolean;
}

// ── Examen ───────────────────────────────────────────────────────────────────
export interface DecisionExamen {
  orden: number;
  hora_crisis: 0 | 6 | 24 | 72;
  tarjeta: {
    id: string;
    version: number;
    tipo: TipoTarjeta;
    categoria: string;
    personaje_nombre: string;
    personaje_rol: string;
    iniciales: string;
    texto: string;
    evidencia: EvidenciaPublica | null;
  };
  segundos_limite: number;
}

export interface IniciarExamenRespuesta {
  intento_id: string;
  hp_jefe: number;
  vidas: number;
  titulo_crisis: string;
  descripcion_crisis: string;
  decision: DecisionExamen;
}

export interface ContraargumentoInput {
  respuesta_id: string;
  fundamento_id: number;
}

export interface ContraargumentoRespuesta {
  hp_jefe: number;
  vidas: number;
  contraargumento_ok: boolean;
  siguiente_decision: DecisionExamen | null;
  cierre: CierreIntentoRespuesta | null;
}

export interface PausaRespuesta {
  pausado: true;
  pausado_en: string;
  pausa_acumulada_s: number;
}

export interface ReanudarRespuesta {
  pausado: false;
  decision: DecisionExamen;
  segundos_restantes: number;
}

// ── Sync Offline ─────────────────────────────────────────────────────────────
export interface ElementoSyncInput {
  intento_id: string;
  id: string; // UUID v4 único por respuesta
  tarjeta_id: string;
  veredicto: Veredicto;
  segundos: number;
  por_que_opcion_id?: number | null;
  lineas_subrayadas?: number[] | null;
  justificacion_opcion_id?: number | null;
  respondido_en?: string | null;
}

export interface SyncRespuestasInput {
  respuestas: ElementoSyncInput[]; // máx. 50
}

export interface SyncRespuestasRespuesta {
  resultados: Array<{
    id: string;
    estado: "aplicada" | "duplicada" | "rechazada";
    resultado: ResultadoRespuesta | null;
    motivo: string | null;
  }>;
  jugador: {
    vidas: number;
    monedas: number;
    xp: number;
    nivel: number;
    racha_actual: number;
    amparo_activo: boolean;
  };
  intentos: Array<{
    id: string;
    estado: EstadoIntento;
    indicadores: Indicadores;
    cierre: CierreIntentoRespuesta | null;
  }>;
}

// ── Tienda y Apelaciones ─────────────────────────────────────────────────────
export interface ComodinTiendaRespuesta {
  clave: TipoComodin;
  nombre: string;
  descripcion: string;
  precio: number;
  permitido_en_examen: boolean;
}

export interface ComprarComodinInput {
  comodin: TipoComodin;
  cantidad: number; // 1..10
}

export interface CompraRespuesta {
  monedas: number;
  inventario: Inventario;
}

export interface ApelacionResumen {
  id: string;
  tarjeta_id: string;
  tarjeta_version: number;
  etapa: 1 | 2 | 3;
  proxima_revision: string;
  estado: EstadoApelacion;
}

export interface BuzonApelacionesRespuesta {
  vencidas: ApelacionResumen[];
  proximas: ApelacionResumen[];
}

export interface DetalleApelacionRespuesta {
  id: string;
  etapa: 1 | 2 | 3;
  tarjeta_id: string;
  tarjeta_version: number;
  texto: string;
  categoria: string;
  personaje_nombre: string;
  personaje_rol: string;
  iniciales: string;
  evidencia: EvidenciaPublica | null;
}

export interface EnviarJuicioInput {
  id?: string; // UUID v4 para idempotencia
  veredicto: Veredicto;
}

export interface JuicioRespuesta {
  resultado: ResultadoVeredicto;
  vida_recuperada: boolean;
  etapa: 1 | 2 | 3;
  proxima_revision: string | null;
  estado: EstadoApelacion;
  vidas: number;
}
```

---

## 3. Cliente HTTP, Interceptores y Rotación Segura de Tokens

### Regla de Oro de Autenticación: Single-Flight Refresh Mutex
El backend implementa **rotación de refresh token con detección de reutilización** (`app/dominios/auth/servicio.py` L170-173):
- Si la pantalla de inicio dispara 4 peticiones en paralelo (`GET /v1/me`, `GET /v1/me/estado`, `GET /v1/modulos`, `GET /v1/retos/hoy`) y el `access_token` acaba de expirar (15 min), **las 4 recibirán `401 TOKEN_EXPIRADO`**.
- **Si cada una llama por su cuenta a `POST /v1/auth/renovar` con el mismo `refresh_token`, la primera rotará el token y la segunda disparará detección de reutilización -> el backend revocará TODAS las sesiones del usuario y lo expulsará de la app.**

**Solución obligatoria:** compartir una única promesa en vuelo (`refreshPromise`) para que todas las peticiones 401 esperen el mismo refresh y reintenten con el nuevo `access_token`:

```ts
// src/api/httpClient.ts
import type { ApiErrorEnvelope, TokensRespuesta } from "./types";

const API_BASE = import.meta.env.VITE_API_BASE_URL ?? "http://localhost:8000/v1";

export class ApiError extends Error {
  constructor(
    public status: number,
    public codigo: string,
    message: string,
    public detalle: Record<string, unknown> | null,
    public requestId: string,
    public retryAfter?: number
  ) {
    super(message);
  }
}

interface TokenStorage {
  getAccess: () => string | null;
  getRefresh: () => string | null;
  setTokens: (tokens: TokensRespuesta) => void;
  clear: () => void;
}

let refreshInFlight: Promise<TokensRespuesta> | null = null;

async function renovarTokensUnaVez(storage: TokenStorage): Promise<TokensRespuesta> {
  if (refreshInFlight) return refreshInFlight;

  const refreshToken = storage.getRefresh();
  if (!refreshToken) {
    storage.clear();
    throw new ApiError(401, "NO_AUTENTICADO", "Sin refresh token", null, "");
  }

  refreshInFlight = (async () => {
    try {
      const res = await fetch(`${API_BASE}/auth/renovar`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ refresh_token: refreshToken }),
      });

      if (!res.ok) {
        storage.clear();
        const err = (await res.json().catch(() => null)) as ApiErrorEnvelope | null;
        throw new ApiError(
          res.status,
          err?.error.codigo ?? "NO_AUTENTICADO",
          err?.error.mensaje ?? "Sesión expirada",
          err?.error.detalle ?? null,
          err?.error.request_id ?? ""
        );
      }

      const nuevos = (await res.json()) as TokensRespuesta;
      storage.setTokens(nuevos);
      return nuevos;
    } finally {
      refreshInFlight = null;
    }
  })();

  return refreshInFlight;
}

export async function apiFetch<T>(
  path: string,
  options: RequestInit & { auth?: boolean } = {},
  storage?: TokenStorage
): Promise<T> {
  const { auth = true, headers, ...rest } = options;
  const reqId = `fe_${crypto.randomUUID().slice(0, 8)}`;

  const ejecutar = async (tokenOverride?: string): Promise<Response> => {
    const h = new Headers(headers);
    if (rest.body && !h.has("Content-Type")) {
      h.set("Content-Type", "application/json");
    }
    h.set("X-Request-ID", reqId);

    if (auth && storage) {
      const token = tokenOverride ?? storage.getAccess();
      if (token) h.set("Authorization", `Bearer ${token}`);
    }

    return fetch(`${API_BASE}${path}`, { ...rest, headers: h });
  };

  let res = await ejecutar();

  // Si el access_token expiró, renovar UNA sola vez y reintentar
  if (res.status === 401 && auth && storage) {
    const cloned = (await res.clone().json().catch(() => null)) as ApiErrorEnvelope | null;
    if (cloned?.error.codigo === "TOKEN_EXPIRADO") {
      const nuevos = await renovarTokensUnaVez(storage);
      res = await ejecutar(nuevos.access_token);
    }
  }

  if (res.status === 204) {
    return undefined as T;
  }

  const data = await res.json().catch(() => null);

  if (!res.ok) {
    const retryAfterHeader = res.headers.get("Retry-After");
    const env = data as ApiErrorEnvelope | null;
    throw new ApiError(
      res.status,
      env?.error.codigo ?? "ERROR_INTERNO",
      env?.error.mensaje ?? "Error inesperado",
      env?.error.detalle ?? null,
      env?.error.request_id ?? res.headers.get("X-Request-ID") ?? reqId,
      retryAfterHeader ? Number(retryAfterHeader) : undefined
    );
  }

  return data as T;
}
```

### Almacenamiento de Tokens Recomendado
- **Mobile (React Native / Flutter / Capacitor):** Guardar `refresh_token` en Keychain / Keystore (`expo-secure-store`, `flutter_secure_storage`), `access_token` en memoria.
- **Web:** Mantener `access_token` en memoria (store/estado) y `refresh_token` en almacenamiento persistente solo si la política del proyecto lo permite (evitar exponerlo en logs o analytics). Limpiar **todo** estado local y caché offline de usuario al hacer logout o recibir `401 NO_AUTENTICADO` tras refresh fallido.

---

## 4. Reglas Críticas de Payloads y Validación

Para evitar errores `422 VALIDACION` y `400 PETICION_INVALIDA`:

1. **Nunca envíes campos extra:** Todos los DTOs de entrada tienen `extra="forbid"`. Por ejemplo, no envíes `confirmar_contrasena`, `id` de UI o metadatos temporales en el body de `POST /v1/auth/registro` o `PUT /v1/me/preferencias`.
2. **Omite o limpia `undefined`:** Al enviar `PATCH /v1/me` o `PUT /v1/admin/tarjetas/{id}`, envía solo los campos que el usuario modificó.
3. **Consentimientos obligatorios en registro:** Deben ser exactamente 2 elementos:
   ```json
   [
     { "documento": "aviso_privacidad", "version": "v0-prueba" },
     { "documento": "terminos", "version": "v0-prueba" }
   ]
   ```
   *(Centraliza la constante de versión en `VITE_LEGAL_VERSION` para sincronizarla con `VERSION_AVISO_PRIVACIDAD` / `VERSION_TERMINOS` del backend).*
4. **Regla de contraseña en UI (antes de llamar al API):** Validar mínimo 8 caracteres y al menos un número (`/\d/`).
5. **UUIDs de idempotencia en cliente:** Usa `crypto.randomUUID()` antes de enviar:
   - `POST /v1/sprints/{id}/intentos` (`{ id }`)
   - `POST /v1/examenes/{sprint_id}/intentos` (`{ id }`)
   - `POST /v1/intentos/{id}/respuestas` (`{ id, ... }`)
   - `POST /v1/apelaciones/{id}/juicios` (`{ id, veredicto }`)
   Si una petición falla por timeout/red, reintenta con el **mismo `id`**.

---

## 5. Guía de Integración por Flujo Funcional

### 5.1 Autenticación, Registro y Bootstrap de Sesión

#### Secuencia de Registro / Login
1. `POST /v1/auth/registro` (201) o `POST /v1/auth/login` (200) -> guarda `access_token` y `refresh_token`.
2. **Bootstrap inicial en paralelo** (ya autenticado):
   - `GET /v1/me` -> datos del usuario, `rol` (decidir si mostrar acceso a Admin), `zona_horaria`.
   - `GET /v1/me/estado` -> `vidas`, `proxima_vida_en`, `monedas`, `xp`, `nivel`, `racha_actual`, `amparo_activo`.
   - `GET /v1/me/inventario` -> contadores de `lupa`, `abogado`, `amparo`, `congelar_racha`.
   - `GET /v1/modulos` -> progreso real por módulo.
   - `GET /v1/retos/hoy` -> dispara asignación lazy del reto del día en la zona del usuario.
   - `GET /v1/apelaciones` -> badge de `vencidas.length` en la barra de navegación.
3. **Sincronizar zona horaria automáticamente:** Si `Intl.DateTimeFormat().resolvedOptions().timeZone` difiere de `usuario.zona_horaria`, enviar `PATCH /v1/me` con `{ zona_horaria }` (esto asegura que rachas, retos diarios y ventanas push 09:00–21:00 funcionen en la hora real del jugador).

#### Recuperación de Contraseña
1. Pantalla "Olvidé mi contraseña" -> `POST /v1/auth/recuperar` `{ correo }`. Mostrar siempre mensaje genérico de confirmación (el backend nunca revela si el correo existe).
2. Pantalla "Nueva contraseña" -> lee el parámetro `?token=...` de la URL y envía `POST /v1/auth/restablecer` `{ token, nueva_contrasena }`.
3. Tras `200`, redirigir a Login (todas las sesiones anteriores del usuario quedan revocadas).
   - *Nota:* Revisar §7.8 porque el enlace enviado por correo apunta hoy a `{API_BASE_URL}/v1/auth/restablecer?token=...`.

#### Logout
1. Llamar `POST /v1/auth/logout` con `{ refresh_token }` (ignorar errores de red si ya no hay conexión).
2. Borrar tokens, limpiar store global y purgar datos sensibles/sesión local (manteniendo cola offline solo si aplica política de reconexión del mismo usuario).

---

### 5.2 Mapa de Módulos, Sprints y Progreso

1. **Home / Mapa de Módulos:** Consumir `GET /v1/modulos`.
   - Usar `color_token` (`"modulo-1"`, `"modulo-2"`, `"modulo-3"`, `"modulo-4"`) para mapear temas/colores de cada etapa (`Del Garage al MVP`, `Ronda Semilla`, `Escalando el equipo`, `Serie A`).
   - **No usar `GET /v1/me/perfil` para `progreso_modulos`** porque el backend devuelve `[]` fijo en ese endpoint.
2. **Detalle de Módulo:** Al abrir un módulo, consumir `GET /v1/modulos/{id}/sprints`.
   - Renderizar los sprints ordenados por `orden` (`1..5` sprints normales, `6` Examen Final con `es_examen === true`).
   - Deshabilitar visualmente aquellos con `estado === "bloqueado"`.
   - Mostrar `estrellas` (`0..3`) y corona/badge si `perfecto === true`.
3. **Pantalla Pre-Sprint:** Al tocar un sprint disponible/completado, consumir `GET /v1/sprints/{id}` para mostrar `objetivo`, barras iniciales (`ini_presupuesto`, `ini_reputacion`, `ini_velocidad`, `ini_riesgo`) y `monedas_max`.

---

### 5.3 Gameplay de Sprint Normal (Online + Comodines)

```text
[Pre-Sprint]
   │ POST /v1/sprints/{id}/intentos { id: uuid }
   ├── 403 SIN_VIDAS        ──► Modal "Sin vidas" + countdown (detalle.proxima_vida_en)
   ├── 403 SPRINT_BLOQUEADO ──► Toast / bloqueo según detalle.motivo
   ├── 409 INTENTO_EN_CURSO ──► Modal "Tienes un intento en curso" (detalle.intento_id)
   │                             ├─ "Continuar": si hay paquete en caché local reanudar,
   │                             │  o consultar GET /v1/intentos/{intento_id}
   │                             └─ "Abandonar": POST /v1/intentos/{intento_id}/abandonar
   └── 201 PaqueteSprintRespuesta
          │ Guardar paquete + clave_intento en almacenamiento local (IndexedDB / SQLite)
          ▼
[Loop tarjetas orden = 1..10]
   ├─ (Opcional) Comodín: POST /v1/intentos/{id}/comodines
   │    ├─ "lupa"    (requiere tarjeta_orden) ──► resaltar efecto.palabras_trampa en texto
   │    ├─ "abogado" (requiere tarjeta_orden) ──► mostrar banner con efecto.nota_abogado
   │    └─ "amparo"  (sin tarjeta_orden)      ──► activar escudo UI (amparo_activo = true)
   ├─ Jugador elige veredicto (swipe o botones según preferencias.botones_en_lugar_de_deslizar)
   ├─ Según tarjeta.tipo:
   │    ├─ "normal"        ──► micro_pregunta ("por_que") -> enviar por_que_opcion_id
   │    ├─ "evidencia"     ──► visor de código/cláusula (líneas 1..N seleccionables -> lineas_subrayadas)
   │    │                      + micro_pregunta -> enviar por_que_opcion_id
   │    └─ "justificacion" ──► micro_pregunta ("justificacion") -> enviar justificacion_opcion_id
   ├─ POST /v1/intentos/{id}/respuestas { id: uuid, tarjeta_id, veredicto, segundos, ... }
   │    └─ Mostrar feedback (resultado, veredicto_correcto, explicacion, impacto, bonos, amparo_usado)
   ├─ Si cierre !== null:
   │    ├─ cierre.estado === "completado" ──► Pantalla Victoria (estrellas, XP, monedas, insignias_nuevas)
   │    └─ cierre.estado === "quebrado"   ──► Pantalla Quiebra (riesgo >= 100 o presupuesto <= 0)
   │    └─ Refrescar GET /v1/me/estado, GET /v1/modulos y GET /v1/retos/hoy
   └─ Si cierre === null ──► Avanzar a tarjeta siguiente_orden
```

#### Detalles clave para evitar bugs en Sprint
- **Medición de `segundos`:** Iniciar un cronómetro al mostrar la tarjeta y detenerlo al confirmar la respuesta. **Importante:** acotar siempre el valor a `[0.0, 999.99]` (`segundos.clamp(0.0, 999.99)`), porque en PostgreSQL la columna `respuestas.segundos` es `NUMERIC(5, 2)` y enviar `>= 1000.0` (ej. si el usuario dejó la app en segundo plano >16 min) provoca un error `500`.
- **Líneas de evidencia (`lineas_subrayadas`):** Son **1-indexed** (la primera línea de `evidencia.contenido_texto.split(/\r?\n/)` es la `1`, no la `0`). El servidor compara igualdad exacta de conjuntos (`set(lineas_subrayadas) == set(lineas_infractoras)`).
- **Comodines en tarjeta:**
  - Bloquear el botón de `lupa` o `abogado` en esa tarjeta una vez usado (evita `409 COMODIN_YA_USADO`).
  - Bloquear el botón de `amparo` si `amparo_activo === true`.
  - No mostrar `congelar_racha` dentro del sprint (no es usable manualmente; es pasivo).
  - Si `inventario[comodin] === 0`, ofrecer atajo o deshabilitar el botón.
- **Recuperación si se reintenta una respuesta (idempotencia):** Si `POST /v1/intentos/{id}/respuestas` se reintentó tras una caída de red con el mismo `id`, recuerda que el backend devuelve `cierre: null` y `siguiente_orden: null` en el replay. Si notas `estado_intento !== "en_curso"` con `cierre === null`, o `siguiente_orden === null`, llama `GET /v1/intentos/{id}` para confirmar el estado real del intento.

---

### 5.4 Modo Offline: Descifrado AES-256-GCM y Sincronización

Solo los **sprints normales** soportan juego offline (los exámenes finales requieren conexión continua por validación de reloj en servidor).

#### Paso 1: Persistir el paquete al recibir `201` de `POST /v1/sprints/{id}/intentos`
Guarda en almacenamiento persistente (IndexedDB en Web / SQLite o MMKV en Mobile):
- `intento_id`, `clave_intento`, `vidas`, `indicadores`, `tarjetas[]`, `respuestas_locales[]`, `cola_sync[]`.

#### Paso 2: Descifrar `resolucion_cifrada` localmente (Web Crypto API — estándar Web & React Native/Expo con polyfill)
```ts
// src/crypto/descifrarResolucion.ts
import type { ResolucionDescifrada } from "../api/types";

function base64ToBytes(b64: string): Uint8Array {
  const bin = atob(b64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) {
    bytes[i] = bin.charCodeAt(i);
  }
  return bytes;
}

export async function descifrarResolucion(
  claveIntentoB64: string,
  intentoId: string,
  tarjetaId: string,
  resolucionCifradaB64: string
): Promise<ResolucionDescifrada> {
  const keyBytes = base64ToBytes(claveIntentoB64); // 32 bytes (AES-256)
  const blob = base64ToBytes(resolucionCifradaB64);

  // Formato exacto del backend (app/core/security.py):
  // nonce (12 bytes) || ciphertext || tag (16 bytes)
  // Web Crypto API espera `ciphertext || tag` juntos en el parámetro data.
  const nonce = blob.slice(0, 12);
  const ciphertextConTag = blob.slice(12);
  const aad = new TextEncoder().encode(`${intentoId}:${tarjetaId}`);

  const cryptoKey = await crypto.subtle.importKey(
    "raw",
    keyBytes,
    { name: "AES-GCM" },
    false,
    ["decrypt"]
  );

  const plaintext = await crypto.subtle.decrypt(
    {
      name: "AES-GCM",
      iv: nonce,
      additionalData: aad,
      tagLength: 128,
    },
    cryptoKey,
    ciphertextConTag
  );

  const jsonStr = new TextDecoder("utf-8").decode(plaintext);
  return JSON.parse(jsonStr) as ResolucionDescifrada;
}
```
> **Importante:** Solo descifra la resolución de una tarjeta **después** de que el usuario confirme su respuesta offline, para no exponer las respuestas antes de tiempo en memoria/estado de UI.

#### Paso 3: Evaluación local y cola de sincronización
Cuando no hay conexión:
1. Descifra `tarjeta.resolucion_cifrada` para mostrar retroalimentación inmediata (`veredictos[veredicto]`, `explicacion`, deltas acotados a `[0, 100]`, detección local de quiebra si `riesgo_legal >= 100 || presupuesto <= 0`).
2. Encola en `cola_sync` el objeto `ElementoSyncInput` con un `id = crypto.randomUUID()` y `respondido_en = new Date().toISOString()`.
3. **Recuerda:** el backend es siempre la **fuente de verdad** para XP, monedas, vidas, estrellas, apelaciones e insignias. Marca en UI los premios offline como "Pendiente de sincronizar" hasta recibir la respuesta del servidor.

#### Paso 4: Reconciliación al recuperar conexión (`POST /v1/sync/respuestas`)
1. Detecta reconexión (`window.addEventListener("online")` / `NetInfo`) y también al abrir la app.
2. Envía la cola en **orden cronológico estricto** en lotes de máximo **50 elementos** (`SyncRespuestasInput`).
3. Procesa `SyncRespuestasRespuesta`:
   - Por cada elemento en `resultados`:
     - `"aplicada"` o `"duplicada"` -> eliminar de la cola local.
     - `"rechazada"` -> revisar `motivo`:
       - `INTENTO_CERRADO`, `YA_RESPONDIDA`, `NO_ENCONTRADO` -> descartar de la cola (irrecuperable).
       - `ERROR_INTERNO` -> mantener en cola con backoff exponencial.
   - Sobrescribir el estado del store global con `jugador` (`vidas`, `monedas`, `xp`, `nivel`, `racha_actual`, `amparo_activo`).
   - Revisar `intentos`: si algún intento trae `cierre !== null`, mostrar/actualizar resultados definitivos, insignias nuevas y refrescar `GET /v1/modulos`.
4. **Cuidado con límite de 24 horas:** El worker cierra como `abandonado` cualquier intento `en_curso` con >24h desde `iniciado_en`. Informa al usuario si tiene respuestas offline antiguas que deba sincronizar pronto.

---

### 5.5 Examen Final (Jefe de Crisis) y Pausas

> **Conexión obligatoria:** El Examen Final siempre se ejecuta online (no se descarga paquete cifrado) porque los cronómetros de decisión y contraargumento se validan con el reloj del servidor.

#### Flujo completo de Examen Final
1. **Iniciar:** `POST /v1/examenes/{sprint_id}/intentos { id: uuid }`.
   - Renderizar `titulo_crisis`, `descripcion_crisis`, barra de vida del jefe (`hp_jefe`), `vidas`, indicador de `hora_crisis` (`0h / 6h / 24h / 72h`) y tarjeta de `decision`.
   - Iniciar cuenta regresiva con `decision.segundos_limite` (recomendado mostrar `segundos_limite - 2` visualmente para absorber latencia de red).
   - **No mostrar comodines** (prohibidos en examen -> `403 SIN_PERMISO`).
2. **Enviar decisión:** `POST /v1/intentos/{id}/respuestas` guardando el `respuesta_id` generado en cliente (`datos.id`).
   - Si `resultado === "correcto"` -> usar `resp.contraargumento` (`replica_jefe`, `fundamentos`, `segundos_limite`) para abrir la fase de **Contraargumento** y enviar `POST /v1/intentos/{id}/contraargumento` con `{ respuesta_id, fundamento_id }`.
     - Si `contraargumento_ok === true` -> animar daño al jefe (`hp_jefe` baja).
     - Si `contraargumento_ok === false` -> animar pérdida de vida (`vidas` baja).
     - Si `cierre !== null` -> mostrar victoria (y llamar `GET /v1/me/certificados` para mostrar el certificado recién emitido) o derrota (`reprobado`).
     - Si `cierre === null` -> pasar a `siguiente_decision`.
   - Si `resultado` es `"parcial" | "incorrecto" | "tiempo_agotado"`:
     - Si `cierre !== null` -> pantalla de derrota (`reprobado`).
     - Si `cierre === null` -> pasar directamente a `resp.siguiente_decision` (`DecisionExamen`).
3. **Pausa / Reanudar (solo si `preferencias.tiempo_extendido === true`):**
   - Mostrar botón de Pausa **únicamente** cuando `tiempo_extendido === true` (si no, el servidor devuelve `403 PAUSA_NO_PERMITIDA`).
   - Al pausar: `POST /v1/intentos/{id}/pausa` -> detener reloj local y mostrar tiempo acumulado (`pausa_acumulada_s` de máximo `600` segundos = 10 min).
   - Al reanudar: `POST /v1/intentos/{id}/reanudar` -> restaurar tarjeta `decision` y reiniciar el reloj con `segundos_restantes`.
   - Si devuelve `409 PAUSA_AGOTADA`: el examen fue cerrado como `abandonado`; regresar al mapa de módulo e informar al usuario.

---

### 5.6 Vidas (Countdown), Economía, Tienda y Reto Diario

#### Countdown de Vidas en el Header
- Fuente: `GET /v1/me/estado`.
- Si `vidas < vidas_max` y `proxima_vida_en !== null`:
  - Mostrar temporizador local `diff = new Date(proxima_vida_en).getTime() - Date.now()`.
  - Cuando `diff <= 0`, volver a llamar `GET /v1/me/estado` para confirmar el nuevo valor de `vidas` y el nuevo `proxima_vida_en` (o `null` si ya llegó a 5/5).

#### Tienda e Inventario
1. Cargar en paralelo `GET /v1/tienda`, `GET /v1/me/estado` y `GET /v1/me/inventario`.
2. Deshabilitar compra si `monedas < comodin.precio * cantidad`.
3. Selector de cantidad acotado a `1..10` (el backend rechaza `< 1` o `> 10` con `422`).
4. Comprar con `POST /v1/tienda/compras { comodin, cantidad }` -> actualizar inmediatamente `monedas` e `inventario` con la respuesta `CompraRespuesta`.
5. Explicar en la tarjeta de `congelar_racha` que se activa **automáticamente** si el usuario falta un día, sin botón manual.

#### Historial de Movimientos
- Endpoint: `GET /v1/me/movimientos?pagina=1&por_pagina=20`.
- **Importante:** Revisar §7.4 (hay un bug de `.value` sobre string en `usuarios/servicio.py` L188 que debe parchearse en backend antes de habilitar esta vista contra PostgreSQL real).

#### Reto Diario
- Cargar `GET /v1/retos/hoy` al iniciar app y refrescarlo al terminar cada sprint.
- Mostrar barra de progreso `avance / meta` y estado `completado` (+`recompensa_monedas` acreditadas automáticamente al completarlo).

---

### 5.7 Apelaciones (Repetición Espaciada)

1. **Buzón:** `GET /v1/apelaciones`.
   - Tab/sección **Vencidas (Listas para juicio):** `vencidas[]` (mostrar badge numérico con `vencidas.length`).
   - Tab/sección **Próximas:** `proximas[]` (mostrar solo fecha/countdown de `proxima_revision`, **NO permitir abrir** ni llamar `GET /v1/apelaciones/{id}` porque devolverá `400 PETICION_INVALIDA`).
2. **Abrir juicio:** `GET /v1/apelaciones/{id}` -> muestra `etapa` (`1/3`, `2/3`, `3/3`), personaje, texto y `evidencia` (si aplica).
   - Nota: En apelaciones **no hay micro-pregunta ni selección de líneas**, solo el veredicto (`legal | ilegal | condicional | escalar`).
3. **Resolver juicio:** `POST /v1/apelaciones/{id}/juicios { id: uuid, veredicto }`.
   - Mostrar resultado (`correcto` avanza de etapa o gana en etapa 3; `parcial`/`incorrecto` reinicia a etapa 1 en +3 días).
   - Si `vida_recuperada === true`: mostrar animación de **+1 vida recuperada** y actualizar `vidas` en el store global.
   - Refrescar `GET /v1/apelaciones` y `GET /v1/me/estado` (también actualiza racha).

---

### 5.8 Preferencias de Accesibilidad, Push, ARCO y Borrado

#### Preferencias
- **Carga al iniciar sesión:** Llamar `GET /v1/me/preferencias` en el bootstrap para sincronizar las preferencias del usuario entre dispositivos (incluyendo `tiempo_extendido`, `modo_oscuro` y notificaciones).
- **Guardado:** Cada cambio del usuario envía el **objeto completo** a `PUT /v1/me/preferencias` (no parcial, porque campos omitidos se sobrescriben con defaults) y actualiza la caché local.
- **Aplicación obligatoria en UI:**
  - `modo_oscuro`: alternar tema claro/oscuro.
  - `escala_texto` (`1.0 .. 2.0`): escalar `font-size` raíz / tipografía.
  - `botones_en_lugar_de_deslizar`: reemplazar gestos de swipe de tarjetas por 4 botones explícitos (`Legal`, `Ilegal`, `Condicional`, `Escalar`).
  - `etiquetas_lector`: habilitar `aria-label` / `accessibilityLabel` descriptivos extendidos.
  - `reducir_animaciones`: respetar junto a `prefers-reduced-motion`.
  - `haptica`: controlar vibración táctil en móvil.
  - `tiempo_extendido`: habilitar el botón de Pausa en exámenes y advertir al usuario que sus relojes de examen pasan a `1.5x`.

#### Notificaciones Push (Mobile)
- Tras login y permiso concedido por el SO, enviar `POST /v1/me/dispositivos` con `{ plataforma: "android" | "ios", token }`.
- Re-enviar si FCM/APNs rota el token del dispositivo.

#### Derechos ARCO y Eliminación de Cuenta
- **Exportar mis datos:** `GET /v1/me/datos` -> descargar como archivo `mis-datos-abogator.json` o mostrar vista legible.
- **Eliminar cuenta:** Mostrar modal de doble confirmación advirtiendo que la cuenta se desactivará de inmediato y sus datos se anonimizarán en 30 días. Llamar `DELETE /v1/me` (esperar `204 No Content`), limpiar tokens locales y redirigir a Login.

---

### 5.9 Panel de Administración

- **Control de acceso:** Mostrar navegación `/admin` solo si `usuario.rol === "admin"`. Si cualquier llamada devuelve `403 SIN_PERMISO`, redirigir al Home.
- **Gestión de Tarjetas:**
  - Listar con filtros: `GET /v1/admin/tarjetas?sprint_id=&tipo=&activa=&version=`.
  - Crear: `POST /v1/admin/tarjetas`. Recordar que nace con **`activa: false`** -> ofrecer botón inmediato de "Activar" (`PATCH /v1/admin/tarjetas/{id}/estado { activa: true }`).
  - **Validación en formulario antes de enviar:**
    - Veredictos: exactamente 1 `correcto`, máximo 2 `parcial`, deltas `-100..100`.
    - Micro-pregunta: exactamente 2 opciones con IDs únicos y 1 `es_correcta: true`.
    - Tipo `normal` -> `evidencia: null`, `micro_pregunta.tipo: "por_que"`.
    - Tipo `evidencia` -> `evidencia.requerida: true`, `lineas_infractoras` >= 1 y dentro del número de líneas de `contenido_texto`, `micro_pregunta.tipo: "por_que"`.
    - Tipo `justificacion` -> `evidencia: null`, `micro_pregunta.tipo: "justificacion"`.
  - **Edición (Versionado Inmutable):** Solo habilitar edición sobre tarjetas con `activa === true`. Al guardar `PUT /v1/admin/tarjetas/{id}`, **la respuesta trae un NUEVO `id` (UUID) y `version + 1`** y la anterior queda inactiva. Reemplazar el ID en la ruta/estado del editor inmediatamente.
- **Gestión de Escenarios de Examen:**
  - Usar `POST /v1/admin/escenarios` (primera carga) o `PUT /v1/admin/escenarios/{sprint_id}` (reemplazo).
  - Validar en UI: `sprint_id` con `es_examen === true`, exactamente 10 decisiones `orden 1..10`, `hora_crisis` en `{0, 6, 24, 72}` sin decrecer, y que todas las `tarjeta_id` pertenezcan al **mismo módulo**.
- **Comodines y Métricas:**
  - `PUT /v1/admin/comodines/{clave}` (`lupa | abogado | amparo | congelar_racha`) para editar `precio` (>=1) o `activo`.
  - `GET /v1/admin/metricas` para gráficas de tasa de acierto y quiebras por sprint (tener en cuenta que `retencion_apelaciones` viene hoy en `0`).

---

## 6. Matriz de Manejo de Errores en UI

| `error.codigo` | HTTP | Acción recomendada en Frontend |
| :--- | :---: | :--- |
| `TOKEN_EXPIRADO` | 401 | Interceptar silenciosamente con mutex single-flight (`POST /v1/auth/renovar`) y reintentar la petición original. |
| `NO_AUTENTICADO` | 401 | Limpiar sesión local y redirigir a `/login` ("Tu sesión ha expirado"). |
| `CREDENCIALES_INVALIDAS` | 401 | Mostrar error inline en formulario de login ("Correo o contraseña incorrectos"). |
| `EMAIL_EN_USO` | 409 | Marcar campo correo en registro con enlace rápido a "Iniciar sesión". |
| `VALIDACION` | 422 | Mapear `detalle.campos` (`campo` -> `error`) directamente a los inputs del formulario. |
| `PETICION_INVALIDA` | 400 | Mostrar `detalle.motivo` o `mensaje` en toast/banner (útil en consentimientos, token de recuperación, apelación no vencida). |
| `SIN_VIDAS` | 403 | Abrir modal "Sin vidas" mostrando cuenta regresiva con `detalle.proxima_vida_en` + botón a Apelaciones para recuperar vida. |
| `SPRINT_BLOQUEADO` | 403 | Mostrar mensaje contextual según `detalle.motivo` (`sprints_previos_incompletos`, `examen_ya_aprobado`, `contenido_insuficiente`, `escenario_no_cargado`). |
| `INTENTO_EN_CURSO` | 409 | Leer `detalle.intento_id` y ofrecer modal "Retomar intento" / "Abandonar intento anterior". |
| `INTENTO_CERRADO` | 409 | Consultar `GET /v1/intentos/{id}` y redirigir a pantalla de resumen o mapa de sprints. |
| `YA_RESPONDIDA` | 409 | Avanzar a la siguiente tarjeta o resincronizar con `GET /v1/intentos/{id}`. |
| `COMODIN_YA_USADO` | 409 | Deshabilitar el comodín en la tarjeta actual / sincronizar `amparo_activo`. |
| `SALDO_INSUFICIENTE` | 409 | Mostrar monedas faltantes (`detalle.total_requerido - detalle.monedas_actuales`) o cantidad insuficiente en inventario. |
| `PAUSA_NO_PERMITIDA` | 403 | Ocultar botón pausa; indicar activar `tiempo_extendido` en Preferencias. |
| `PAUSA_AGOTADA` | 409 | Informar que se superaron los 10 minutos de pausa y el examen se cerró; volver al módulo. |
| `SIN_PERMISO` | 403 | Redirigir fuera de rutas admin o deshabilitar comodines en examen. |
| `NO_ENCONTRADO` | 404 | Mostrar estado vacío / 404 y refrescar catálogo. |
| `DEMASIADAS_PETICIONES` | 429 | Bloquear reintentos durante `Retry-After` (o `detalle.retry_after`) segundos y mostrar contador al usuario. |
| `ERROR_INTERNO` | 500 | Mostrar error genérico + incluir `error.request_id` en el soporte/log para rastreo. |

---

## 7. Guía Específica de Implementación en Flutter / Dart

### Dependencias recomendadas (`pubspec.yaml`)
```yaml
dependencies:
  dio: ^5.7.0
  flutter_secure_storage: ^9.2.2
  cryptography: ^2.7.0          # AES-256-GCM offline con AAD
  sqflite: ^2.4.1               # Paquetes offline y cola de sync
  uuid: ^4.5.1                  # UUID v4 para idempotencia
  connectivity_plus: ^6.1.0     # Detección de reconexión para POST /v1/sync/respuestas
  firebase_core: ^3.8.0
  firebase_messaging: ^15.1.5   # Tokens FCM para POST /v1/me/dispositivos
  app_links: ^6.3.2             # Deep link abogator://restablecer?token=...
```

### 7.1 Interceptor `Dio` con Mutex Single-Flight para Refresh Token
```dart
import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({
    required this.dio,
    required this.refreshDio,
    required this.storage,
    required this.onSessionRevoked,
  });

  final Dio dio;
  final Dio refreshDio; // Instancia separada SIN este interceptor
  final FlutterSecureStorage storage;
  final Future<void> Function() onSessionRevoked;

  Completer<String?>? _refreshCompleter;
  final _uuid = const Uuid();

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    options.headers['X-Request-ID'] = 'fl_${_uuid.v4().substring(0, 8)}';
    if (options.extra['auth'] != false) {
      final token = await storage.read(key: 'access_token');
      if (token != null) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final codigo = err.response?.data is Map
        ? err.response?.data['error']?['codigo']
        : null;

    if (err.response?.statusCode == 401 &&
        codigo == 'TOKEN_EXPIRADO' &&
        err.requestOptions.extra['retried'] != true) {
      final nuevoToken = await _renovarUnaVez();
      if (nuevoToken != null) {
        final req = err.requestOptions;
        req.headers['Authorization'] = 'Bearer $nuevoToken';
        req.extra['retried'] = true;
        try {
          final resp = await dio.fetch(req);
          return handler.resolve(resp);
        } on DioException catch (e) {
          return handler.next(e);
        }
      }
    }
    handler.next(err);
  }

  Future<String?> _renovarUnaVez() async {
    if (_refreshCompleter != null) return _refreshCompleter!.future;
    _refreshCompleter = Completer<String?>();
    try {
      final refresh = await storage.read(key: 'refresh_token');
      if (refresh == null) {
        await onSessionRevoked();
        _refreshCompleter!.complete(null);
        return null;
      }
      final res = await refreshDio.post(
        '/auth/renovar',
        data: {'refresh_token': refresh},
      );
      final newAccess = res.data['access_token'] as String;
      final newRefresh = res.data['refresh_token'] as String;
      await storage.write(key: 'access_token', value: newAccess);
      await storage.write(key: 'refresh_token', value: newRefresh);
      _refreshCompleter!.complete(newAccess);
      return newAccess;
    } catch (_) {
      await storage.deleteAll();
      await onSessionRevoked();
      _refreshCompleter!.complete(null);
      return null;
    } finally {
      _refreshCompleter = null;
    }
  }
}
```

### 7.2 Descifrado Offline AES-256-GCM en Dart (`package:cryptography`)
```dart
import 'dart:convert';
import 'package:cryptography/cryptography.dart';

Future<Map<String, dynamic>> descifrarResolucionOffline({
  required String claveIntentoB64,
  required String intentoId,
  required String tarjetaId,
  required String resolucionCifradaB64,
}) async {
  final algorithm = AesGcm.with256bits();
  final secretKey = SecretKey(base64Decode(claveIntentoB64));
  final blob = base64Decode(resolucionCifradaB64);

  // Formato exacto del backend: nonce(12) || ciphertext || tag(16)
  final nonce = blob.sublist(0, 12);
  final tagStart = blob.length - 16;
  final cipherText = blob.sublist(12, tagStart);
  final mac = Mac(blob.sublist(tagStart));

  final secretBox = SecretBox(cipherText, nonce: nonce, mac: mac);
  final aad = utf8.encode('$intentoId:$tarjetaId');

  final clearBytes = await algorithm.decrypt(
    secretBox,
    secretKey: secretKey,
    aad: aad,
  );
  return jsonDecode(utf8.decode(clearBytes)) as Map<String, dynamic>;
}
```

### 7.3 Firebase Push y Deep Link de Recuperación en Flutter
- **Push (`firebase_messaging`):**
  1. Solicitar permiso (`FirebaseMessaging.instance.requestPermission()`).
  2. Obtener token con `FirebaseMessaging.instance.getToken()` y registrarlo con `POST /v1/me/dispositivos` (`{"plataforma": Platform.isIOS ? "ios" : "android", "token": token}`).
  3. Suscribirse a `FirebaseMessaging.instance.onTokenRefresh` para re-registrar automáticamente cuando FCM rote el token.
  4. En el servidor, colocar el JSON de Service Account en `./secrets/firebase-service-account.json` (ignorado en `.gitignore`), configurar `PUSH_BACKEND=real` y `FIREBASE_CREDENTIALS_PATH=/app/secrets/firebase-service-account.json` en `.env`, y levantar con `docker compose up -d --build`.
- **Deep Link de recuperación (`app_links`):**
  1. Registrar el scheme `abogator://` en `AndroidManifest.xml` e `Info.plist` (o Universal/App Links si `FRONTEND_URL` usa `https://`).
  2. Escuchar `abogator://restablecer?token=<TOKEN>`, extraer `uri.queryParameters['token']` y abrir la pantalla de nueva contraseña que envía `POST /v1/auth/restablecer`.
- **Preferencias al iniciar sesión:** Llamar `GET /v1/me/preferencias` en el bootstrap paralelo junto con `GET /v1/me`, `GET /v1/me/estado`, `GET /v1/me/inventario`, `GET /v1/modulos`, `GET /v1/retos/hoy` y `GET /v1/apelaciones`.
