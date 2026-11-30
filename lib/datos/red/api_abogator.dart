import 'package:dio/dio.dart';

import 'cliente_api.dart';
import 'dtos_api.dart';

/// Contrato HTTP completo de los **47 endpoints** del backend AboGator (`/v1`).
///
/// Cada método respeta estrictamente:
/// - `extra="forbid"` (nunca envía campos desconocidos ni `null` innecesarios)
/// - `extra: {'auth': false}` en rutas públicas
/// - traducción de errores a [ExcepcionApi] vía [ClienteApi.ejecutar]
class ApiAbogator {
  const ApiAbogator(this._cliente);

  final ClienteApi _cliente;

  Dio get _dio => _cliente.dio;

  static final Options _publica = Options(extra: const <String, dynamic>{'auth': false});

  // -------------------------------------------------------------------------
  // 6.1 Infraestructura (1)
  // -------------------------------------------------------------------------

  /// 1. `GET /v1/salud`
  Future<SaludDto> salud() => _cliente.ejecutar(() async {
    final res = await _dio.get<Map<String, dynamic>>('/salud', options: _publica);
    return SaludDto.fromJson(res.data!);
  });

  // -------------------------------------------------------------------------
  // 6.2 Autenticación `/v1/auth` (6)
  // -------------------------------------------------------------------------

  /// 2. `POST /v1/auth/registro`
  Future<TokensDto> registrar({
    required String nombre,
    required String correo,
    required String contrasena,
    required String perfil,
    required List<ConsentimientoInputDto> consentimientos,
  }) => _cliente.ejecutar(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/auth/registro',
      data: <String, dynamic>{
        'nombre': nombre,
        'correo': correo,
        'contrasena': contrasena,
        'perfil': perfil,
        'consentimientos': [for (final c in consentimientos) c.toJson()],
      },
      options: _publica,
    );
    return TokensDto.fromJson(res.data!);
  });

  /// 3. `POST /v1/auth/login`
  Future<TokensDto> login({
    required String correo,
    required String contrasena,
    String? dispositivo,
  }) => _cliente.ejecutar(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/auth/login',
      data: <String, dynamic>{
        'correo': correo,
        'contrasena': contrasena,
        if (dispositivo != null && dispositivo.isNotEmpty) 'dispositivo': dispositivo,
      },
      options: _publica,
    );
    return TokensDto.fromJson(res.data!);
  });

  /// 4. `POST /v1/auth/renovar`
  Future<TokensDto> renovar(String refreshToken) => _cliente.ejecutar(() async {
    final res = await _cliente.refreshDio.post<Map<String, dynamic>>(
      '/auth/renovar',
      data: <String, dynamic>{'refresh_token': refreshToken},
    );
    return TokensDto.fromJson(res.data!);
  });

  /// 5. `POST /v1/auth/logout`
  Future<MensajeDto> logout(String refreshToken) => _cliente.ejecutar(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/auth/logout',
      data: <String, dynamic>{'refresh_token': refreshToken},
      options: _publica,
    );
    return MensajeDto.fromJson(res.data!);
  });

  /// 6. `POST /v1/auth/recuperar`
  Future<MensajeDto> recuperar(String correo) => _cliente.ejecutar(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/auth/recuperar',
      data: <String, dynamic>{'correo': correo},
      options: _publica,
    );
    return MensajeDto.fromJson(res.data!);
  });

  /// 7. `POST /v1/auth/restablecer`
  Future<MensajeDto> restablecer({
    required String token,
    required String nuevaContrasena,
  }) => _cliente.ejecutar(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/auth/restablecer',
      data: <String, dynamic>{
        'token': token,
        'nueva_contrasena': nuevaContrasena,
      },
      options: _publica,
    );
    return MensajeDto.fromJson(res.data!);
  });

  // -------------------------------------------------------------------------
  // 6.3 Cuenta, Perfil, Economía y Reto Diario `/v1/me` y `/v1/retos` (14)
  // -------------------------------------------------------------------------

  /// 8. `GET /v1/me`
  Future<UsuarioApiDto> obtenerMe() => _cliente.ejecutar(() async {
    final res = await _dio.get<Map<String, dynamic>>('/me');
    return UsuarioApiDto.fromJson(res.data!);
  });

  /// 9. `PATCH /v1/me`
  Future<UsuarioApiDto> actualizarMe({
    String? nombre,
    String? perfil,
    String? zonaHoraria,
  }) => _cliente.ejecutar(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      '/me',
      data: <String, dynamic>{
        if (nombre != null) 'nombre': nombre,
        if (perfil != null) 'perfil': perfil,
        if (zonaHoraria != null) 'zona_horaria': zonaHoraria,
      },
    );
    return UsuarioApiDto.fromJson(res.data!);
  });

  /// 10. `DELETE /v1/me`
  Future<void> eliminarMe() => _cliente.ejecutar(() async {
    await _dio.delete<void>('/me');
  });

  /// 11. `GET /v1/me/estado`
  Future<EstadoJugadorDto> obtenerEstado() => _cliente.ejecutar(() async {
    final res = await _dio.get<Map<String, dynamic>>('/me/estado');
    return EstadoJugadorDto.fromJson(res.data!);
  });

  /// 12a. `GET /v1/me/preferencias`
  Future<PreferenciasApiDto> obtenerPreferencias() => _cliente.ejecutar(() async {
    final res = await _dio.get<Map<String, dynamic>>('/me/preferencias');
    return PreferenciasApiDto.fromJson(res.data!);
  });

  /// 12b. `PUT /v1/me/preferencias` (siempre objeto completo)
  Future<PreferenciasApiDto> guardarPreferencias(PreferenciasApiDto preferencias) =>
      _cliente.ejecutar(() async {
        final res = await _dio.put<Map<String, dynamic>>(
          '/me/preferencias',
          data: preferencias.toJson(),
        );
        return PreferenciasApiDto.fromJson(res.data!);
      });

  /// 13. `POST /v1/me/dispositivos`
  Future<DispositivoApiDto> registrarDispositivo({
    required String plataforma,
    required String token,
  }) => _cliente.ejecutar(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/me/dispositivos',
      data: <String, dynamic>{'plataforma': plataforma, 'token': token},
    );
    return DispositivoApiDto.fromJson(res.data!);
  });

  /// 14. `GET /v1/me/datos`
  Future<DatosPersonalesDto> exportarDatosPersonales() => _cliente.ejecutar(() async {
    final res = await _dio.get<Map<String, dynamic>>('/me/datos');
    return DatosPersonalesDto.fromJson(res.data!);
  });

  /// 15. `GET /v1/me/inventario`
  Future<InventarioApiDto> obtenerInventario() => _cliente.ejecutar(() async {
    final res = await _dio.get<Map<String, dynamic>>('/me/inventario');
    return InventarioApiDto.fromJson(res.data!);
  });

  /// 16. `GET /v1/me/movimientos`
  Future<MovimientosPaginadosDto> obtenerMovimientos({
    int pagina = 1,
    int porPagina = 20,
  }) => _cliente.ejecutar(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/me/movimientos',
      queryParameters: <String, dynamic>{
        'pagina': pagina,
        'por_pagina': porPagina.clamp(1, 100),
      },
    );
    return MovimientosPaginadosDto.fromJson(res.data!);
  });

  /// 17. `GET /v1/me/perfil`
  Future<PerfilApiDto> obtenerPerfil() => _cliente.ejecutar(() async {
    final res = await _dio.get<Map<String, dynamic>>('/me/perfil');
    return PerfilApiDto.fromJson(res.data!);
  });

  /// 18. `GET /v1/me/insignias`
  Future<List<InsigniaApiDto>> obtenerInsignias() => _cliente.ejecutar(() async {
    final res = await _dio.get<List<dynamic>>('/me/insignias');
    return [
      for (final item in res.data ?? const <dynamic>[])
        InsigniaApiDto.fromJson(item as Map<String, dynamic>),
    ];
  });

  /// 19. `GET /v1/me/certificados`
  Future<List<CertificadoApiDto>> obtenerCertificados() => _cliente.ejecutar(() async {
    final res = await _dio.get<List<dynamic>>('/me/certificados');
    return [
      for (final item in res.data ?? const <dynamic>[])
        CertificadoApiDto.fromJson(item as Map<String, dynamic>),
    ];
  });

  /// 20. `GET /v1/retos/hoy`
  Future<RetoDiarioDto> obtenerRetoHoy() => _cliente.ejecutar(() async {
    final res = await _dio.get<Map<String, dynamic>>('/retos/hoy');
    return RetoDiarioDto.fromJson(res.data!);
  });

  // -------------------------------------------------------------------------
  // 6.4 Contenido y Progreso (3)
  // -------------------------------------------------------------------------

  /// 21. `GET /v1/modulos`
  Future<List<ModuloProgresoDto>> obtenerModulos() => _cliente.ejecutar(() async {
    final res = await _dio.get<List<dynamic>>('/modulos');
    return [
      for (final item in res.data ?? const <dynamic>[])
        ModuloProgresoDto.fromJson(item as Map<String, dynamic>),
    ];
  });

  /// 22. `GET /v1/modulos/{id}/sprints`
  Future<List<SprintApiDto>> obtenerSprintsModulo(int moduloId) => _cliente.ejecutar(() async {
    final res = await _dio.get<List<dynamic>>('/modulos/$moduloId/sprints');
    return [
      for (final item in res.data ?? const <dynamic>[])
        SprintApiDto.fromJson(item as Map<String, dynamic>),
    ];
  });

  /// 23. `GET /v1/sprints/{id}`
  Future<SprintIntroApiDto> obtenerDetalleSprint(int sprintId) => _cliente.ejecutar(() async {
    final res = await _dio.get<Map<String, dynamic>>('/sprints/$sprintId');
    return SprintIntroApiDto.fromJson(res.data!);
  });

  // -------------------------------------------------------------------------
  // 6.5 Juego: Sprints (5)
  // -------------------------------------------------------------------------

  /// 24. `POST /v1/sprints/{id}/intentos`
  Future<PaqueteSprintDto> iniciarSprint(int sprintId, {String? id}) => _cliente.ejecutar(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/sprints/$sprintId/intentos',
      data: <String, dynamic>{if (id != null) 'id': id},
    );
    return PaqueteSprintDto.fromJson(res.data!);
  });

  /// 25. `POST /v1/intentos/{id}/respuestas`
  Future<RespuestaEnvioDto> enviarRespuesta(
    String intentoId,
    EnviarRespuestaInputDto entrada,
  ) => _cliente.ejecutar(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/intentos/$intentoId/respuestas',
      data: entrada.toJson(),
    );
    return RespuestaEnvioDto.fromJson(res.data!);
  });

  /// 26. `GET /v1/intentos/{id}`
  Future<EstadoIntentoDto> obtenerEstadoIntento(String intentoId) => _cliente.ejecutar(() async {
    final res = await _dio.get<Map<String, dynamic>>('/intentos/$intentoId');
    return EstadoIntentoDto.fromJson(res.data!);
  });

  /// 27. `POST /v1/intentos/{id}/abandonar`
  Future<AbandonarIntentoDto> abandonarIntento(String intentoId) => _cliente.ejecutar(() async {
    final res = await _dio.post<Map<String, dynamic>>('/intentos/$intentoId/abandonar');
    return AbandonarIntentoDto.fromJson(res.data!);
  });

  /// 28. `POST /v1/intentos/{id}/comodines`
  Future<UsarComodinDto> usarComodin(
    String intentoId, {
    required String comodin,
    int? tarjetaOrden,
  }) => _cliente.ejecutar(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/intentos/$intentoId/comodines',
      data: <String, dynamic>{
        'comodin': comodin,
        if (tarjetaOrden != null) 'tarjeta_orden': tarjetaOrden,
      },
    );
    return UsarComodinDto.fromJson(res.data!);
  });

  // -------------------------------------------------------------------------
  // 6.6 Juego: Exámenes Finales (4)
  // -------------------------------------------------------------------------

  /// 29. `POST /v1/examenes/{sprint_id}/intentos`
  Future<IniciarExamenDto> iniciarExamen(int sprintId, {String? id}) =>
      _cliente.ejecutar(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/examenes/$sprintId/intentos',
          data: <String, dynamic>{if (id != null) 'id': id},
        );
        return IniciarExamenDto.fromJson(res.data!);
      });

  /// 30. `POST /v1/intentos/{id}/contraargumento`
  Future<ContraargumentoRespuestaDto> enviarContraargumento(
    String intentoId, {
    required String respuestaId,
    required int fundamentoId,
  }) => _cliente.ejecutar(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/intentos/$intentoId/contraargumento',
      data: <String, dynamic>{
        'respuesta_id': respuestaId,
        'fundamento_id': fundamentoId,
      },
    );
    return ContraargumentoRespuestaDto.fromJson(res.data!);
  });

  /// 31. `POST /v1/intentos/{id}/pausa`
  Future<PausaExamenDto> pausarExamen(String intentoId) => _cliente.ejecutar(() async {
    final res = await _dio.post<Map<String, dynamic>>('/intentos/$intentoId/pausa');
    return PausaExamenDto.fromJson(res.data!);
  });

  /// 32. `POST /v1/intentos/{id}/reanudar`
  Future<ReanudarExamenDto> reanudarExamen(String intentoId) => _cliente.ejecutar(() async {
    final res = await _dio.post<Map<String, dynamic>>('/intentos/$intentoId/reanudar');
    return ReanudarExamenDto.fromJson(res.data!);
  });

  // -------------------------------------------------------------------------
  // 6.7 Sincronización Offline (1)
  // -------------------------------------------------------------------------

  /// 33. `POST /v1/sync/respuestas` (máx. 50 elementos por lote)
  Future<SyncRespuestasDto> sincronizarRespuestas(List<ElementoSyncInputDto> respuestas) =>
      _cliente.ejecutar(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/sync/respuestas',
          data: <String, dynamic>{
            'respuestas': [for (final r in respuestas) r.toJson()],
          },
        );
        return SyncRespuestasDto.fromJson(res.data!);
      });

  // -------------------------------------------------------------------------
  // 6.8 Tienda (2)
  // -------------------------------------------------------------------------

  /// 34. `GET /v1/tienda`
  Future<List<ComodinTiendaDto>> obtenerTienda() => _cliente.ejecutar(() async {
    final res = await _dio.get<List<dynamic>>('/tienda');
    return [
      for (final item in res.data ?? const <dynamic>[])
        ComodinTiendaDto.fromJson(item as Map<String, dynamic>),
    ];
  });

  /// 35. `POST /v1/tienda/compras`
  Future<CompraApiDto> comprarComodin({required String comodin, int cantidad = 1}) =>
      _cliente.ejecutar(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/tienda/compras',
          data: <String, dynamic>{
            'comodin': comodin,
            'cantidad': cantidad.clamp(1, 10),
          },
        );
        return CompraApiDto.fromJson(res.data!);
      });

  // -------------------------------------------------------------------------
  // 6.9 Apelaciones (3)
  // -------------------------------------------------------------------------

  /// 36. `GET /v1/apelaciones`
  Future<BuzonApelacionesDto> obtenerApelaciones() => _cliente.ejecutar(() async {
    final res = await _dio.get<Map<String, dynamic>>('/apelaciones');
    return BuzonApelacionesDto.fromJson(res.data!);
  });

  /// 37. `GET /v1/apelaciones/{id}`
  Future<DetalleApelacionDto> obtenerDetalleApelacion(String apelacionId) =>
      _cliente.ejecutar(() async {
        final res = await _dio.get<Map<String, dynamic>>('/apelaciones/$apelacionId');
        return DetalleApelacionDto.fromJson(res.data!);
      });

  /// 38. `POST /v1/apelaciones/{id}/juicios`
  Future<JuicioRespuestaDto> enviarJuicioApelacion(
    String apelacionId, {
    required String veredicto,
    String? id,
  }) => _cliente.ejecutar(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/apelaciones/$apelacionId/juicios',
      data: <String, dynamic>{
        if (id != null) 'id': id,
        'veredicto': veredicto,
      },
    );
    return JuicioRespuestaDto.fromJson(res.data!);
  });

  // -------------------------------------------------------------------------
  // 6.10 Administración `/v1/admin` (8)
  // -------------------------------------------------------------------------

  /// 39. `GET /v1/admin/tarjetas`
  Future<List<TarjetaAdminDto>> adminListarTarjetas({
    int? sprintId,
    String? tipo,
    bool? activa,
    int? version,
  }) => _cliente.ejecutar(() async {
    final res = await _dio.get<List<dynamic>>(
      '/admin/tarjetas',
      queryParameters: <String, dynamic>{
        if (sprintId != null) 'sprint_id': sprintId,
        if (tipo != null) 'tipo': tipo,
        if (activa != null) 'activa': activa,
        if (version != null) 'version': version,
      },
    );
    return [
      for (final item in res.data ?? const <dynamic>[])
        TarjetaAdminDto.fromJson(item as Map<String, dynamic>),
    ];
  });

  /// 40. `POST /v1/admin/tarjetas`
  Future<TarjetaAdminDto> adminCrearTarjeta(Map<String, dynamic> payload) =>
      _cliente.ejecutar(() async {
        final res = await _dio.post<Map<String, dynamic>>('/admin/tarjetas', data: payload);
        return TarjetaAdminDto.fromJson(res.data!);
      });

  /// 41. `PUT /v1/admin/tarjetas/{id}`
  Future<TarjetaAdminDto> adminEditarTarjeta(String tarjetaId, Map<String, dynamic> payload) =>
      _cliente.ejecutar(() async {
        final res = await _dio.put<Map<String, dynamic>>(
          '/admin/tarjetas/$tarjetaId',
          data: payload,
        );
        return TarjetaAdminDto.fromJson(res.data!);
      });

  /// 42. `PATCH /v1/admin/tarjetas/{id}/estado`
  Future<TarjetaAdminDto> adminCambiarEstadoTarjeta(String tarjetaId, {required bool activa}) =>
      _cliente.ejecutar(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          '/admin/tarjetas/$tarjetaId/estado',
          data: <String, dynamic>{'activa': activa},
        );
        return TarjetaAdminDto.fromJson(res.data!);
      });

  /// 43. `POST /v1/admin/escenarios`
  Future<MensajeDto> adminCargarEscenario({
    required int sprintId,
    required Map<String, dynamic> escenario,
  }) => _cliente.ejecutar(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/admin/escenarios',
      data: <String, dynamic>{'sprint_id': sprintId, 'escenario': escenario},
    );
    return MensajeDto.fromJson(res.data!);
  });

  /// 44. `PUT /v1/admin/escenarios/{id}`
  Future<MensajeDto> adminReemplazarEscenario({
    required int sprintId,
    required Map<String, dynamic> escenario,
  }) => _cliente.ejecutar(() async {
    final res = await _dio.put<Map<String, dynamic>>(
      '/admin/escenarios/$sprintId',
      data: <String, dynamic>{'escenario': escenario},
    );
    return MensajeDto.fromJson(res.data!);
  });

  /// 45. `PUT /v1/admin/comodines/{id}`
  Future<ComodinAdminDto> adminActualizarComodin(
    String clave, {
    int? precio,
    bool? activo,
  }) => _cliente.ejecutar(() async {
    final res = await _dio.put<Map<String, dynamic>>(
      '/admin/comodines/$clave',
      data: <String, dynamic>{
        if (precio != null) 'precio': precio,
        if (activo != null) 'activo': activo,
      },
    );
    return ComodinAdminDto.fromJson(res.data!);
  });

  /// 46. `GET /v1/admin/metricas`
  Future<MetricasAdminDto> adminObtenerMetricas() => _cliente.ejecutar(() async {
    final res = await _dio.get<Map<String, dynamic>>('/admin/metricas');
    return MetricasAdminDto.fromJson(res.data!);
  });
}
