import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/servicios/servicio_enlaces.dart';
import '../../core/servicios/servicio_push.dart';
import '../../funciones/acceso/sesion.dart';
import '../../funciones/apelaciones/pantalla_buzon.dart';
import '../../funciones/inicio/estado_inicio.dart';
import '../../funciones/mapa/estado_mapa.dart';
import '../../funciones/perfil/estado_perfil.dart';
import '../../funciones/tienda/estado_tienda.dart';
import '../../funciones/vidas/pantalla_sin_vidas.dart';
import '../http/repositorio_ajustes_http.dart';
import '../http/repositorio_apelaciones_http.dart';
import '../http/repositorio_autenticacion_http.dart';
import '../http/repositorio_examen_http.dart';
import '../http/repositorio_perfil_http.dart';
import '../http/repositorio_progreso_http.dart';
import '../http/repositorio_respuestas_http.dart';
import '../http/repositorio_tarjetas_http.dart';
import '../http/repositorio_tienda_http.dart';
import '../http/repositorio_vidas_http.dart';
import '../local/ajustes_sqlite.dart';
import '../local/almacen_paquetes_offline.dart';
import '../local/base_local.dart';
import '../local/cola_respuestas_sqlite.dart';
import '../local/onboarding_sqlite.dart';
import '../mocks/ajustes_en_memoria.dart';
import '../mocks/cola_respuestas_en_memoria.dart';
import '../mocks/mock_apelaciones.dart';
import '../mocks/mock_autenticacion.dart';
import '../mocks/mock_examen.dart';
import '../mocks/mock_perfil.dart';
import '../mocks/mock_progreso.dart';
import '../mocks/mock_respuestas.dart';
import '../mocks/mock_tarjetas.dart';
import '../mocks/mock_tienda.dart';
import '../mocks/mock_vidas.dart';
import '../mocks/onboarding_en_memoria.dart';
import '../modelos/usuario.dart';
import '../red/almacen_tokens.dart';
import '../red/api_abogator.dart';
import '../red/cliente_api.dart';
import '../red/configuracion_api.dart';
import '../red/dtos_api.dart';
import '../sincronizacion/conexion_red.dart';
import '../sincronizacion/servicio_conexion.dart';
import 'cola_respuestas.dart';
import 'repositorio_ajustes.dart';
import 'repositorio_apelaciones.dart';
import 'repositorio_autenticacion.dart';
import 'repositorio_examen.dart';
import 'repositorio_onboarding.dart';
import 'repositorio_perfil.dart';
import 'repositorio_progreso.dart';
import 'repositorio_respuestas.dart';
import 'repositorio_tarjetas.dart';
import 'repositorio_tienda.dart';
import 'repositorio_vidas.dart';

// Único lugar donde se elige la implementación de cada repositorio.
// En `flutter test` o con `--dart-define=USAR_MOCKS=true` se usan mocks;
// en Android/iOS reales se conecta con la API FastAPI de 47 endpoints.

final bool _enPruebas = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

/// SQLite solo en Android e iOS: en web (sqflite no corre en el navegador)
/// y en `flutter test` se usa memoria.
final bool usarBaseLocal = !kIsWeb && !_enPruebas;

/// Activa los repositorios HTTP reales (Dio + mutex refresh + AES-256-GCM + FCM)
/// fuera de pruebas unitarias/widget salvo que se pase `--dart-define=USAR_MOCKS=true`.
final bool usarBackendReal = !ConfiguracionApi.usarMocksSolicitado && !_enPruebas;

/// Configuración del backend (`/v1` y versiones legales).
final configuracionApiProvider = Provider<ConfiguracionApi>(
  (ref) => ConfiguracionApi.desdeEntorno(),
);

/// Almacenamiento seguro de `access_token` y `refresh_token` (Keychain / Keystore).
final almacenTokensProvider = Provider<AlmacenTokens>(
  (ref) => usarBaseLocal ? AlmacenTokensSeguro() : AlmacenTokensEnMemoria(),
);

/// Paquetes cifrados de sprints offline (`paquetes_sprint` en SQLite).
final almacenPaquetesOfflineProvider = Provider<AlmacenPaquetesOffline>(
  (ref) => usarBaseLocal
      ? AlmacenPaquetesSqlite(ref.watch(baseLocalProvider))
      : AlmacenPaquetesEnMemoria(),
);

/// Cliente Dio con interceptor de rotación single-flight de refresh token.
final clienteApiProvider = Provider<ClienteApi>((ref) {
  final cliente = ClienteApi(
    configuracion: ref.watch(configuracionApiProvider),
    almacen: ref.watch(almacenTokensProvider),
    onSesionRevocada: () async {
      await ref.read(almacenPaquetesOfflineProvider).limpiarTodo();
      if (ref.mounted) {
        ref.read(sesionProvider.notifier).cerrar();
      }
    },
  );
  ref.onDispose(cliente.cerrar);
  return cliente;
});

/// Servicio tipado con el contrato exacto de los 47 endpoints del backend.
final apiAbogatorProvider = Provider<ApiAbogator>(
  (ref) => ApiAbogator(ref.watch(clienteApiProvider)),
);

/// Firebase Push (`POST /v1/me/dispositivos` + `onTokenRefresh`).
final servicioPushProvider = Provider<ServicioPush>((ref) {
  if (!usarBackendReal) return const ServicioPushNoOp();
  final servicio = ServicioPushFirebase(api: ref.watch(apiAbogatorProvider));
  ref.onDispose(() => unawaited(servicio.cerrar()));
  return servicio;
});

/// Deep links (`abogator://restablecer?token=...` y `abogator://buzon/<id>`).
final servicioEnlacesProvider = Provider<ServicioEnlaces>((ref) {
  final servicio = ServicioEnlaces();
  ref.onDispose(() => unawaited(servicio.cerrar()));
  return servicio;
});

final repositorioAutenticacionProvider = Provider<RepositorioAutenticacion>((ref) {
  if (!usarBackendReal) return MockAutenticacion();
  return RepositorioAutenticacionHttp(
    api: ref.watch(apiAbogatorProvider),
    almacenTokens: ref.watch(almacenTokensProvider),
    configuracion: ref.watch(configuracionApiProvider),
    almacenPaquetes: ref.watch(almacenPaquetesOfflineProvider),
  );
});

final repositorioProgresoProvider = Provider<RepositorioProgreso>((ref) {
  if (!usarBackendReal) return MockProgreso();
  return RepositorioProgresoHttp(ref.watch(apiAbogatorProvider));
});

final repositorioTarjetasProvider = Provider<RepositorioTarjetas>((ref) {
  if (!usarBackendReal) return MockTarjetas();
  return RepositorioTarjetasHttp(
    api: ref.watch(apiAbogatorProvider),
    almacenPaquetes: ref.watch(almacenPaquetesOfflineProvider),
    enLinea: () => ref.read(servicioConexionProvider).estado == EstadoConexion.enLinea,
  );
});

final repositorioVidasProvider = Provider<RepositorioVidas>((ref) {
  if (!usarBackendReal) return MockVidas();
  return RepositorioVidasHttp(ref.watch(apiAbogatorProvider));
});

final repositorioApelacionesProvider = Provider<RepositorioApelaciones>((ref) {
  if (!usarBackendReal) return MockApelaciones();
  final tarjetas = ref.watch(repositorioTarjetasProvider);
  return RepositorioApelacionesHttp(
    api: ref.watch(apiAbogatorProvider),
    tarjetasCache: tarjetas is RepositorioTarjetasHttp ? tarjetas : null,
  );
});

final repositorioTiendaProvider = Provider<RepositorioTienda>((ref) {
  if (!usarBackendReal) return MockTienda();
  return RepositorioTiendaHttp(ref.watch(apiAbogatorProvider));
});

/// Examen Final: siempre en línea contra el servidor en modo real.
final repositorioExamenProvider = Provider<RepositorioExamen>((ref) {
  if (!usarBackendReal) {
    return MockExamen(
      vidas: ref.watch(repositorioVidasProvider),
      progreso: ref.watch(repositorioProgresoProvider),
      autenticacion: ref.watch(repositorioAutenticacionProvider),
      enLinea: () => ref.read(servicioConexionProvider).estado == EstadoConexion.enLinea,
    );
  }
  final progreso = ref.watch(repositorioProgresoProvider);
  return RepositorioExamenHttp(
    api: ref.watch(apiAbogatorProvider),
    progreso: progreso is RepositorioProgresoHttp
        ? progreso
        : RepositorioProgresoHttp(ref.watch(apiAbogatorProvider)),
    enLinea: () => ref.read(servicioConexionProvider).estado == EstadoConexion.enLinea,
  );
});

final repositorioPerfilProvider = Provider<RepositorioPerfil>((ref) {
  if (!usarBackendReal) {
    return MockPerfil(
      autenticacion: ref.watch(repositorioAutenticacionProvider),
      examen: ref.watch(repositorioExamenProvider),
    );
  }
  return RepositorioPerfilHttp(ref.watch(apiAbogatorProvider));
});

/// Lado del servidor de las respuestas del juego (`POST /v1/sync/respuestas`).
final repositorioRespuestasProvider = Provider<RepositorioRespuestas>((ref) {
  if (!usarBackendReal) return MockRespuestas();
  return RepositorioRespuestasHttp(
    api: ref.watch(apiAbogatorProvider),
    almacenPaquetes: ref.watch(almacenPaquetesOfflineProvider),
    onSincronizado: (res) {
      if (!ref.mounted) return;
      final usuarioActual = ref.read(sesionProvider);
      if (usuarioActual != null) {
        ref
            .read(sesionProvider.notifier)
            .iniciar(
              Usuario(
                id: usuarioActual.id,
                nombre: usuarioActual.nombre,
                correo: usuarioActual.correo,
                perfil: usuarioActual.perfil,
                nivel: res.jugador.nivel,
                xp: res.jugador.xp,
                racha: res.jugador.rachaActual,
              ),
            );
      }
      ref
        ..invalidate(datosInicioProvider)
        ..invalidate(datosModuloProvider)
        ..invalidate(vidasActualesProvider)
        ..invalidate(datosTiendaProvider)
        ..invalidate(datosPerfilProvider)
        ..invalidate(apelacionesPendientesProvider)
        ..invalidate(datosBuzonProvider)
        ..invalidate(retoDiarioProvider);
    },
  );
});

/// Reto diario en la zona horaria del jugador (`GET /v1/retos/hoy`).
final retoDiarioProvider = FutureProvider.autoDispose<RetoDiarioDto?>((ref) async {
  if (!usarBackendReal || ref.watch(sesionProvider) == null) return null;
  return ref.watch(apiAbogatorProvider).obtenerRetoHoy();
});

/// Base SQLite del dispositivo (se abre en la primera operación).
final baseLocalProvider = Provider<BaseLocal>((ref) {
  final base = BaseLocal();
  ref.onDispose(base.cerrar);
  return base;
});

/// Estado "onboarding visto": SQLite en el dispositivo, memoria en web y
/// en pruebas.
final repositorioOnboardingProvider = Provider<RepositorioOnboarding>(
  (ref) => usarBaseLocal ? OnboardingSqlite(ref.watch(baseLocalProvider)) : OnboardingEnMemoria(),
);

/// Ajustes de accesibilidad: SQLite local + sincronización `GET/PUT /v1/me/preferencias`.
final repositorioAjustesProvider = Provider<RepositorioAjustes>((ref) {
  final local = usarBaseLocal ? AjustesSqlite(ref.watch(baseLocalProvider)) : AjustesEnMemoria();
  if (!usarBackendReal) return local;
  return RepositorioAjustesHttp(
    local: local,
    api: ref.watch(apiAbogatorProvider),
    tieneSesion: () => ref.read(sesionProvider) != null,
  );
});

/// Cola local de respuestas: SQLite en el dispositivo, memoria en web y
/// en pruebas.
final repositorioColaRespuestasProvider = Provider<ColaRespuestas>(
  (ref) => usarBaseLocal
      ? ColaRespuestasSqlite(ref.watch(baseLocalProvider))
      : ColaRespuestasEnMemoria(),
);

/// Conexión real con `connectivity_plus` en móvil; simulada en pruebas y modo mock.
final servicioConexionProvider = Provider<ServicioConexion>((ref) {
  if (usarBackendReal) {
    final red = ConexionRed();
    ref.onDispose(() => unawaited(red.cerrar()));
    return red;
  }
  final conexion = ConexionSimulada();
  ref.onDispose(conexion.cerrar);
  return conexion;
});
