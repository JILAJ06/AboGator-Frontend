/// URL base por defecto de la API de AboGator en producción (Railway HTTPS).
///
/// Puede sobreescribirse en compilación con:
/// `--dart-define=API_BASE_URL=http://10.0.2.2:8000/v1`
const String kApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://abogator-api-production.up.railway.app/v1',
);

/// Configuración de conexión con el backend AboGator (`/v1`).
///
/// Se configura por `--dart-define`:
/// - `API_BASE_URL` (default: `https://abogator-api-production.up.railway.app/v1`)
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

  /// URL base efectiva sin barra final.
  static String urlPorDefecto() => _quitarBarraFinal(kApiBaseUrl);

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
