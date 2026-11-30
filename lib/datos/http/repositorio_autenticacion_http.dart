import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

import '../local/almacen_paquetes_offline.dart';
import '../modelos/usuario.dart';
import '../red/almacen_tokens.dart';
import '../red/api_abogator.dart';
import '../red/configuracion_api.dart';
import '../red/dtos_api.dart';
import '../red/error_api.dart';
import '../repositorios/repositorio_autenticacion.dart';
import 'mapeadores_api.dart';

/// Implementación HTTP de [RepositorioAutenticacion] contra `/v1/auth/*` y `/v1/me`.
class RepositorioAutenticacionHttp implements RepositorioAutenticacion {
  RepositorioAutenticacionHttp({
    required ApiAbogator api,
    required AlmacenTokens almacenTokens,
    required ConfiguracionApi configuracion,
    AlmacenPaquetesOffline? almacenPaquetes,
  }) : _api = api,
       _almacenTokens = almacenTokens,
       _configuracion = configuracion,
       _almacenPaquetes = almacenPaquetes;

  final ApiAbogator _api;
  final AlmacenTokens _almacenTokens;
  final ConfiguracionApi _configuracion;
  final AlmacenPaquetesOffline? _almacenPaquetes;

  String _nombreDispositivo() {
    if (kIsWeb) return 'Flutter Web';
    if (Platform.isIOS) return 'Flutter iOS';
    if (Platform.isAndroid) return 'Flutter Android';
    return 'Flutter Desktop';
  }

  @override
  Future<Usuario> iniciarSesion({required String correo, required String contrasena}) async {
    try {
      final tokens = await _api.login(
        correo: correo.trim(),
        contrasena: contrasena,
        dispositivo: _nombreDispositivo(),
      );
      await _almacenTokens.guardarTokens(
        ParTokens(accessToken: tokens.accessToken, refreshToken: tokens.refreshToken),
      );
      final me = await _api.obtenerMe();
      return MapeadoresApi.usuarioDesdeDto(me);
    } on ExcepcionApi catch (e) {
      throw ExcepcionAutenticacion(_mensajeErrorAuth(e));
    }
  }

  @override
  Future<Usuario> registrar({
    required String nombre,
    required String correo,
    required String contrasena,
    required PerfilUsuario perfil,
    required bool aceptaAvisoPrivacidad,
    required bool aceptaTerminos,
  }) async {
    if (!aceptaAvisoPrivacidad || !aceptaTerminos) {
      throw const ExcepcionAutenticacion(
        'Debes aceptar el Aviso de Privacidad y los Términos de uso.',
      );
    }
    try {
      final tokens = await _api.registrar(
        nombre: nombre.trim(),
        correo: correo.trim(),
        contrasena: contrasena,
        perfil: MapeadoresApi.perfilHaciaApi(perfil),
        consentimientos: [
          ConsentimientoInputDto(
            documento: 'aviso_privacidad',
            version: _configuracion.versionAvisoPrivacidad,
          ),
          ConsentimientoInputDto(
            documento: 'terminos',
            version: _configuracion.versionTerminos,
          ),
        ],
      );
      await _almacenTokens.guardarTokens(
        ParTokens(accessToken: tokens.accessToken, refreshToken: tokens.refreshToken),
      );
      final me = await _api.obtenerMe();
      return MapeadoresApi.usuarioDesdeDto(me);
    } on ExcepcionApi catch (e) {
      throw ExcepcionAutenticacion(_mensajeErrorAuth(e));
    }
  }

  @override
  Future<Usuario?> usuarioActual() async {
    final access = await _almacenTokens.leerAccessToken();
    final refresh = await _almacenTokens.leerRefreshToken();
    if ((access == null || access.isEmpty) && (refresh == null || refresh.isEmpty)) {
      return null;
    }
    try {
      final me = await _api.obtenerMe();
      return MapeadoresApi.usuarioDesdeDto(me);
    } on ExcepcionApi catch (e) {
      if (e.codigo == CodigoErrorApi.noAutenticado || e.codigo == CodigoErrorApi.noEncontrado) {
        await _almacenTokens.limpiar();
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<void> cerrarSesion() async {
    final refresh = await _almacenTokens.leerRefreshToken();
    if (refresh != null && refresh.isNotEmpty) {
      try {
        await _api.logout(refresh);
      } on Object {
        // Sección 5.1: ignorar errores de red en logout y limpiar sesión local.
      }
    }
    await _almacenTokens.limpiar();
    await _almacenPaquetes?.limpiarTodo();
  }

  @override
  Future<void> solicitarRecuperacion(String correo) async {
    await _api.recuperar(correo.trim());
  }

  @override
  Future<void> restablecer({required String token, required String nueva}) async {
    try {
      await _api.restablecer(token: token, nuevaContrasena: nueva);
    } on ExcepcionApi catch (e) {
      if (e.codigo == CodigoErrorApi.peticionInvalida || e.estadoHttp == 400) {
        throw const ExcepcionEnlaceCaducado();
      }
      throw ExcepcionAutenticacion(_mensajeErrorAuth(e));
    }
  }

  /// Actualización parcial de cuenta (`PATCH /v1/me`), p. ej. sincronizar `zona_horaria`.
  Future<Usuario> actualizarCuenta({
    String? nombre,
    PerfilUsuario? perfil,
    String? zonaHoraria,
  }) async {
    final dto = await _api.actualizarMe(
      nombre: nombre,
      perfil: perfil == null ? null : MapeadoresApi.perfilHaciaApi(perfil),
      zonaHoraria: zonaHoraria,
    );
    return MapeadoresApi.usuarioDesdeDto(dto);
  }

  /// Exportación ARCO (`GET /v1/me/datos`).
  Future<DatosPersonalesDto> exportarDatosPersonales() => _api.exportarDatosPersonales();

  /// Eliminación de cuenta soft-delete ARCO (`DELETE /v1/me`).
  Future<void> eliminarCuenta() async {
    await _api.eliminarMe();
    await _almacenTokens.limpiar();
    await _almacenPaquetes?.limpiarTodo();
  }

  String _mensajeErrorAuth(ExcepcionApi e) => switch (e.codigo) {
    CodigoErrorApi.credencialesInvalidas => 'Correo o contraseña incorrectos.',
    CodigoErrorApi.emailEnUso => 'Este correo ya está registrado.',
    CodigoErrorApi.demasiadasPeticiones => e.retryAfterSegundos != null
        ? 'Demasiados intentos. Espera ${e.retryAfterSegundos} segundos.'
        : 'Demasiados intentos. Intenta más tarde.',
    CodigoErrorApi.validacion when e.camposValidacion.isNotEmpty =>
      e.camposValidacion.first.error,
    _ => e.mensaje,
  };
}
