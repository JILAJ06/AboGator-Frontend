import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

import '../../datos/http/mapeadores_api.dart';
import '../../datos/http/repositorio_ajustes_http.dart';
import '../../datos/red/api_abogator.dart';
import '../../datos/red/dtos_api.dart';
import '../../datos/repositorios/proveedores_repositorios.dart';
import '../../datos/sincronizacion/estado_sincronizacion.dart';
import '../ajustes/estado_ajustes.dart';
import '../notificaciones/estado_notificaciones.dart';
import 'sesion.dart';

/// Detecta la zona horaria IANA del dispositivo (p. ej. `America/Mexico_City`)
/// y la sincroniza en el backend con `PATCH /v1/me` solo si difiere de la guardada.
Future<UsuarioApiDto> sincronizarZonaHoraria(
  ApiAbogator api, {
  UsuarioApiDto? usuarioActual,
  Future<String?> Function()? obtenerZonaLocal,
}) async {
  final me = usuarioActual ?? await api.obtenerMe();
  String? zonaLocal;
  try {
    zonaLocal = obtenerZonaLocal != null
        ? await obtenerZonaLocal()
        : (await FlutterTimezone.getLocalTimezone()).identifier;
  } on Object {
    return me;
  }

  final limpia = zonaLocal?.trim() ?? '';
  final esIanaValida =
      limpia.isNotEmpty && limpia.length <= 60 && (limpia.contains('/') || limpia == 'UTC');
  if (!esIanaValida || limpia == me.zonaHoraria) return me;

  try {
    return await api.actualizarMe(zonaHoraria: limpia);
  } on Object {
    return me;
  }
}

/// Ejecuta el bootstrap post-autenticación completo del Paso 4 de
/// `GUIA_FINAL_CONEXION_FLUTTER.md` en paralelo:
/// 1. `GET /v1/me` + sincronización de zona horaria IANA vía `PATCH /v1/me`.
/// 2. `GET /v1/me/preferencias` → actualiza tema oscuro, escala, accesibilidad y notificaciones.
/// 3. `GET /v1/me/estado`, `GET /v1/me/inventario`, `GET /v1/modulos`, `GET /v1/retos/hoy`
///    y `GET /v1/apelaciones`.
/// 4. Registro de token FCM (`POST /v1/me/dispositivos` + `onTokenRefresh`).
/// 5. Sincronización de respuestas offline pendientes (`POST /v1/sync/respuestas`).
Future<void> inicializarSesionAutenticada(
  Ref ref, {
  void Function(String ruta)? alAbrirRuta,
}) async {
  if (!usarBackendReal) return;

  final api = ref.read(apiAbogatorProvider);
  final repoAjustes = ref.read(repositorioAjustesProvider);

  Future<void> seguro(Future<void> Function() fn) async {
    try {
      await fn();
    } on Object {
      // Cada llamada del bootstrap es resiliente para no bloquear la sesión.
    }
  }

  final tareas = <Future<void>>[
    seguro(() async {
      final meActualizado = await sincronizarZonaHoraria(api);
      if (!ref.mounted) return;
      ref.read(sesionProvider.notifier).iniciar(MapeadoresApi.usuarioDesdeDto(meActualizado));
    }),
    if (repoAjustes is RepositorioAjustesHttp)
      seguro(() async {
        final sinc = await repoAjustes.sincronizarDesdeServidor();
        if (!ref.mounted) return;
        ref.read(ajustesProvider.notifier).cargados(sinc.ajustes);
        ref.invalidate(ajustesNotificacionesProvider);
      }),
    seguro(api.obtenerEstado),
    seguro(api.obtenerInventario),
    seguro(api.obtenerModulos),
    seguro(api.obtenerRetoHoy),
    seguro(api.obtenerApelaciones),
    seguro(() => ref.read(servicioPushProvider).inicializarTrasLogin(alAbrirRuta: alAbrirRuta)),
    seguro(() => ref.read(respuestasPendientesProvider.notifier).sincronizar()),
  ];

  await Future.wait(tareas);
}
