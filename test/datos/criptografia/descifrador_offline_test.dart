import 'dart:convert';
import 'dart:io';

import 'package:abogator/datos/criptografia/descifrador_offline.dart';
import 'package:abogator/datos/local/almacen_paquetes_offline.dart';
import 'package:abogator/datos/local/base_local.dart';
import 'package:abogator/datos/modelos/estado_startup.dart';
import 'package:abogator/datos/modelos/tarjeta.dart';
import 'package:abogator/datos/red/dtos_api.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Simula el cifrado exacto del backend (`app/core/security.py`):
/// `Base64( nonce[12] || ciphertext || tag[16] )` con AES-256-GCM y AAD `intentoId:tarjetaId`.
Future<String> cifrarComoBackend({
  required List<int> clave32,
  required String intentoId,
  required String tarjetaId,
  required Map<String, dynamic> resolucion,
}) async {
  final alg = AesGcm.with256bits();
  final nonce = List<int>.generate(12, (i) => i + 1);
  final box = await alg.encrypt(
    utf8.encode(jsonEncode(resolucion)),
    secretKey: SecretKey(clave32),
    nonce: nonce,
    aad: utf8.encode('$intentoId:$tarjetaId'),
  );
  final blob = <int>[...box.nonce, ...box.cipherText, ...box.mac.bytes];
  return base64Encode(blob);
}

void main() {
  final clave32 = List<int>.generate(32, (i) => (i * 7 + 13) % 256);
  final claveB64 = base64Encode(clave32);
  const intentoId = '11111111-2222-4333-8444-555555555555';
  const tarjetaId = 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee';

  final resolucionEjemplo = <String, dynamic>{
    'veredictos': {
      'legal': {
        'resultado': 'incorrecto',
        'd_presupuesto': 0,
        'd_reputacion': -5,
        'd_velocidad': 10,
        'd_riesgo': 80,
      },
      'ilegal': {
        'resultado': 'correcto',
        'd_presupuesto': -5,
        'd_reputacion': 5,
        'd_velocidad': -10,
        'd_riesgo': -20,
      },
      'condicional': {
        'resultado': 'parcial',
        'd_presupuesto': 0,
        'd_reputacion': 0,
        'd_velocidad': 0,
        'd_riesgo': 5,
      },
      'escalar': {
        'resultado': 'incorrecto',
        'd_presupuesto': -10,
        'd_reputacion': 0,
        'd_velocidad': -5,
        'd_riesgo': 0,
      },
    },
    'explicacion': 'Viola el consentimiento informado según LFPDPPP.',
    'lineas_infractoras': [2],
    'opcion_correcta_micro_pregunta': 1,
  };

  group('AES-256-GCM offline en sprints', () {
    test(
      'descifra resolucion_cifrada con formato nonce(12) || ciphertext || tag(16) y AAD',
      () async {
        final cifrada = await cifrarComoBackend(
          clave32: clave32,
          intentoId: intentoId,
          tarjetaId: tarjetaId,
          resolucion: resolucionEjemplo,
        );

        final descifrada = await descifrarResolucionOffline(
          claveIntentoB64: claveB64,
          intentoId: intentoId,
          tarjetaId: tarjetaId,
          resolucionCifradaB64: cifrada,
        );

        expect(descifrada.explicacion, 'Viola el consentimiento informado según LFPDPPP.');
        expect(descifrada.lineasInfractoras, [2]);
        expect(descifrada.opcionCorrectaMicroPregunta, 1);
        expect(descifrada.veredictos['ilegal']?.resultado, 'correcto');
        expect(descifrada.veredictos['ilegal']?.dRiesgo, -20);
      },
    );

    test('falla autenticación GCM si cambia el AAD (intentoId o tarjetaId)', () async {
      final cifrada = await cifrarComoBackend(
        clave32: clave32,
        intentoId: intentoId,
        tarjetaId: tarjetaId,
        resolucion: resolucionEjemplo,
      );

      await expectLater(
        () => descifrarResolucionOffline(
          claveIntentoB64: claveB64,
          intentoId: intentoId,
          tarjetaId: 'ffffffff-bbbb-4ccc-8ddd-eeeeeeeeeeee',
          resolucionCifradaB64: cifrada,
        ),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
    });

    test('EvaluadorSprintOffline calcula bonos, acota indicadores y detecta quiebra', () async {
      final cifrada = await cifrarComoBackend(
        clave32: clave32,
        intentoId: intentoId,
        tarjetaId: tarjetaId,
        resolucion: resolucionEjemplo,
      );

      final tarjeta = PaqueteTarjetaDto(
        orden: 1,
        tarjetaId: tarjetaId,
        version: 1,
        tipo: 'evidencia',
        categoria: 'privacidad',
        personajeNombre: 'Carlos Ruiz',
        personajeRol: 'Tech Lead',
        iniciales: 'CR',
        texto: 'Registrar pulsaciones sin aviso.',
        evidencia: const EvidenciaPublicaDto(
          formato: 'codigo',
          nombreArchivo: 'tracker.js',
          contenidoTexto: 'line1\nrecordKeys()\nline3',
        ),
        microPregunta: const MicroPreguntaPublicaDto(
          tipo: 'por_que',
          enunciado: '¿Por qué?',
          opciones: [
            OpcionMicroPreguntaDto(id: 1, texto: 'Sin consentimiento'),
            OpcionMicroPreguntaDto(id: 2, texto: 'Más RAM'),
          ],
        ),
        resolucionCifrada: cifrada,
      );

      const estadoInicial = EstadoStartup(
        presupuesto: 70,
        reputacion: 60,
        velocidad: 50,
        riesgoLegal: 25,
      );

      final acierto = await EvaluadorSprintOffline.evaluar(
        claveIntentoB64: claveB64,
        intentoId: intentoId,
        tarjeta: tarjeta,
        veredicto: Veredicto.ilegal,
        estadoActual: estadoInicial,
        amparoActivo: false,
        porQueOpcionId: 1,
        lineasSubrayadas: [2],
      );
      expect(acierto.resultado, 'correcto');
      expect(acierto.xpEstimada, 20); // 10 base + 5 por_que + 5 evidencia
      expect(acierto.monedasEstimadas, 5);
      expect(acierto.bonos, ['por_que', 'evidencia']);
      expect(acierto.indicadoresActualizados.riesgoLegal, 5);
      expect(acierto.quebrada, isFalse);

      final quiebraConAmparo = await EvaluadorSprintOffline.evaluar(
        claveIntentoB64: claveB64,
        intentoId: intentoId,
        tarjeta: tarjeta,
        veredicto: Veredicto.legal,
        estadoActual: estadoInicial,
        amparoActivo: true,
      );
      expect(quiebraConAmparo.resultado, 'incorrecto');
      expect(quiebraConAmparo.amparoUsado, isTrue);
      expect(quiebraConAmparo.pierdeVida, isFalse);
      expect(quiebraConAmparo.indicadoresActualizados.riesgoLegal, 100);
      expect(quiebraConAmparo.quebrada, isTrue);
    });

    test('AlmacenPaquetesSqlite persiste paquetes cifrados al cerrar y reabrir SQLite', () async {
      sqfliteFfiInit();
      final carpeta = await Directory.systemTemp.createTemp('abogator_pkg_');
      addTearDown(() => carpeta.delete(recursive: true));
      final ruta = '${carpeta.path}${Platform.pathSeparator}${BaseLocal.nombre}';

      final paquete = PaqueteSprintLocal(
        intentoId: intentoId,
        sprintId: '1',
        claveIntento: claveB64,
        vidas: 5,
        indicadores: const IndicadoresApiDto(
          presupuesto: 70,
          reputacion: 60,
          velocidad: 50,
          riesgoLegal: 25,
        ),
        tarjetas: const [],
        iniciadoEn: DateTime.utc(2026, 11, 29, 6),
      );

      final b1 = BaseLocal(fabrica: databaseFactoryFfi, ruta: ruta);
      await AlmacenPaquetesSqlite(b1).guardar(paquete);
      await b1.cerrar();

      final b2 = BaseLocal(fabrica: databaseFactoryFfi, ruta: ruta);
      addTearDown(b2.cerrar);
      final recuperado = await AlmacenPaquetesSqlite(b2).obtenerPorIntento(intentoId);
      expect(recuperado, isNotNull);
      expect(recuperado!.claveIntento, claveB64);
      expect(recuperado.sprintId, '1');
      expect(recuperado.indicadores.presupuesto, 70);
    });
  });
}
