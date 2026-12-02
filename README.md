<p align="center">
  <img src="assets/imagenes/logos/horizontal/logo_horizontal_color.png" alt="AboGator" width="420">
</p>

<h1 align="center">AboGator · Frontend</h1>

<p align="center">
  Aprende Derecho Informático deslizando tarjetas.<br>
  App móvil y de tablet hecha con Flutter para estudiantes y desarrolladores de TI.
</p>

<p align="center">
  <a href="https://github.com/JILAJ06/abogator-frontend/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/JILAJ06/abogator-frontend/actions/workflows/ci.yml/badge.svg"></a>
  <img alt="Flutter 3.50" src="https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white">
  <img alt="Android 6+" src="https://img.shields.io/badge/Android-6.0%2B-3DDC84?logo=android&logoColor=white">
  <img alt="iOS 15+" src="https://img.shields.io/badge/iOS-15%2B-000000?logo=apple&logoColor=white">
</p>

---

## ¿Qué es AboGator?

AboGator enseña a quien programa a **no meterse en problemas legales**. En cada tarjeta lees un caso breve de una startup ficticia (licencias de código, protección de datos, delitos informáticos, contratos digitales) y decides si lo descrito es **legal**, **ilegal**, **legal con condiciones** o si hay que **escalarlo al área jurídica**.

Sarko, un cocodrilo vestido de juez, te acompaña, reacciona a tus respuestas y te explica por qué acertaste o te equivocaste. Hay vidas, sprints, monedas, comodines, apelaciones y un examen final para mantener el ritmo de un juego móvil.

> Este repositorio contiene **solo el frontend**. El backend y la base de datos están en [Arius-net/Abogator-Backend](https://github.com/Arius-net/Abogator-Backend).

## Así se ve

Las imágenes corresponden al diseño de Figma (390 × 844) que se implementó en la app; los nombres y los casos que aparecen son contenido de ejemplo.

**1. Bienvenida y acceso:** pantalla de inicio, recorrido de cuatro pasos, inicio de sesión y registro con los dos consentimientos por separado.

![Bienvenida y acceso](docs/capturas/1-acceso.png)

**2. Jugar un sprint:** inicio con tu racha, monedas y vidas, mapa de sprints, introducción del caso, la tarjeta con los cuatro veredictos y la explicación de Sarko tras responder.

![Jugar un sprint](docs/capturas/2-jugar.png)

**3. Tipos de tarjeta:** evidencia que se inspecciona y se subraya, justificación del veredicto, comodín Lupa de Auditor, respuesta incorrecta y fin del sprint.

![Tipos de tarjeta](docs/capturas/3-tarjetas.png)

**4. Vidas, apelaciones y progreso:** sin vidas, Buzón de Apelaciones, Tienda, perfil con insignias y ajustes de accesibilidad.

![Vidas, apelaciones y progreso](docs/capturas/4-progreso.png)

**5. Examen final y extras:** crisis de 72 horas contra la Inspectora Vega, decisión con temporizador, certificado, modo oscuro y modo sin conexión.

![Examen final y extras](docs/capturas/5-examen-y-extras.png)

## Cómo se juega

| Acción | Resultado |
|---|---|
| Deslizar → | **Legal** |
| Deslizar ← | **Ilegal** |
| Deslizar ↑ | **Legal con condiciones** |
| Deslizar ↓ | **Escalar al área jurídica** |

Cada dirección tiene su botón equivalente, así que se puede jugar sin deslizar.

- **Indicadores de la Startup:** Presupuesto, Reputación, Velocidad y Riesgo legal. Si el riesgo llega al 100 % o el presupuesto se agota, la Startup quiebra.
- **Vidas:** máximo 5; cada error resta una y se recupera una cada 2 horas. El tiempo lo controla el servidor.
- **Tarjetas:** normales, con evidencia (código o cláusula que se subraya) y de justificación (acertar el porqué da recompensa doble).
- **Comodines:** Lupa de Auditor, Abogado Senior y Amparo, que se compran en la Tienda. No se pueden usar en el examen.
- **Apelaciones:** las tarjetas falladas vuelven a los 3 y 7 días; ganarlas devuelve una vida.
- **Examen final:** 10 decisiones de 15 segundos frente a la Inspectora Vega. Al aprobar se obtiene un certificado del módulo.
- **Módulos:** Protección de Datos, Licencias y Propiedad Intelectual, Delitos Informáticos y Contratos Digitales.

## Características técnicas

- **Offline-first:** las respuestas se guardan en SQLite y se sincronizan al volver la conexión, con un UUID por respuesta para que reenviarlas no duplique puntos.
- **Contenido sin conexión:** los paquetes de tarjetas se descargan cifrados con AES-GCM.
- **Sesión segura:** tokens guardados en el almacenamiento seguro del sistema (Keychain / Keystore) y renovación automática de la sesión.
- **Notificaciones:** push con Firebase Cloud Messaging y recordatorios locales de racha.
- **Enlaces profundos:** el correo de recuperación de contraseña abre la app.
- **Accesibilidad (WCAG 2.1 AA):** lector de pantalla, botones como alternativa al deslizamiento, tamaño de texto dinámico, modo oscuro, reducir animaciones, tiempo extendido en el examen y navegación por teclado.
- **Móvil y tablet:** diseños adaptados a ambos tamaños.

## Tecnologías

| Área | Herramienta |
|---|---|
| Framework | Flutter 3.50 (Dart 3.14) |
| Estado | Riverpod |
| Navegación | go_router |
| Red | dio |
| Datos locales | sqflite, flutter_secure_storage |
| Criptografía | cryptography (AES-GCM) |
| Notificaciones | firebase_messaging, flutter_local_notifications |
| Tipografías | Fredoka, Inter y JetBrains Mono |

## Requisitos

- [Flutter](https://docs.flutter.dev/get-started/install) 3.50.0
- Android Studio con SDK de Android y un emulador o teléfono con Android 6.0 o superior
- Para iOS: macOS con Xcode y CocoaPods (versión mínima iOS 15)

## Cómo ejecutarla

```bash
git clone https://github.com/JILAJ06/abogator-frontend.git
cd abogator-frontend
flutter pub get
```

Elige una de las tres formas de correrla:

```bash
# 1. Contra el backend de producción (por defecto, no requiere configuración)
flutter run

# 2. Sin backend, con datos simulados
flutter run --dart-define=USAR_MOCKS=true

# 3. Contra un backend local en el emulador de Android
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/v1
```

Variables que se pueden definir con `--dart-define`:

| Variable | Valor por defecto | Para qué sirve |
|---|---|---|
| `API_BASE_URL` | `https://abogator-api-production.up.railway.app/v1` | URL base de la API |
| `USAR_MOCKS` | `false` | Usar datos simulados en lugar del servidor |
| `VERSION_AVISO_PRIVACIDAD` | `v0-prueba` | Versión del Aviso de Privacidad que se acepta al registrarse |
| `VERSION_TERMINOS` | `v0-prueba` | Versión de los Términos de uso |

> Las dos versiones deben coincidir con las que espera el backend; si no, el registro responde `400`.

### Notificaciones push

El archivo `google-services.json` (Android) y `GoogleService-Info.plist` (iOS) **no se versionan**. Pídelos al equipo y colócalos en `android/app/` y `ios/Runner/`.

### Compilar para instalar

```bash
flutter build apk --release
```

## Calidad y pruebas

```bash
dart format lib test        # formato
flutter analyze             # análisis estático
flutter test                # más de 3 300 pruebas
```

El flujo de GitHub Actions (`.github/workflows/ci.yml`) repite estos tres pasos en cada push y Pull Request hacia `develop`. Para que pase, el código debe estar formateado, sin avisos de análisis y con todas las pruebas en verde.

## Estructura

```text
lib/
├── app/            enrutador y rutas
├── componentes/    piezas visuales reutilizables
├── core/           tema, textos, servicios y utilidades
├── datos/          modelos, repositorios (mock y HTTP), red, SQLite y sincronización
└── funciones/      una carpeta por pantalla o flujo:
                    acceso, bienvenida, inicio, mapa, juego, jefe,
                    apelaciones, tienda, vidas, perfil, ajustes,
                    notificaciones y legal
assets/             fuentes, logos y Sarko
test/               pruebas automatizadas
ai/conocimiento/    documentación de trabajo del proyecto
```

## Flujo de trabajo del equipo

- `main`: versión estable. `develop`: integración.
- Cada tarea tiene su rama `NN-nombre-de-la-tarea` (o `fix/NN-nombre`), creada desde `develop`.
- Los cambios entran con Pull Request hacia `develop` y *merge commit*, con el CI en verde.
- Los mensajes de commit son una frase en español que dice qué se hizo.

## Documentación

Toda la documentación de trabajo está en [`ai/conocimiento/`](ai/conocimiento/): reglas del juego, diseño y tokens, pantallas, componentes, accesibilidad, seguridad y la especificación de la API.

## Equipo

Proyecto final de Ética y Legislación en TI, Ingeniería en Tecnologías de la Información e Innovación Digital, Universidad Politécnica de Chiapas.

- Alexander Jesús Jiménez León
- Sayd Alexandro Quevedo Flores
- José Juan Ramos Cabrera
