import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

/// Configuración de conexión con el backend AboGator (`/v1`).
///
/// Se configura por `--dart-define`:
/// - `API_BASE_URL` (p. ej. `https://api.abogator.mx/v1`)
/// - `USAR_MOCKS` (`true` para desarrollar sin servidor)
/// - `VERSION_AVISO_PRIVACIDAD` (default `v0-prueba`)
/// - `VERSION_TERMINOS` (default `v0-prueba`)
class ConfiguracionApi {
  const ConfiguracionApi({
    required this.urlBase,
    required this.versionAvisoPrivacidad,
    required this.versionTerminos,
    this.tiempoConexion = const Duration(seconds: 15),
    this.tiempoRecepcion = const Duration(seconds: 20),
    this.tiempoEnvio = const Duration(seconds: 15),
  });

  static const String _urlDefinida = String.fromEnvironment('API_BASE_URL');
  static const String _versionAvisoDefinida = String.fromEnvironment(
    'VERSION_AVISO_PRIVACIDAD',
    defaultValue: 'v0-prueba',
  );
  static const String _versionTerminosDefinida = String.fromEnvironment(
    'VERSION_TERMINOS',
    defaultValue: 'v0-prueba',
  );

  /// Si se solicitó explícitamente usar los repositorios simulados (`--dart-define=USAR_MOCKS=true`).
  static const bool usarMocksSolicitado = bool.fromEnvironment('USAR_MOCKS');

  /// URL base por defecto según plataforma (emulador Android usa `10.0.2.2`).
  static String urlPorDefecto() {
    if (_urlDefinida.isNotEmpty) return _quitarBarraFinal(_urlDefinida);
    if (!kIsWeb && Platform.isAndroid) return 'http://10.0.2.2:8000/v1';
    return 'http://localhost:8000/v1';
  }

  /// Instancia tomada del entorno de compilación.
  factory ConfiguracionApi.desdeEntorno() => ConfiguracionApi(
    urlBase: urlPorDefecto(),
    versionAvisoPrivacidad: _versionAvisoDefinida,
    versionTerminos: _versionTerminosDefinida,
  );

  static String _quitarBarraFinal(String url) =>
      url.endsWith('/') ? url.substring(0, url.length - 1) : url;

  final String urlBase;
  final String versionAvisoPrivacidad;
  final String versionTerminos;
  final Duration tiempoConexion;
  final Duration tiempoRecepcion;
  final Duration tiempoEnvio;
}
