import 'dart:convert';

import 'package:cryptography/cryptography.dart';

import '../modelos/estado_startup.dart';
import '../modelos/tarjeta.dart';
import '../red/dtos_api.dart';

/// Descifra `resolucion_cifrada` de una tarjeta de sprint offline usando
/// **AES-256-GCM** con AAD `"{intento_id}:{tarjeta_id}"`.
///
/// Implementa exactamente la Sección 7.2 de `GUIA_INTEGRACION_FRONTEND.md` y
/// la Sección 10 de `ESPECIFICACION_BACKEND_ENDPOINTS.md`:
/// - `claveIntentoB64`: Base64 de 32 bytes (`HMAC-SHA256(PAQUETE_SECRET, intento_id)`)
/// - `resolucionCifradaB64`: Base64 de `nonce(12) || ciphertext || tag(16)`
/// - `AAD`: UTF-8 de `"$intentoId:$tarjetaId"`
///
/// Por seguridad, debe llamarse únicamente **después** de que el jugador
/// confirme su veredicto offline.
Future<ResolucionDescifradaDto> descifrarResolucionOffline({
  required String claveIntentoB64,
  required String intentoId,
  required String tarjetaId,
  required String resolucionCifradaB64,
}) async {
  final keyBytes = base64Decode(claveIntentoB64);
  if (keyBytes.length != 32) {
    throw const FormatException('La clave_intento debe tener exactamente 32 bytes (AES-256).');
  }

  final blob = base64Decode(resolucionCifradaB64);
  if (blob.length < 28) {
    throw const FormatException(
      'El bloque resolucion_cifrada es demasiado corto para nonce (12) + tag (16).',
    );
  }

  // Formato exacto del backend: nonce(12) || ciphertext || tag(16)
  final nonce = blob.sublist(0, 12);
  final tagStart = blob.length - 16;
  final cipherText = blob.sublist(12, tagStart);
  final mac = Mac(blob.sublist(tagStart));

  final algorithm = AesGcm.with256bits();
  final secretKey = SecretKey(keyBytes);
  final secretBox = SecretBox(cipherText, nonce: nonce, mac: mac);
  final aad = utf8.encode('$intentoId:$tarjetaId');

  final clearBytes = await algorithm.decrypt(secretBox, secretKey: secretKey, aad: aad);
  final decoded = jsonDecode(utf8.decode(clearBytes));
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('La resolución descifrada no es un objeto JSON válido.');
  }
  return ResolucionDescifradaDto.fromJson(decoded);
}

/// Resultado de evaluar una tarjeta de sprint localmente (sin conexión).
///
/// El servidor sigue siendo la fuente de verdad al reconciliar vía
/// `POST /v1/sync/respuestas`.
class ResultadoEvaluacionOffline {
  const ResultadoEvaluacionOffline({
    required this.resultado,
    required this.explicacion,
    required this.impacto,
    required this.indicadoresActualizados,
    required this.quebrada,
    required this.pierdeVida,
    required this.amparoUsado,
    required this.xpEstimada,
    required this.monedasEstimadas,
    required this.bonos,
    required this.veredictoCorrecto,
    required this.resolucion,
  });

  final String resultado;
  final String explicacion;
  final ImpactoTarjeta impacto;
  final EstadoStartup indicadoresActualizados;
  final bool quebrada;
  final bool pierdeVida;
  final bool amparoUsado;
  final int xpEstimada;
  final int monedasEstimadas;
  final List<String> bonos;
  final Veredicto? veredictoCorrecto;
  final ResolucionDescifradaDto resolucion;
}

/// Evalúa respuestas de sprint sin conexión descifrando bajo demanda con AES-256-GCM.
abstract final class EvaluadorSprintOffline {
  static Future<ResultadoEvaluacionOffline> evaluar({
    required String claveIntentoB64,
    required String intentoId,
    required PaqueteTarjetaDto tarjeta,
    required Veredicto veredicto,
    required EstadoStartup estadoActual,
    required bool amparoActivo,
    int? porQueOpcionId,
    List<int>? lineasSubrayadas,
    int? justificacionOpcionId,
  }) async {
    final resolucion = await descifrarResolucionOffline(
      claveIntentoB64: claveIntentoB64,
      intentoId: intentoId,
      tarjetaId: tarjeta.tarjetaId,
      resolucionCifradaB64: tarjeta.resolucionCifrada,
    );

    final elegido = resolucion.veredictos[veredicto.name];
    if (elegido == null) {
      throw StateError('Veredicto ${veredicto.name} ausente en resolución descifrada.');
    }

    Veredicto? correcto;
    for (final entry in resolucion.veredictos.entries) {
      if (entry.value.resultado == 'correcto') {
        correcto = Veredicto.values.where((v) => v.name == entry.key).firstOrNull;
        break;
      }
    }

    final esCorrecto = elegido.resultado == 'correcto';
    final esParcial = elegido.resultado == 'parcial';
    final esIncorrecto = elegido.resultado == 'incorrecto';
    final usaAmparo = esIncorrecto && amparoActivo;

    final impacto = ImpactoTarjeta(
      presupuesto: elegido.dPresupuesto,
      reputacion: elegido.dReputacion,
      velocidad: elegido.dVelocidad,
      riesgoLegal: elegido.dRiesgo,
    );

    final actualizados = EstadoStartup(
      presupuesto: (estadoActual.presupuesto + impacto.presupuesto).clamp(0, 100),
      reputacion: (estadoActual.reputacion + impacto.reputacion).clamp(0, 100),
      velocidad: (estadoActual.velocidad + impacto.velocidad).clamp(0, 100),
      riesgoLegal: (estadoActual.riesgoLegal + impacto.riesgoLegal).clamp(0, 100),
    );

    final bonos = <String>[];
    var xp = 0;
    var monedas = 0;

    if (esCorrecto) {
      xp = 10;
      monedas = 5;
      final opcionCorrecta = resolucion.opcionCorrectaMicroPregunta;
      if (opcionCorrecta != null && porQueOpcionId == opcionCorrecta) {
        xp += 5;
        bonos.add('por_que');
      }
      final infractoras = resolucion.lineasInfractoras;
      if (tarjeta.tipo == 'evidencia' &&
          infractoras != null &&
          lineasSubrayadas != null &&
          infractoras.toSet().length == lineasSubrayadas.toSet().length &&
          infractoras.toSet().containsAll(lineasSubrayadas)) {
        xp += 5;
        bonos.add('evidencia');
      }
      if (tarjeta.tipo == 'justificacion' &&
          opcionCorrecta != null &&
          justificacionOpcionId == opcionCorrecta) {
        monedas *= 2;
        bonos.add('justificacion');
      }
    } else if (esParcial) {
      xp = 3;
    }

    return ResultadoEvaluacionOffline(
      resultado: elegido.resultado,
      explicacion: resolucion.explicacion,
      impacto: impacto,
      indicadoresActualizados: actualizados,
      quebrada: actualizados.riesgoLegal >= 100 || actualizados.presupuesto <= 0,
      pierdeVida: esIncorrecto && !usaAmparo,
      amparoUsado: usaAmparo,
      xpEstimada: xp,
      monedasEstimadas: monedas,
      bonos: bonos,
      veredictoCorrecto: correcto,
      resolucion: resolucion,
    );
  }
}
