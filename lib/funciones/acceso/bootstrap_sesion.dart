import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../datos/http/repositorio_ajustes_http.dart';
import '../../datos/repositorios/proveedores_repositorios.dart';
import '../../datos/sincronizacion/estado_sincronizacion.dart';
import '../ajustes/estado_ajustes.dart';
import '../notificaciones/estado_notificaciones.dart';

/// Ejecuta el bootstrap post-autenticación recomendado en la Sección 5.1 y 7.3
/// de `GUIA_INTEGRACION_FRONTEND.md`:
/// 1. Sincroniza `GET /v1/me/preferencias` hacia los ajustes locales y la UI.
/// 2. Solicita permiso push y registra el token FCM vía `POST /v1/me/dispositivos`
///    con suscripción a `onTokenRefresh`.
/// 3. Dispara sincronización pendiente de respuestas offline (`POST /v1/sync/respuestas`).
/// 4. Dispara asignación lazy del reto diario (`GET /v1/retos/hoy`).
Future<void> inicializarSesionAutenticada(
  Ref ref, {
  void Function(String ruta)? alAbrirRuta,
}) async {
  if (!usarBackendReal) return;

  final repoAjustes = ref.read(repositorioAjustesProvider);
  final tareas = <Future<void>>[];

  if (repoAjustes is RepositorioAjustesHttp) {
    tareas.add(() async {
      final sinc = await repoAjustes.sincronizarDesdeServidor();
      if (!ref.mounted) return;
      ref.read(ajustesProvider.notifier).cargados(sinc.ajustes);
      ref.invalidate(ajustesNotificacionesProvider);
    }());
  }

  tareas.add(
    ref.read(servicioPushProvider).inicializarTrasLogin(alAbrirRuta: alAbrirRuta),
  );
  tareas.add(ref.read(respuestasPendientesProvider.notifier).sincronizar());
  tareas.add(() async {
    try {
      await ref.read(apiAbogatorProvider).obtenerRetoHoy();
    } on Object {
      // No bloquea el acceso si el reto falla por red.
    }
  }());

  await Future.wait(tareas);
}
