import '../modelos/ajustes.dart';
import '../modelos/ajustes_notificaciones.dart';
import '../red/api_abogator.dart';
import '../repositorios/repositorio_ajustes.dart';
import 'mapeadores_api.dart';

/// Sincroniza preferencias de accesibilidad y notificaciones con:
/// - `GET /v1/me/preferencias` (al hacer bootstrap de sesión)
/// - `PUT /v1/me/preferencias` (siempre enviando el objeto completo)
/// manteniendo respaldo local inmediato en SQLite para arrancar sin parpadeo
/// y funcionar offline.
class RepositorioAjustesHttp implements RepositorioAjustes {
  RepositorioAjustesHttp({
    required RepositorioAjustes local,
    required ApiAbogator api,
    required bool Function() tieneSesion,
  }) : _local = local,
       _api = api,
       _tieneSesion = tieneSesion;

  final RepositorioAjustes _local;
  final ApiAbogator _api;
  final bool Function() _tieneSesion;

  @override
  Future<Ajustes> cargar() => _local.cargar();

  @override
  Future<AjustesNotificaciones> cargarNotificaciones() => _local.cargarNotificaciones();

  /// Descarga `GET /v1/me/preferencias` tras iniciar sesión y actualiza SQLite.
  Future<({Ajustes ajustes, AjustesNotificaciones notificaciones})> sincronizarDesdeServidor() async {
    final localAjustes = await _local.cargar();
    final localNotif = await _local.cargarNotificaciones();
    if (!_tieneSesion()) {
      return (ajustes: localAjustes, notificaciones: localNotif);
    }
    try {
      final remotas = await _api.obtenerPreferencias();
      final ajustes = MapeadoresApi.ajustesDesdePreferencias(remotas, base: localAjustes);
      final notif = MapeadoresApi.notificacionesDesdePreferencias(remotas, base: localNotif);
      await Future.wait([
        _local.guardar(ajustes),
        _local.guardarNotificaciones(notif),
      ]);
      return (ajustes: ajustes, notificaciones: notif);
    } on Object {
      return (ajustes: localAjustes, notificaciones: localNotif);
    }
  }

  @override
  Future<void> guardar(Ajustes ajustes) async {
    await _local.guardar(ajustes);
    if (!_tieneSesion()) return;
    final notif = await _local.cargarNotificaciones();
    final dto = MapeadoresApi.preferenciasDesdeLocal(ajustes: ajustes, notificaciones: notif);
    try {
      await _api.guardarPreferencias(dto);
    } on Object {
      // Mantiene los ajustes guardados localmente si no hay red.
    }
  }

  @override
  Future<void> guardarNotificaciones(AjustesNotificaciones notificaciones) async {
    await _local.guardarNotificaciones(notificaciones);
    if (!_tieneSesion()) return;
    final ajustes = await _local.cargar();
    final dto = MapeadoresApi.preferenciasDesdeLocal(
      ajustes: ajustes,
      notificaciones: notificaciones,
    );
    try {
      await _api.guardarPreferencias(dto);
    } on Object {
      // Mantiene las preferencias guardadas localmente si no hay red.
    }
  }
}
