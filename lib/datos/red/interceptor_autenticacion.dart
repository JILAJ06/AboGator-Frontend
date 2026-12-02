import 'dart:async';

import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

import 'almacen_tokens.dart';

/// Interceptor `Dio` con mutex single-flight para rotación de refresh tokens.
///
/// Implementa exactamente la Sección 7.1 de `GUIA_INTEGRACION_FRONTEND.md`:
/// - Inyecta `X-Request-ID` (`fl_<8 hex>`) en cada petición.
/// - Adjunta `Authorization: Bearer <access_token>` salvo `extra['auth'] == false`.
/// - Ante `401 TOKEN_EXPIRADO`, coordina una ÚNICA llamada a `POST /auth/renovar`
///   usando [refreshDio] (instancia separada sin este interceptor) y un
///   [Completer] compartido para evitar la detección de reutilización del backend.
/// - Si el refresh falla o no hay token, limpia credenciales e invoca [onSesionRevocada].
class InterceptorAutenticacion extends QueuedInterceptor {
  InterceptorAutenticacion({
    required this.dio,
    required this.refreshDio,
    required this.almacen,
    required this.onSesionRevocada,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final Dio dio;
  final Dio refreshDio;
  final AlmacenTokens almacen;
  final Future<void> Function() onSesionRevocada;
  final Uuid _uuid;

  Completer<String?>? _refreshCompleter;

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    options.headers['X-Request-ID'] ??= 'fl_${_uuid.v4().substring(0, 8)}';
    if (options.extra['auth'] != false) {
      final token = await almacen.leerAccessToken();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final data = err.response?.data;
    final codigo = data is Map<String, dynamic> && data['error'] is Map<String, dynamic>
        ? (data['error'] as Map<String, dynamic>)['codigo'] as String?
        : null;

    final requiereAuth = err.requestOptions.extra['auth'] != false;
    final yaReintentada = err.requestOptions.extra['retried'] == true;

    if (requiereAuth &&
        err.response?.statusCode == 401 &&
        codigo == 'TOKEN_EXPIRADO' &&
        !yaReintentada) {
      final nuevoToken = await _renovarUnaVez(
        tokenFallido: _extraerBearer(err.requestOptions.headers['Authorization']),
      );
      if (nuevoToken != null) {
        final req = err.requestOptions;
        req.headers['Authorization'] = 'Bearer $nuevoToken';
        req.extra['retried'] = true;
        try {
          final resp = await dio.fetch<dynamic>(req);
          return handler.resolve(resp);
        } on DioException catch (e) {
          return handler.next(e);
        }
      }
    }

    if (requiereAuth && err.response?.statusCode == 401 && codigo == 'NO_AUTENTICADO') {
      await almacen.limpiar();
      await onSesionRevocada();
    }

    handler.next(err);
  }

  String? _extraerBearer(Object? header) {
    if (header is! String) return null;
    const prefijo = 'Bearer ';
    if (!header.startsWith(prefijo)) return null;
    return header.substring(prefijo.length);
  }

  Future<String?> _renovarUnaVez({String? tokenFallido}) async {
    // Si otra petición ya rotó el token antes de que esta entrara a la cola de
    // QueuedInterceptor, reutilizamos directamente el access token vigente sin
    // re-enviar el refresh token anterior.
    final actual = await almacen.leerAccessToken();
    if (actual != null && actual.isNotEmpty && tokenFallido != null && actual != tokenFallido) {
      return actual;
    }

    if (_refreshCompleter != null) return _refreshCompleter!.future;
    final completer = Completer<String?>();
    _refreshCompleter = completer;
    try {
      final refresh = await almacen.leerRefreshToken();
      if (refresh == null || refresh.isEmpty) {
        await almacen.limpiar();
        await onSesionRevocada();
        completer.complete(null);
        return null;
      }

      final res = await refreshDio.post<Map<String, dynamic>>(
        '/auth/renovar',
        data: <String, dynamic>{'refresh_token': refresh},
        options: Options(
          headers: <String, dynamic>{'X-Request-ID': 'fl_${_uuid.v4().substring(0, 8)}'},
        ),
      );
      final cuerpo = res.data;
      final newAccess = cuerpo?['access_token'] as String?;
      final newRefresh = cuerpo?['refresh_token'] as String?;
      if (newAccess == null || newRefresh == null) {
        throw StateError('Respuesta inválida de /auth/renovar');
      }

      await almacen.guardarTokens(ParTokens(accessToken: newAccess, refreshToken: newRefresh));
      completer.complete(newAccess);
      return newAccess;
    } on DioException catch (e) {
      // Solo revocamos la sesión local si el servidor rechazó el refresh token
      // (401/400/403). Ante una caída transitoria de red o 5xx conservamos los
      // tokens para no expulsar al jugador en modo offline.
      final status = e.response?.statusCode;
      if (status == 400 || status == 401 || status == 403) {
        await almacen.limpiar();
        await onSesionRevocada();
      }
      if (!completer.isCompleted) completer.complete(null);
      return null;
    } on Object {
      await almacen.limpiar();
      await onSesionRevocada();
      if (!completer.isCompleted) completer.complete(null);
      return null;
    } finally {
      _refreshCompleter = null;
    }
  }
}
