import '../local/almacen_paquetes_offline.dart';
import '../modelos/respuesta_pendiente.dart';
import '../red/api_abogator.dart';
import '../red/dtos_api.dart';
import '../repositorios/repositorio_respuestas.dart';

/// Implementación HTTP de [RepositorioRespuestas] usando `POST /v1/sync/respuestas`.
///
/// - Envía lotes en orden cronológico de máximo **50** elementos (`max_length=50`).
/// - Elimina de la cola las respuestas `"aplicada"`, `"duplicada"` o
///   `"rechazada"` por causas irrecuperables (`INTENTO_CERRADO`, `YA_RESPONDIDA`,
///   `NO_ENCONTRADO`, `PETICION_INVALIDA`).
/// - Conserva en la cola errores transitorios (p. ej. `ERROR_INTERNO`) para reintento.
/// - Purga el paquete offline de cualquier intento que haya cerrado en el lote.
class RepositorioRespuestasHttp implements RepositorioRespuestas {
  RepositorioRespuestasHttp({
    required ApiAbogator api,
    required AlmacenPaquetesOffline almacenPaquetes,
    this.onSincronizado,
  }) : _api = api,
       _almacenPaquetes = almacenPaquetes;

  static const int tamanoMaximoLote = 50;

  final ApiAbogator _api;
  final AlmacenPaquetesOffline _almacenPaquetes;
  final void Function(SyncRespuestasDto resultado)? onSincronizado;

  @override
  Future<List<String>> enviarRespuestas(List<RespuestaPendiente> respuestas) async {
    if (respuestas.isEmpty) return const [];

    final aceptados = <String>[];
    final entradas = <ElementoSyncInputDto>[];

    for (final r in respuestas) {
      var intentoId = r.intentoId;
      if (intentoId == null || intentoId.isEmpty) {
        final paquete = await _almacenPaquetes.obtenerPorSprint(r.sprintId);
        intentoId = paquete?.intentoId;
      }
      if (intentoId == null || intentoId.isEmpty) {
        // Sin `intento_id` asociado el backend no puede aceptar la respuesta;
        // descartamos para no bloquear la cola indefinidamente.
        aceptados.add(r.id);
        continue;
      }
      entradas.add(
        ElementoSyncInputDto(
          intentoId: intentoId,
          id: r.id,
          tarjetaId: r.tarjetaId,
          veredicto: r.veredicto.name,
          segundos: r.segundos.clamp(0.0, 999.99),
          porQueOpcionId: r.porQueOpcionId,
          lineasSubrayadas: r.lineasSubrayadas,
          justificacionOpcionId: r.justificacion,
          respondidoEn: r.respondidaEn.toUtc(),
        ),
      );
    }

    for (var inicio = 0; inicio < entradas.length; inicio += tamanoMaximoLote) {
      final fin = (inicio + tamanoMaximoLote).clamp(0, entradas.length);
      final lote = entradas.sublist(inicio, fin);
      final res = await _api.sincronizarRespuestas(lote);

      for (final item in res.resultados) {
        if (item.estado == 'aplicada' ||
            item.estado == 'duplicada' ||
            (item.estado == 'rechazada' && item.esIrrecuperable)) {
          aceptados.add(item.id);
        }
      }

      for (final intento in res.intentos) {
        if (intento.cierre != null || intento.estado != 'en_curso') {
          await _almacenPaquetes.eliminar(intento.id);
        }
      }

      onSincronizado?.call(res);
    }

    return aceptados;
  }
}
