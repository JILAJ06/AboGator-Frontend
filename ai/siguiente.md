# T-14b · Formato, análisis y pruebas de la conexión con el backend

**Rama:** `fix/14-formato-y-ci` (ya creada desde `develop`, que está en `f1d4a69` «conexion front-back»)
**Escribe este archivo:** Claude Chat. **Escribe `reporte.md`:** Claude Code (ID **T-14b**).
**Figma:** no hace falta. Es una corrección de la T-14 (commit `f1d4a69`, hecho a mano directo en `develop`): **no agregas funciones ni cambias comportamiento.**

## Por qué existe esta tarea
El CI de `f1d4a69` falló en el primer paso (`dart format --output=none --set-exit-if-changed lib test`) con **20 archivos sin formatear**, así que `flutter analyze` y `flutter test` **nunca corrieron** con el código de la conexión (dio, flutter_secure_storage, cryptography, connectivity_plus, firebase, app_links, uuid; unas 9 800 líneas nuevas). Hasta no tenerlos en verde no se puede hablar de pasar `develop` a `main`. Además, dos documentos quedaron fuera de `ai/conocimiento/` y el grafo no refleja la T-14.

Archivos que el CI marcó (para comprobar al final que ya no salen):
`lib/core/servicios/{servicio_enlaces,servicio_push}.dart`, `lib/datos/http/{mapeadores_api,repositorio_ajustes_http,repositorio_apelaciones_http,repositorio_autenticacion_http,repositorio_examen_http}.dart`, `lib/datos/local/{almacen_paquetes_offline,base_local}.dart`, `lib/datos/red/{almacen_tokens,api_abogator,dtos_api,error_api}.dart`, `lib/datos/sincronizacion/conexion_red.dart`, `lib/funciones/acceso/bootstrap_sesion.dart`, `lib/funciones/apelaciones/sesion_apelaciones.dart`, `lib/funciones/juego/estado_juego.dart`, `test/datos/criptografia/descifrador_offline_test.dart`, `test/datos/http/repositorios_http_test.dart`, `test/datos/red/interceptor_autenticacion_test.dart`.

## 1 · Formato (punto 1)
1. Con **Flutter 3.50.0** (la versión del CI; comprueba con `flutter --version`), ejecuta `dart format lib test`. El ancho (`page_width: 100`) sale de `analysis_options.yaml`: no lo cambies.
2. **Haz este paso en un commit aparte y solo de formato** (sin ninguna otra edición), para que se pueda revisar como «solo espacios». Mensaje sugerido: `Se formatea el código de la conexión con dart format`.
3. Verifica con el mismo comando del CI: `dart format --output=none --set-exit-if-changed lib test` debe salir con código 0. Anota cuántos archivos cambió el formateador (deben ser los 20 de arriba; si cambia otros, dilo en el reporte).

## 2 · Análisis y pruebas (punto 2)
1. `flutter pub get`, luego `flutter analyze` y `flutter test` (suite completa).
2. **Resultado esperado:** `flutter analyze` sin avisos y las pruebas en verde (antes de la conexión eran **3350**; con las tres pruebas nuevas debe haber **más**, ninguna menos). Anota el número exacto.
3. Si algo falla, arréglalo **con el cambio mínimo** y en commits aparte, uno por causa, con una frase que diga qué se corrigió. Reglas:
   - Corrige solo lo que rompe análisis o pruebas por culpa de la conexión (imports sin usar, tipos, `const`, `use_build_context_synchronously`, falsos que ya no coinciden con los repositorios, pruebas que ahora ven `usarBackendReal`, etc.).
   - **No borres ni debilites pruebas** para ponerlas en verde. Si una prueba existente choca con el nuevo comportamiento y no sabes cuál tiene la razón, **déjala y anótala como D#** con el nombre de la prueba y el error.
   - Las pruebas siguen usando mocks: `usarBackendReal = !USAR_MOCKS && !enPruebas`. Confirma que ninguna prueba hace llamadas de red reales ni escribe en el almacenamiento seguro real.
   - Si el arreglo exige un cambio de **diseño o de comportamiento** (no un ajuste de tipos o estilo), no lo hagas: anótalo como D# y sigue.
4. Revisa y anota (sin cambiar nada) en el reporte:
   - Qué dependencias nuevas trae el `pubspec.yaml` frente al `develop` anterior a `f1d4a69` (la regla pide avisarlas): nombre, versión y para qué sirve.
   - Si `flutter build apk --debug` compila (cuando sea posible en tu entorno). Sin `google-services.json` el plugin de Google debe quedar desactivado (así lo deja `build.gradle.kts`); confirma que el build no falla por eso. Si no puedes compilar, dilo.

## 3 · Documentos a su lugar (punto 9)
Con `git mv` (para conservar el historial), sin cambiar su contenido salvo el enlace interno:
- `ESPECIFICACION_BACKEND_ENDPOINTS.md` → `ai/conocimiento/10-especificacion-backend-endpoints.md`
- `GUIA_INTEGRACION_FRONTEND.md` → `ai/conocimiento/11-guia-integracion-frontend.md`

El único enlace cruzado está en la guía (línea 4, apunta a `./ESPECIFICACION_BACKEND_ENDPOINTS.md`): actualízalo a `./10-especificacion-backend-endpoints.md`. Busca con `grep` que no queden otras referencias a los nombres viejos. En `README.md` no cambies nada.

## 4 · Grafo y plan (punto 10)
- `ai/grafo.md`: marca la **T-14 como hecha con reservas** («conexión escrita; falta prueba de extremo a extremo con el backend»), actualiza el flujo `MOCKS -.T-14.-> API`, la fila `SIG` (esta tarea) y `EXT-BACK` (repositorio `Arius-net/Abogator-Backend`, rama `develop`). Agrega los nodos nuevos **solo con lo que leas en el código** (no inventes): capa de red (`lib/datos/red/*`: `ConfiguracionApi`, `ClienteApi`/`api_abogator`, `InterceptorAutenticacion`, `AlmacenTokens`, DTOs y errores), repositorios HTTP (`lib/datos/http/*` y `mapeadores_api`), `DescifradorOffline`, `AlmacenPaquetesOffline`, `ServicioPush`, `ServicioEnlaces`, `bootstrap_sesion`, y el cambio de `PROV-REPO` (elige mock o HTTP). Cada uno con ruta, estado y flechas como el resto. Suma al registro de cambios.
- `ai/conocimiento/04-plan-de-tareas.md`: fila de la T-14 («hecha» con la reserva anterior) y agrega la T-14b (esta corrección).
- `ai/conocimiento/00-proyecto.md`: en «Módulos», el bloque «Pendiente de aplicar en el código» sigue siendo cierto en parte: actualízalo con lo que haga hoy el código (el orden lo trae el servidor en `numero`; el backend siembra **4** módulos: Datos = 1, Licencias = 2, Delitos = 3, Contratos = 4, sin Auditoría). **Solo describe lo que veas en `lib/` y en el contrato; no cambies el orden decidido por el usuario** (Licencias, Datos, Delitos, Contratos, Auditoría).
- `ai/conocimiento/05-reglas-y-seguridad.md`: si las dependencias nuevas cambian lo que dice (por ejemplo, tokens ya en almacenamiento seguro), ajusta esa línea; si no, no lo toques.
- `ai/conocimiento/01-flujo-de-trabajo.md`: añade una línea: **no se hacen commits directos a `develop`** (la conexión `f1d4a69` se hizo así y rompió el CI). Si ya lo dice, no repitas.

## 5 · Archivo que falta ignorar (hallazgo extra)
`.gitignore` **no** excluye `android/app/google-services.json` ni `ios/Runner/GoogleService-Info.plist` (revísalo). Agrega ambas rutas con un comentario breve («configuración de Firebase: no se versiona») y confirma con `git check-ignore -v` que quedan ignoradas. Si alguno de los dos archivos ya está versionado, **avísalo como D# y no lo borres** (lo decide el usuario).

## Reglas
- Commits pequeños y sin prefijo, sin menciones a Claude; revisa con `git log -1 --format=%B` antes de subir. Sube la rama; **el usuario abre el Pull Request hacia `develop`**. No hagas merge.
- No agregues dependencias ni cambies versiones en `pubspec.yaml`. No toques `ESPECIFICACION…`/`GUIA…` salvo moverlos y el enlace.
- No cambies comportamiento, textos visibles ni contratos con el backend. No toques el repositorio del backend.
- Mientras la rama no pase `dart format`, `flutter analyze` y `flutter test`, no la des por terminada.

## Archivos permitidos
Cualquiera de `lib/` y `test/` **solo** para formato y las correcciones mínimas del punto 2; `.gitignore`; los dos documentos movidos; `ai/grafo.md`, `ai/conocimiento/{00,01,04,05}-*.md` y `ai/reporte.md`.

## Criterios de aceptación
- [ ] `dart format --output=none --set-exit-if-changed lib test` sale con 0; commit de formato aparte y solo de formato.
- [ ] `flutter analyze` sin avisos; `flutter test` verde con **más de 3350** pruebas (número exacto en el reporte); ninguna prueba debilitada ni borrada.
- [ ] Documentos movidos a `ai/conocimiento/10-…` y `11-…` con el enlace interno corregido; nada queda en la raíz salvo `README.md`.
- [ ] Grafo, plan, `00` y `01` actualizados con lo que dice el código; T-14 «hecha con reservas» y T-14b registrada.
- [ ] `google-services.json` y `GoogleService-Info.plist` ignorados (o D# si ya estaban versionados).
- [ ] Commits sin prefijo y sin menciones a Claude.

## Para el reporte
Resultado de cada comando (formato, análisis, pruebas con el número exacto, build si pudiste), archivos que cambió el formateador, lista de arreglos del punto 2 (uno por línea), dependencias nuevas con su versión, qué quedó sin arreglar y por qué, y dudas numeradas (D1, D2…). Marca como **pendiente de otras personas**: prueba de extremo a extremo con el backend, confirmación del CI del backend, `google-services.json` real y `API_BASE_URL` de producción.
