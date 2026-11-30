# Reporte
- **Tarea:** T-14b · Formato, análisis y pruebas de la conexión con el backend
- **Rama:** `fix/14-formato-y-ci`
- **Estado:** terminada y subida. El Pull Request hacia `develop` lo abre el usuario; no hice merge. No cambié comportamiento, textos visibles ni contratos con el backend.

## Resumen
- **Formato:** `dart format --output=none --set-exit-if-changed lib test` sale con **0**. Lo hice en un commit aparte y solo de formato.
- **Análisis:** `flutter analyze` da `No issues found!`. Había 48 avisos de estilo (`info`, ningún `warning` ni `error`), todos en el código de la conexión; los corregí con `dart fix`, en un commit por regla.
- **Pruebas:** **3365**, todas en verde. Son las 3350 de antes más 15 nuevas de la conexión. No borré ni debilité ninguna.
- **Documentos:** la especificación y la guía del backend se movieron a `ai/conocimiento/10-…` y `11-…` con `git mv`, y corregí el enlace interno.
- **Firebase:** `google-services.json` y `GoogleService-Info.plist` quedan ignorados; ninguno estaba versionado.
- **Build de Android (`flutter build apk --debug`):** no pude compilarlo en mi entorno porque falta el NDK (D3).

## 1 · Formato
- Versión: `Flutter 3.50.0 • channel stable`, `Dart 3.14.0`, la misma del CI.
- `dart format lib test`: `Formatted 337 files (20 changed)`. Son **exactamente los 20** que marcó el CI; no tocó ningún otro archivo.
- El commit «Se formatea el código de la conexión con dart format» solo trae lo que cambió el formateador: saltos de línea, sangría y comas finales.

## 2 · Análisis y pruebas
- **`flutter pub get`:** cambió `pubspec.lock`, que no tenía ninguna de las dependencias nuevas («Changed 44 dependencies!»), porque `f1d4a69` cambió `pubspec.yaml` sin actualizar el lock. Lo subí en un commit propio («Se actualiza pubspec.lock con las dependencias de la conexión»). No cambié `pubspec.yaml` ni ninguna versión pedida (D1).
- **`flutter analyze`:** antes de arreglarlo daba 48 avisos, todos `info`:

| Regla | Avisos | Arreglo (un commit cada uno) |
|---|---|---|
| `prefer_initializing_formals` | 32 | Inicializadores formales privados (`{required this._api}`). Quien llama sigue usando el mismo nombre (`api:`). 11 archivos. |
| `use_null_aware_elements` | 13 | En `api_abogator.dart`, `'clave': ?valor` en lugar de `if (valor != null) 'clave': valor`. Es lo mismo: si el valor es `null`, no se envía el campo. |
| `prefer_null_aware_operators` | 1 | En `repositorio_apelaciones_http.dart`, `resp.proximaRevision?.difference(…)…` en lugar de comparar con `null`. Toda la cadena se corta igual. |
| `avoid_redundant_argument_values` | 2 | Quité argumentos que repetían el valor por defecto: `cantidad: 1` en `comprarArticulo` (tienda HTTP) y `responseType: ResponseType.json` (`cliente_api.dart`, el valor por defecto de Dio). |

  - Después: `No issues found!`
- **`flutter test`:** `3365 {'success': 3365}` en la suite completa, con el reportador JSON.
  - Nuevas: `descifrador_offline_test` (4), `repositorios_http_test` (8) e `interceptor_autenticacion_test` (3).
  - No falló ninguna prueba, así que el punto 2 no necesitó más arreglos.
- **Sin red ni almacenamiento seguro reales en las pruebas:**
  - `usarBackendReal = !ConfiguracionApi.usarMocksSolicitado && !_enPruebas`, con `_enPruebas` detectado por `FLUTTER_TEST`. En pruebas, todos los proveedores devuelven mocks, `ServicioPushNoOp` y `ConexionSimulada`.
  - `almacenTokensProvider` usa memoria en pruebas.
  - Las tres pruebas nuevas usan un `HttpClientAdapter` falso, `AlmacenTokensEnMemoria` y `AlmacenPaquetesEnMemoria`.

### Dependencias nuevas (frente a `develop` antes de `f1d4a69`)
| Paquete | Pedida | Resuelta | Para qué |
|---|---|---|---|
| `dio` | ^5.7.0 | 5.11.1 | Cliente HTTP de la API `/v1` (`ClienteApi`, interceptor de autenticación) |
| `flutter_secure_storage` | ^9.2.2 | 9.2.4 | Tokens en Keychain y Keystore (`AlmacenTokensSeguro`) |
| `cryptography` | ^2.7.0 | 2.9.0 | AES-256-GCM para descifrar las resoluciones offline |
| `connectivity_plus` | ^6.1.0 | 6.1.5 | Detecta la conexión real (`ConexionRed`) |
| `firebase_core` | ^3.8.0 | 3.15.2 | Base de Firebase para el push |
| `firebase_messaging` | ^15.1.5 | 15.2.10 | Notificaciones push (token FCM a `POST /v1/me/dispositivos`) |
| `app_links` | ^6.3.2 | 6.4.1 | Enlaces profundos (`abogator://restablecer`, `abogator://buzon/<id>`) |
| `uuid` | ^4.5.1 | 4.6.0 | `X-Request-ID` de cada petición |

- Además, `android/app/build.gradle.kts` sube `minSdk` a 23 como mínimo (lo piden `flutter_secure_storage` y `firebase_messaging`).

### Build de Android
- Corrí `flutter build apk --debug` sin `android/app/google-services.json`. Falló al configurar `:app`, antes de compilar: `Android sdkmanager did not install NDK 28.2.13676358` («Package ndk not found»). Es un problema de mi entorno (el SDK local no tiene ese NDK), no del código.
- Por eso **no pude confirmar** que el build pase sin Firebase. Lo que sí comprobé en el código es que `build.gradle.kts` solo aplica `com.google.gms.google-services` si existe `google-services.json` (`if (file("google-services.json").exists())`), así que sin el archivo el plugin no se aplica (D3).

## 3 · Documentos
- `ESPECIFICACION_BACKEND_ENDPOINTS.md` pasó a `ai/conocimiento/10-especificacion-backend-endpoints.md`, sin cambios en el contenido (100 % de similitud en git).
- `GUIA_INTEGRACION_FRONTEND.md` pasó a `ai/conocimiento/11-guia-integracion-frontend.md`, con un solo cambio: el enlace de la línea 4, que ahora apunta a `./10-especificacion-backend-endpoints.md`.
- En la raíz solo queda `README.md`, que no toqué.
- **Referencias a los nombres viejos:** quedan 5 en comentarios de `lib/`:
  - `descifrador_offline.dart:12-13`
  - `repositorio_examen_http.dart:45`
  - `dtos_api.dart:1`
  - `interceptor_autenticacion.dart:10`
  - `bootstrap_sesion.dart:12`

  No los cambié porque `lib/` solo se podía tocar para formato y arreglos del punto 2 (D2).

## 4 · Grafo, plan y documentos de conocimiento
- **`ai/grafo.md`:**
  - **Tareas:** T-14 pasa a **hecho con reservas** («conexión escrita; falta prueba de extremo a extremo con el backend»), y la T-14b queda `en curso`.
  - **Flujo:** `MOCKS -.T-14 HTTP fuera de pruebas.-> API`.
  - **Filas actualizadas:**
    - SIG apunta a esta tarea.
    - EXT-BACK: repositorio `Arius-net/Abogator-Backend`, rama `develop`.
    - PROV-REPO, `en curso`: `usarBackendReal` y los proveedores nuevos.
    - REPO-* y SERVICIO-CONEXION: sus flechas a las implementaciones nuevas.
  - **Nodos nuevos**, solo con lo que dice el código:
    - Documentos: DOC-10 y DOC-11.
    - Capa de red: RED-CONFIG, RED-CLIENTE, RED-INTERCEPTOR, RED-TOKENS, RED-API, RED-DTOS y RED-ERRORES.
    - Repositorios y servicios: REPO-HTTP (con `MapeadoresApi`), DESCIFRADOR-OFFLINE, PAQUETES-OFFLINE, CONEXION-RED, SERVICIO-PUSH, SERVICIO-ENLACES y BOOTSTRAP-SESION.
    - Pruebas: TEST-RED, TEST-HTTP y TEST-DESCIFRADOR.
  - **Obsoletos:** ninguno. Entrada nueva en el registro de cambios.
- **`04-plan-de-tareas.md`:** la fila de la T-14 dice «hecha con reservas», y agregué la T-14b.
- **`00-proyecto.md`:** el bloque «Pendiente de aplicar» ahora describe lo que hace el código. Con el backend:
  - La app usa los módulos en el orden en que llegan de `GET /v1/modulos` (ordenados por `numero`). El `numero` también elige el color si el `color_token` no se reconoce.
  - El backend siembra 4 módulos: Protección de datos = 1, Licencias = 2, Delitos = 3, Contratos = 4. No hay Auditoría.
  - El mock sigue igual que antes.

  No cambié el orden que decidiste.
- **`05-reglas-y-seguridad.md`:** la línea de tokens ahora dice que ya van en almacenamiento seguro (`AlmacenTokensSeguro`, con `flutter_secure_storage`), y en memoria en web y en pruebas.
- **`01-flujo-de-trabajo.md`:** no lo toqué, porque ya lo dice: «Nunca commit directo a `main` ni a `develop` (salvo documentación que el flujo permita)» (línea 33).

## 5 · Firebase en `.gitignore`
- Agregué `android/app/google-services.json` y `ios/Runner/GoogleService-Info.plist` con el comentario «Configuración de Firebase: no se versiona».
- `git check-ignore -v --no-index` confirma las dos (`.gitignore:54` y `:55`).
- `git ls-files` no encuentra ninguno de los dos, así que no estaban versionados.

## Commits
1. Se formatea el código de la conexión con dart format
2. Se actualiza pubspec.lock con las dependencias de la conexión
3. Se usan inicializadores formales en los constructores de la conexión
4. Se usan elementos con ? en los mapas de la API en lugar de if con null
5. Se usa ?. en lugar de comparar con null en las apelaciones HTTP
6. Se quitan argumentos que repiten el valor por defecto en la conexión
7. Se mueven la especificación de endpoints y la guía de integración a ai/conocimiento
8. Se ignoran los archivos de configuración de Firebase de Android e iOS
9. Se registra la T-14 con reservas y la T-14b en el grafo, el plan y las reglas, con los nodos de la conexión
10. Reescribe el reporte de la T-14b

## Pendiente de otras personas
- Prueba de extremo a extremo con el backend real.
- Confirmación del CI del backend.
- El `google-services.json` real (y `GoogleService-Info.plist` para iOS).
- El `API_BASE_URL` de producción. Sin él, la app apunta a `10.0.2.2:8000/v1` en Android y a `localhost:8000/v1` en lo demás.

## Dudas
- **D1.** Subí `pubspec.lock` regenerado. El que venía de `f1d4a69` no traía ninguna dependencia nueva, y sin él cada `pub get` resuelve versiones distintas. No cambié `pubspec.yaml`. Si preferías no versionar el lock nuevo en esta tarea, se revierte ese commit solo.
- **D2.** Quedan 5 comentarios en `lib/` que nombran `GUIA_INTEGRACION_FRONTEND.md` o `ESPECIFICACION_BACKEND_ENDPOINTS.md` con su nombre viejo. ¿Los actualizo en otra corrección? Es solo texto de comentarios.
- **D3.** No pude confirmar `flutter build apk --debug`: falta el NDK 28.2.13676358 en mi SDK de Android. No lo instalé por mi cuenta. Si quieres que lo confirme, instálalo con `sdkmanager "ndk;28.2.13676358"` desde Android Studio, o dime y lo intento.
- **D4.** El orden de módulos del backend (Datos 1, Licencias 2, Delitos 3, Contratos 4, sin Auditoría) no coincide con el que decidiste (Licencias, Datos, Delitos, Contratos, Auditoría). La app usa el que manda el servidor, así que el cambio iría en las semillas del backend.
