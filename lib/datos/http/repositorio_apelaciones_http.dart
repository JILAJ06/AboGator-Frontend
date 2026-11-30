import '../../core/utilidades/uuid.dart';
import '../modelos/apelacion.dart';
import '../modelos/buzon_apelaciones.dart';
import '../modelos/resultado_apelacion.dart';
import '../modelos/tarjeta.dart';
import '../red/api_abogator.dart';
import '../red/dtos_api.dart';
import '../repositorios/repositorio_apelaciones.dart';
import 'mapeadores_api.dart';
import 'repositorio_tarjetas_http.dart';

/// Implementación HTTP de [RepositorioApelaciones] contra:
/// - `GET /v1/apelaciones`
/// - `GET /v1/apelaciones/{id}` (solo apelaciones vencidas)
/// - `POST /v1/apelaciones/{id}/juicios` (idempotente con UUID v4)
class RepositorioApelacionesHttp implements RepositorioApelaciones {
  RepositorioApelacionesHttp({
    required ApiAbogator api,
    RepositorioTarjetasHttp? tarjetasCache,
    DateTime Function()? ahora,
  }) : _api = api,
       _tarjetasCache = tarjetasCache,
       _ahora = ahora;

  final ApiAbogator _api;
  final RepositorioTarjetasHttp? _tarjetasCache;
  final DateTime Function()? _ahora;

  static const List<int> _diasPorEtapa = [3, 7, 14];

  int _diaDeEtapa(int etapa) => _diasPorEtapa[(etapa - 1).clamp(0, _diasPorEtapa.length - 1)];

  @override
  Future<BuzonApelaciones> obtenerBuzon() async {
    final dto = await _api.obtenerApelaciones();
    final ahora = (_ahora?.call() ?? DateTime.now()).toUtc();
    final apelaciones = <Apelacion>[];

    // Solo pedimos el detalle de las vencidas (las próximas devuelven 400 PETICION_INVALIDA).
    final detallesVencidas = await Future.wait<DetalleApelacionDto?>([
      for (final a in dto.vencidas) _cargarDetalleSeguro(a.id),
    ]);

    for (var i = 0; i < dto.vencidas.length; i++) {
      final a = dto.vencidas[i];
      final detalle = detallesVencidas[i];
      if (detalle != null) {
        _tarjetasCache?.registrarEnCache(MapeadoresApi.tarjetaDesdeDetalleApelacion(detalle));
      }
      apelaciones.add(
        Apelacion(
          id: a.id,
          tarjetaId: a.tarjetaId,
          moduloId: '1',
          titulo: detalle != null ? _tituloCorto(detalle.texto) : 'Caso en apelación',
          tema: detalle?.categoria ?? 'Repaso',
          diaRepaso: _diaDeEtapa(a.etapa),
          disponibleEl: a.proximaRevision,
        ),
      );
    }

    for (final a in dto.proximas) {
      apelaciones.add(
        Apelacion(
          id: a.id,
          tarjetaId: a.tarjetaId,
          moduloId: '1',
          titulo: 'Apelación etapa ${a.etapa}',
          tema: 'Repaso espaciado',
          diaRepaso: _diaDeEtapa(a.etapa),
          disponibleEl: a.proximaRevision,
        ),
      );
    }

    return BuzonApelaciones(ahoraServidor: ahora, apelaciones: apelaciones);
  }

  /// Obtiene el detalle de una apelación vencida (`GET /v1/apelaciones/{id}`).
  Future<DetalleApelacionDto> obtenerDetalle(String apelacionId) async {
    final detalle = await _api.obtenerDetalleApelacion(apelacionId);
    _tarjetasCache?.registrarEnCache(MapeadoresApi.tarjetaDesdeDetalleApelacion(detalle));
    return detalle;
  }

  /// Envía el juicio real con el [veredicto] elegido (`POST /v1/apelaciones/{id}/juicios`).
  Future<({ResultadoApelacion resultado, JuicioRespuestaDto respuesta})> enviarJuicio(
    String apelacionId, {
    required Veredicto veredicto,
    String? juicioId,
  }) async {
    final resp = await _api.enviarJuicioApelacion(
      apelacionId,
      veredicto: veredicto.name,
      id: juicioId ?? generarUuidV4(),
    );
    final ganada = resp.resultado == 'correcto';
    final dominada = resp.estado == 'ganada';
    final ahora = (_ahora?.call() ?? DateTime.now()).toUtc();
    final diasParaVolver = resp.proximaRevision == null
        ? null
        : resp.proximaRevision!.difference(ahora).inDays.clamp(1, 30);

    return (
      resultado: ResultadoApelacion(
        ganada: ganada,
        diaSiguiente: dominada ? null : _diaDeEtapa(resp.etapa),
        diasParaVolver: dominada ? null : diasParaVolver,
      ),
      respuesta: resp,
    );
  }

  @override
  Future<void> registrarFallos(List<NuevaApelacion> fallos) async {
    // En modo HTTP el backend crea automáticamente las apelaciones al evaluar
    // una respuesta incorrecta sin amparo en sprints.
  }

  @override
  Future<ResultadoApelacion> resolverApelacion(
    String apelacionId, {
    required bool ganada,
  }) async {
    // Respaldo de compatibilidad si algún flujo llama la firma heredada;
    // el flujo principal usa [enviarJuicio] con el veredicto elegido.
    final veredicto = ganada ? Veredicto.ilegal : Veredicto.legal;
    final res = await enviarJuicio(apelacionId, veredicto: veredicto);
    return res.resultado;
  }

  Future<DetalleApelacionDto?> _cargarDetalleSeguro(String apelacionId) async {
    try {
      return await _api.obtenerDetalleApelacion(apelacionId);
    } on Object {
      return null;
    }
  }

  String _tituloCorto(String texto) {
    final limpio = texto.trim();
    if (limpio.length <= Tarjeta.largoTitulo) return limpio;
    return '${limpio.substring(0, Tarjeta.largoTitulo - 1).trimRight()}…';
  }
}
