import '../modelos/resumen_perfil.dart';
import '../red/api_abogator.dart';
import '../red/dtos_api.dart';
import '../repositorios/repositorio_perfil.dart';
import 'mapeadores_api.dart';

/// Implementación HTTP de [RepositorioPerfil] combinando en paralelo:
/// - `GET /v1/me`
/// - `GET /v1/me/perfil`
/// - `GET /v1/me/insignias`
/// - `GET /v1/me/certificados`
/// - `GET /v1/modulos`
class RepositorioPerfilHttp implements RepositorioPerfil {
  RepositorioPerfilHttp(this._api);

  final ApiAbogator _api;

  @override
  Future<ResumenPerfil> obtenerPerfil() async {
    final (me, perfil, insignias, certificados, modulos) = await (
      _api.obtenerMe(),
      _api.obtenerPerfil(),
      _api.obtenerInsignias(),
      _api.obtenerCertificados(),
      _api.obtenerModulos(),
    ).wait;

    return ResumenPerfil(
      usuario: MapeadoresApi.usuarioDesdeDto(me),
      precision: perfil.precisionGlobal.round().clamp(0, 100),
      certificados: certificados.length,
      certificadosTotales: modulos.length,
      sprintsPerfectos: perfil.sprintsPerfectos,
      insignias: [for (final i in insignias) MapeadoresApi.insigniaDesdeDto(i)],
    );
  }

  /// Reto diario en la zona horaria del usuario (`GET /v1/retos/hoy`).
  Future<RetoDiarioDto> obtenerRetoDiario() => _api.obtenerRetoHoy();

  /// Historial paginado de economía (`GET /v1/me/movimientos`).
  Future<MovimientosPaginadosDto> obtenerMovimientos({int pagina = 1, int porPagina = 20}) =>
      _api.obtenerMovimientos(pagina: pagina, porPagina: porPagina);
}
