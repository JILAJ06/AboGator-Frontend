import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Par de tokens emitido por `/v1/auth/login`, `/v1/auth/registro` y `/v1/auth/renovar`.
class ParTokens {
  const ParTokens({required this.accessToken, required this.refreshToken});

  final String accessToken;
  final String refreshToken;
}

/// Almacenamiento seguro de credenciales de sesión.
///
/// Nunca registra tokens en consola ni los guarda en SQLite / SharedPreferences.
abstract interface class AlmacenTokens {
  Future<String?> leerAccessToken();
  Future<String?> leerRefreshToken();
  Future<void> guardarTokens(ParTokens tokens);
  Future<void> limpiar();
}

/// Implementación móvil respaldada por Keychain (iOS) / Keystore (Android).
///
/// Mantiene `access_token` también en memoria para evitar lecturas redundantes
/// en cada petición HTTP, mientras persiste `refresh_token` y `access_token`
/// en `FlutterSecureStorage`.
class AlmacenTokensSeguro implements AlmacenTokens {
  AlmacenTokensSeguro({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(encryptedSharedPreferences: true),
            iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
          );

  static const String _claveAccess = 'access_token';
  static const String _claveRefresh = 'refresh_token';

  final FlutterSecureStorage _storage;
  String? _accessEnMemoria;

  @override
  Future<String?> leerAccessToken() async {
    if (_accessEnMemoria != null) return _accessEnMemoria;
    _accessEnMemoria = await _storage.read(key: _claveAccess);
    return _accessEnMemoria;
  }

  @override
  Future<String?> leerRefreshToken() => _storage.read(key: _claveRefresh);

  @override
  Future<void> guardarTokens(ParTokens tokens) async {
    _accessEnMemoria = tokens.accessToken;
    await Future.wait([
      _storage.write(key: _claveAccess, value: tokens.accessToken),
      _storage.write(key: _claveRefresh, value: tokens.refreshToken),
    ]);
  }

  @override
  Future<void> limpiar() async {
    _accessEnMemoria = null;
    await Future.wait([
      _storage.delete(key: _claveAccess),
      _storage.delete(key: _claveRefresh),
    ]);
  }
}

/// Implementación en memoria (para pruebas y entornos sin Keychain/Keystore).
class AlmacenTokensEnMemoria implements AlmacenTokens {
  AlmacenTokensEnMemoria({String? accessToken, String? refreshToken})
    : _accessToken = accessToken,
      _refreshToken = refreshToken;

  String? _accessToken;
  String? _refreshToken;

  @override
  Future<String?> leerAccessToken() async => _accessToken;

  @override
  Future<String?> leerRefreshToken() async => _refreshToken;

  @override
  Future<void> guardarTokens(ParTokens tokens) async {
    _accessToken = tokens.accessToken;
    _refreshToken = tokens.refreshToken;
  }

  @override
  Future<void> limpiar() async {
    _accessToken = null;
    _refreshToken = null;
  }
}
