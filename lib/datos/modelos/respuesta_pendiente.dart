import 'dart:convert';

import 'package:flutter/foundation.dart' show listEquals;

import 'tarjeta.dart';

/// Respuesta del jugador guardada en el dispositivo hasta que el servidor la
/// recibe (offline-first). El [id] lo genera el cliente (UUID v4): el
/// servidor lo usa para no contarla dos veces.
class RespuestaPendiente {
  const RespuestaPendiente({
    required this.id,
    required this.sprintId,
    required this.tarjetaId,
    required this.veredicto,
    required this.respondidaEn,
    this.intentoId,
    this.segundos = 0.0,
    this.porQueOpcionId,
    this.lineasSubrayadas,
    this.justificacion,
    this.evidenciaCorrecta,
    this.intentos = 0,
  });

  final String id;
  final String sprintId;
  final String tarjetaId;
  final Veredicto veredicto;

  /// UUID del intento al que pertenece la respuesta (para `POST /v1/sync/respuestas`).
  final String? intentoId;

  /// Tiempo en segundos que tardó el jugador (acotado a `0.0..999.99`).
  final double segundos;

  /// Opción elegida en la micro-pregunta `"por_que"` (tarjetas normal/evidencia).
  final int? porQueOpcionId;

  /// Líneas 1-indexed subrayadas en tarjetas de evidencia.
  final List<int>? lineasSubrayadas;

  /// Opción elegida en la justificación (dilemas).
  final int? justificacion;

  /// Si marcó bien la evidencia; `null` si no la marcó o no tiene.
  final bool? evidenciaCorrecta;

  /// Momento de la respuesta en UTC. Solo informativo: el servidor no se fía
  /// del reloj del dispositivo.
  final DateTime respondidaEn;

  /// Envíos fallidos.
  final int intentos;

  RespuestaPendiente copiar({
    int? intentos,
    String? intentoId,
    double? segundos,
    int? porQueOpcionId,
    List<int>? lineasSubrayadas,
  }) => RespuestaPendiente(
    id: id,
    sprintId: sprintId,
    tarjetaId: tarjetaId,
    veredicto: veredicto,
    intentoId: intentoId ?? this.intentoId,
    segundos: segundos ?? this.segundos,
    porQueOpcionId: porQueOpcionId ?? this.porQueOpcionId,
    lineasSubrayadas: lineasSubrayadas ?? this.lineasSubrayadas,
    justificacion: justificacion,
    evidenciaCorrecta: evidenciaCorrecta,
    respondidaEn: respondidaEn,
    intentos: intentos ?? this.intentos,
  );

  /// Fila de la tabla `respuestas_pendientes`.
  Map<String, Object?> aFila() => {
    'id': id,
    'sprint_id': sprintId,
    'tarjeta_id': tarjetaId,
    'veredicto': veredicto.name,
    'intento_id': intentoId,
    'segundos': segundos.clamp(0.0, 999.99),
    'por_que_opcion_id': porQueOpcionId,
    'lineas_subrayadas': lineasSubrayadas == null ? null : jsonEncode(lineasSubrayadas),
    'justificacion': justificacion,
    'evidencia_correcta': evidenciaCorrecta == null ? null : (evidenciaCorrecta! ? 1 : 0),
    'respondida_en': respondidaEn.toUtc().toIso8601String(),
    'intentos': intentos,
  };

  factory RespuestaPendiente.deFila(Map<String, Object?> fila) {
    final evidencia = fila['evidencia_correcta'] as int?;
    final lineasRaw = fila['lineas_subrayadas'] as String?;
    final List<int>? lineas = lineasRaw == null
        ? null
        : [for (final n in jsonDecode(lineasRaw) as List<dynamic>) (n as num).toInt()];
    return RespuestaPendiente(
      id: fila['id']! as String,
      sprintId: fila['sprint_id']! as String,
      tarjetaId: fila['tarjeta_id']! as String,
      veredicto: Veredicto.values.byName(fila['veredicto']! as String),
      intentoId: fila['intento_id'] as String?,
      segundos: (fila['segundos'] as num? ?? 0.0).toDouble(),
      porQueOpcionId: (fila['por_que_opcion_id'] as num?)?.toInt(),
      lineasSubrayadas: lineas,
      justificacion: fila['justificacion'] as int?,
      evidenciaCorrecta: evidencia == null ? null : evidencia == 1,
      respondidaEn: DateTime.parse(fila['respondida_en']! as String).toUtc(),
      intentos: fila['intentos']! as int,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RespuestaPendiente &&
      other.id == id &&
      other.sprintId == sprintId &&
      other.tarjetaId == tarjetaId &&
      other.veredicto == veredicto &&
      other.intentoId == intentoId &&
      other.segundos == segundos &&
      other.porQueOpcionId == porQueOpcionId &&
      listEquals(other.lineasSubrayadas, lineasSubrayadas) &&
      other.justificacion == justificacion &&
      other.evidenciaCorrecta == evidenciaCorrecta &&
      other.respondidaEn == respondidaEn &&
      other.intentos == intentos;

  @override
  int get hashCode => Object.hash(
    id,
    sprintId,
    tarjetaId,
    veredicto,
    intentoId,
    segundos,
    porQueOpcionId,
    lineasSubrayadas == null ? null : Object.hashAll(lineasSubrayadas!),
    justificacion,
    evidenciaCorrecta,
    respondidaEn,
    intentos,
  );

  @override
  String toString() => 'RespuestaPendiente($id, $tarjetaId, ${veredicto.name}, $intentos)';
}
