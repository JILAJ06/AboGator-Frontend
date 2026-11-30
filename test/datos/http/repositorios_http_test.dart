import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:abogator/app/rutas.dart';
import 'package:abogator/core/servicios/servicio_enlaces.dart';
import 'package:abogator/core/servicios/servicio_push.dart';
import 'package:abogator/datos/http/mapeadores_api.dart';
import 'package:abogator/datos/http/repositorio_ajustes_http.dart';
import 'package:abogator/datos/http/repositorio_apelaciones_http.dart';
import 'package:abogator/datos/http/repositorio_autenticacion_http.dart';
import 'package:abogator/datos/http/repositorio_examen_http.dart';
import 'package:abogator/datos/http/repositorio_perfil_http.dart';
import 'package:abogator/datos/http/repositorio_progreso_http.dart';
import 'package:abogator/datos/http/repositorio_respuestas_http.dart';
import 'package:abogator/datos/http/repositorio_tarjetas_http.dart';
import 'package:abogator/datos/local/almacen_paquetes_offline.dart';
import 'package:abogator/datos/mocks/ajustes_en_memoria.dart';
import 'package:abogator/datos/modelos/articulo_tienda.dart';
import 'package:abogator/datos/modelos/examen.dart';
import 'package:abogator/datos/modelos/respuesta_pendiente.dart';
import 'package:abogator/datos/modelos/tarjeta.dart';
import 'package:abogator/datos/modelos/usuario.dart';
import 'package:abogator/datos/red/almacen_tokens.dart';
import 'package:abogator/datos/red/api_abogator.dart';
import 'package:abogator/datos/red/cliente_api.dart';
import 'package:abogator/datos/red/configuracion_api.dart';
import 'package:abogator/datos/red/dtos_api.dart';
import 'package:abogator/datos/red/error_api.dart';
import 'package:abogator/datos/repositorios/repositorio_autenticacion.dart';
import 'package:abogator/datos/repositorios/repositorio_examen.dart';
import 'package:abogator/funciones/acceso/bootstrap_sesion.dart';
import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

class _AdaptadorMock implements HttpClientAdapter {
  _AdaptadorMock(this.onRequest);

  final Future<({int status, Object? body})> Function(RequestOptions options) onRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final r = await onRequest(options);
    final bytes = r.body == null ? const <int>[] : utf8.encode(jsonEncode(r.body));
    return ResponseBody.fromBytes(
      bytes,
      r.status,
      headers: const {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  const cfg = ConfiguracionApi(
    urlBase: 'http://localhost:8000/v1',
    versionAvisoPrivacidad: 'v0-prueba',
    versionTerminos: 'v0-prueba',
  );

  ClienteApi crearCliente(_AdaptadorMock adaptador, {AlmacenTokens? almacen}) => ClienteApi(
    configuracion: cfg,
    almacen: almacen ?? AlmacenTokensEnMemoria(accessToken: 'jwt', refreshToken: 'ref'),
    onSesionRevocada: () async {},
    adaptador: adaptador,
  );

  group('Autenticación HTTP y deep link abogator://restablecer', () {
    test('parsearEnlaceProfundo resuelve abogator://restablecer y abogator://buzon', () {
      expect(
        parsearEnlaceProfundo(Uri.parse('abogator://restablecer?token=tok_123')),
        Rutas.recuperarNuevaCon('tok_123'),
      );
      expect(parsearEnlaceProfundo(Uri.parse('abogator://restablecer')), Rutas.recuperarCaducado);
      expect(
        parsearEnlaceProfundo(Uri.parse('https://app.abogator.mx/restablecer?token=web_9')),
        Rutas.recuperarNuevaCon('web_9'),
      );
      expect(
        parsearEnlaceProfundo(Uri.parse('abogator://buzon/ap-42')),
        Rutas.juicioApelacionDe('ap-42'),
      );
    });

    test('ServicioEnlaces emite enlace inicial y enlaces en caliente', () async {
      final controlador = StreamController<Uri>();
      addTearDown(controlador.close);
      final rutas = <String>[];
      final servicio = ServicioEnlaces(
        enlaceInicial: () async => Uri.parse('abogator://restablecer?token=init_1'),
        flujoEnlaces: () => controlador.stream,
      );
      addTearDown(servicio.cerrar);

      await servicio.iniciar(rutas.add);
      controlador.add(Uri.parse('abogator://restablecer?token=live_2'));
      await Future<void>.delayed(Duration.zero);

      expect(rutas, [Rutas.recuperarNuevaCon('init_1'), Rutas.recuperarNuevaCon('live_2')]);
    });

    test(
      'registro envía exactamente 2 consentimientos y restablecer mapea 400 a caducado',
      () async {
        Map<String, dynamic>? bodyRegistro;
        final cliente = crearCliente(
          _AdaptadorMock((o) async {
            if (o.path == '/auth/registro') {
              bodyRegistro = o.data as Map<String, dynamic>;
              return (
                status: 201,
                body: {'access_token': 'a1', 'refresh_token': 'r1', 'token_type': 'bearer'},
              );
            }
            if (o.path == '/me') {
              return (
                status: 200,
                body: {
                  'id': 'u-1',
                  'nombre': 'Ana',
                  'correo': 'ana@ejemplo.com',
                  'perfil': 'desarrollador',
                  'rol': 'jugador',
                  'estado_cuenta': 'activo',
                  'zona_horaria': 'America/Mexico_City',
                  'nivel': 1,
                  'xp': 0,
                  'monedas': 0,
                  'racha_actual': 0,
                  'racha_maxima': 0,
                  'creado_en': '2026-11-29T06:00:00Z',
                },
              );
            }
            if (o.path == '/auth/restablecer') {
              return (
                status: 400,
                body: {
                  'error': {
                    'codigo': 'PETICION_INVALIDA',
                    'mensaje': 'Token vencido',
                    'detalle': null,
                    'request_id': 'req_1',
                  },
                },
              );
            }
            return (status: 404, body: null);
          }),
          almacen: AlmacenTokensEnMemoria(),
        );
        addTearDown(cliente.cerrar);

        final repo = RepositorioAutenticacionHttp(
          api: ApiAbogator(cliente),
          almacenTokens: cliente.almacen,
          configuracion: cfg,
        );

        final usuario = await repo.registrar(
          nombre: 'Ana',
          correo: 'ana@ejemplo.com',
          contrasena: 'Password1',
          perfil: PerfilUsuario.desarrollador,
          aceptaAvisoPrivacidad: true,
          aceptaTerminos: true,
        );
        expect(usuario.nombre, 'Ana');
        expect(bodyRegistro?['consentimientos'], [
          {'documento': 'aviso_privacidad', 'version': 'v0-prueba'},
          {'documento': 'terminos', 'version': 'v0-prueba'},
        ]);

        await expectLater(
          () => repo.restablecer(token: 'vencido', nueva: 'Password2'),
          throwsA(isA<ExcepcionEnlaceCaducado>()),
        );
      },
    );
  });

  group('Examen Final Online (RepositorioExamenHttp)', () {
    test('rechaza inicio sin conexión y ejecuta flujo completo en línea', () async {
      var conectado = false;
      final cliente = crearCliente(
        _AdaptadorMock((o) async {
          if (o.path == '/modulos/1/sprints') {
            return (
              status: 200,
              body: [
                {
                  'id': 6,
                  'modulo_id': 1,
                  'orden': 6,
                  'es_examen': true,
                  'titulo': 'Examen Final',
                  'objetivo': 'Crisis de 72 h',
                  'estado': 'disponible',
                  'estrellas': 0,
                  'mejor_aciertos': 0,
                  'perfecto': false,
                },
              ],
            );
          }
          if (o.path == '/examenes/6/intentos') {
            return (
              status: 201,
              body: {
                'intento_id': 'ex-1',
                'hp_jefe': 100,
                'vidas': 5,
                'titulo_crisis': 'Brecha de Datos',
                'descripcion_crisis': 'Crisis activa',
                'decision': {
                  'orden': 1,
                  'hora_crisis': 0,
                  'segundos_limite': 17.0,
                  'tarjeta': {
                    'id': 'tar-ex-1',
                    'version': 1,
                    'tipo': 'normal',
                    'categoria': 'privacidad',
                    'personaje_nombre': 'Inspectora Vega',
                    'personaje_rol': 'Jefa',
                    'iniciales': 'IV',
                    'texto': 'Decisión 1',
                    'evidencia': null,
                  },
                },
              },
            );
          }
          if (o.path == '/intentos/ex-1/respuestas') {
            return (
              status: 200,
              body: {
                'resultado': 'correcto',
                'veredicto_correcto': 'ilegal',
                'explicacion': 'Correcto',
                'impacto': {'presupuesto': 0, 'reputacion': 0, 'velocidad': 0, 'riesgo_legal': 0},
                'indicadores': {
                  'presupuesto': 70,
                  'reputacion': 60,
                  'velocidad': 50,
                  'riesgo_legal': 25,
                },
                'recompensa': {'xp': 10, 'monedas': 0, 'bonos': <String>[]},
                'vidas': 5,
                'amparo_usado': false,
                'estado_intento': 'en_curso',
                'siguiente_orden': null,
                'cierre': null,
                'contraargumento': {
                  'replica_jefe': '¿Con qué fundamento?',
                  'fundamentos': [
                    {'id': 11, 'texto': 'Art. 19 LFPDPPP'},
                    {'id': 12, 'texto': 'Política interna'},
                  ],
                  'segundos_limite': 10.0,
                },
                'siguiente_decision': null,
              },
            );
          }
          if (o.path == '/intentos/ex-1/contraargumento') {
            expect((o.data as Map<String, dynamic>)['fundamento_id'], 11);
            return (
              status: 200,
              body: {
                'hp_jefe': 0,
                'vidas': 5,
                'contraargumento_ok': true,
                'siguiente_decision': null,
                'cierre': {
                  'estado': 'completado',
                  'estrellas': 3,
                  'xp_acreditada': 100,
                  'monedas_acreditadas': 60,
                  'indicadores': {
                    'presupuesto': 70,
                    'reputacion': 60,
                    'velocidad': 50,
                    'riesgo_legal': 25,
                  },
                  'insignias_nuevas': ['modulo_aprobado'],
                },
              },
            );
          }
          return (status: 404, body: null);
        }),
      );
      addTearDown(cliente.cerrar);

      final api = ApiAbogator(cliente);
      final repo = RepositorioExamenHttp(
        api: api,
        progreso: RepositorioProgresoHttp(api),
        enLinea: () => conectado,
      );

      await expectLater(
        () => repo.iniciar('1'),
        throwsA(
          isA<ExcepcionExamen>().having(
            (e) => e.motivo,
            'motivo',
            MotivoExcepcionExamen.sinConexion,
          ),
        ),
      );

      conectado = true;
      final intento = await repo.iniciar('1');
      expect(intento.id, 'ex-1');
      expect(intento.hpJefe, 100);

      final rDec = await repo.responderDecision('ex-1', veredicto: Veredicto.ilegal);
      expect(rDec.correcta, isTrue);
      expect(rDec.replica?.texto, '¿Con qué fundamento?');

      final rContra = await repo.responderContraargumento('ex-1', fundamento: 0);
      expect(rContra.correcto, isTrue);
      expect(rContra.danio, 100);
      expect(rContra.estado, EstadoExamen.aprobado);
    });
  });

  group('Sincronización por lotes (POST /v1/sync/respuestas)', () {
    test(
      'divide >50 respuestas en lotes de 50, acota segundos a 999.99 y limpia paquetes cerrados',
      () async {
        final tamanosLote = <int>[];
        double? maxSegundosEnviado;
        final almacen = AlmacenPaquetesEnMemoria();
        await almacen.guardar(
          PaqueteSprintLocal(
            intentoId: 'int-1',
            sprintId: '1',
            claveIntento: 'abc',
            vidas: 5,
            indicadores: const IndicadoresApiDto(
              presupuesto: 70,
              reputacion: 60,
              velocidad: 50,
              riesgoLegal: 25,
            ),
            tarjetas: const [],
            iniciadoEn: DateTime.utc(2026, 11, 29),
          ),
        );

        final cliente = crearCliente(
          _AdaptadorMock((o) async {
            if (o.path == '/sync/respuestas') {
              final lista = (o.data as Map<String, dynamic>)['respuestas'] as List<dynamic>;
              tamanosLote.add(lista.length);
              for (final item in lista) {
                final s = ((item as Map<String, dynamic>)['segundos'] as num).toDouble();
                if (maxSegundosEnviado == null || s > maxSegundosEnviado!) {
                  maxSegundosEnviado = s;
                }
              }
              return (
                status: 200,
                body: {
                  'resultados': [
                    for (final item in lista)
                      {
                        'id': (item as Map<String, dynamic>)['id'],
                        'estado': 'aplicada',
                        'resultado': 'correcto',
                        'motivo': null,
                      },
                  ],
                  'jugador': {
                    'vidas': 5,
                    'monedas': 60,
                    'xp': 120,
                    'nivel': 2,
                    'racha_actual': 1,
                    'amparo_activo': false,
                  },
                  'intentos': [
                    {
                      'id': 'int-1',
                      'estado': 'completado',
                      'indicadores': {
                        'presupuesto': 70,
                        'reputacion': 60,
                        'velocidad': 50,
                        'riesgo_legal': 25,
                      },
                      'cierre': null,
                    },
                  ],
                },
              );
            }
            return (status: 404, body: null);
          }),
        );
        addTearDown(cliente.cerrar);

        final repo = RepositorioRespuestasHttp(api: ApiAbogator(cliente), almacenPaquetes: almacen);

        final pendientes = List.generate(
          55,
          (i) => RespuestaPendiente(
            id: 'resp-$i',
            sprintId: '1',
            tarjetaId: 'tar-$i',
            veredicto: Veredicto.ilegal,
            intentoId: 'int-1',
            segundos: 1500.0,
            respondidaEn: DateTime.utc(2026, 11, 29, 6, 0, i),
          ),
        );

        final aceptados = await repo.enviarRespuestas(pendientes);
        expect(tamanosLote, [50, 5]);
        expect(maxSegundosEnviado, 999.99);
        expect(aceptados, hasLength(55));
        expect(await almacen.obtenerPorIntento('int-1'), isNull);
      },
    );
  });

  group('Firebase Push (ServicioPushFirebase)', () {
    test('registra token inicial y re-registra automáticamente en onTokenRefresh', () async {
      final registrados = <Map<String, dynamic>>[];
      final rotaciones = StreamController<String>();
      addTearDown(rotaciones.close);

      final cliente = crearCliente(
        _AdaptadorMock((o) async {
          if (o.path == '/me/dispositivos') {
            registrados.add(o.data as Map<String, dynamic>);
            return (status: 201, body: {'id': 'disp-1', 'plataforma': 'android', 'activo': true});
          }
          return (status: 404, body: null);
        }),
      );
      addTearDown(cliente.cerrar);

      final push = ServicioPushFirebase(
        api: ApiAbogator(cliente),
        inicializarFirebase: () async => true,
        pedirPermiso: () async => AuthorizationStatus.authorized,
        obtenerToken: () async => 'fcm-token-1',
        flujoRotacionToken: () => rotaciones.stream,
        plataforma: () => 'android',
      );
      addTearDown(push.cerrar);

      await push.inicializarTrasLogin();
      rotaciones.add('fcm-token-2');
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(registrados, [
        {'plataforma': 'android', 'token': 'fcm-token-1'},
        {'plataforma': 'android', 'token': 'fcm-token-2'},
      ]);
      expect(
        ServicioPushFirebase.rutaDesdeMensajePush(const {'apelacion_id': 'ap-9'}),
        Rutas.juicioApelacionDe('ap-9'),
      );
    });
  });

  group('Comodines remotos, IDs de opciones y 409 INTENTO_EN_CURSO', () {
    test('tarjetaDesdePaquete habilita comodinesRemotos y conserva idsOpciones del backend', () {
      const paqueteTarjeta = PaqueteTarjetaDto(
        orden: 1,
        tarjetaId: 'tar-1',
        version: 1,
        tipo: 'normal',
        categoria: 'privacidad',
        personajeNombre: 'Ana',
        personajeRol: 'PM',
        iniciales: 'AN',
        texto: 'Caso de prueba',
        evidencia: null,
        microPregunta: MicroPreguntaPublicaDto(
          tipo: 'por_que',
          enunciado: '¿Por qué?',
          opciones: [
            OpcionMicroPreguntaDto(id: 10, texto: 'Primera'),
            OpcionMicroPreguntaDto(id: 20, texto: 'Segunda'),
          ],
        ),
        resolucionCifrada: 'cifrada',
      );
      const resolucion = ResolucionDescifradaDto(
        veredictos: {
          'ilegal': ResolucionVeredictoDto(
            resultado: 'correcto',
            dPresupuesto: 0,
            dReputacion: 5,
            dVelocidad: 0,
            dRiesgo: -10,
          ),
        },
        explicacion: 'Explicación',
        opcionCorrectaMicroPregunta: 20,
      );

      final tarjeta = MapeadoresApi.tarjetaDesdePaquete(paqueteTarjeta, resolucion);
      expect(tarjeta.aplicaLupa, isTrue);
      expect(tarjeta.aplicaAbogado, isTrue);
      expect(tarjeta.microPregunta?.indiceCorrecto, 1);
      expect(tarjeta.microPregunta?.idDeOpcion(0), 10);
      expect(tarjeta.microPregunta?.idDeOpcion(1), 20);
    });

    test(
      '409 INTENTO_EN_CURSO de otro sprint propaga ExcepcionApi y abandonarIntento lo cierra',
      () async {
        var abandonado = false;
        final cliente = crearCliente(
          _AdaptadorMock((o) async {
            if (o.path == '/sprints/2/intentos') {
              return (
                status: 409,
                body: {
                  'error': {
                    'codigo': 'INTENTO_EN_CURSO',
                    'mensaje': 'Ya tienes un intento en curso.',
                    'detalle': {'intento_id': 'int-otro'},
                    'request_id': 'req_409',
                  },
                },
              );
            }
            if (o.path == '/intentos/int-otro') {
              return (
                status: 200,
                body: {
                  'id': 'int-otro',
                  'sprint_id': 1,
                  'tipo': 'sprint',
                  'estado': 'en_curso',
                  'vidas': 5,
                  'indicadores': {
                    'presupuesto': 70,
                    'reputacion': 60,
                    'velocidad': 50,
                    'riesgo_legal': 25,
                  },
                  'respuestas_completadas': 2,
                  'total_tarjetas': 10,
                  'xp_ganada': 20,
                  'monedas_ganadas': 10,
                  'clave_intento': 'abc',
                },
              );
            }
            if (o.path == '/intentos/int-otro/abandonar') {
              abandonado = true;
              return (
                status: 200,
                body: {'id': 'int-otro', 'estado': 'abandonado', 'mensaje': 'Abandonado'},
              );
            }
            if (o.path == '/intentos/int-otro/comodines') {
              return (
                status: 200,
                body: {
                  'comodin': 'lupa',
                  'efecto': {
                    'palabras_trampa': ['sin aviso'],
                  },
                  'inventario': {'lupa': 1, 'abogado': 1, 'amparo': 0, 'congelar_racha': 0},
                  'amparo_activo': false,
                },
              );
            }
            return (status: 404, body: null);
          }),
        );
        addTearDown(cliente.cerrar);

        final repo = RepositorioTarjetasHttp(
          api: ApiAbogator(cliente),
          almacenPaquetes: AlmacenPaquetesEnMemoria(),
          enLinea: () => true,
        );

        await expectLater(
          () => repo.obtenerOPedirPaquete('2'),
          throwsA(
            isA<ExcepcionApi>()
                .having((e) => e.codigo, 'codigo', CodigoErrorApi.intentoEnCurso)
                .having((e) => e.intentoIdEnCurso, 'intentoIdEnCurso', 'int-otro'),
          ),
        );

        final comodin = await repo.usarComodin(
          intentoId: 'int-otro',
          comodin: Comodin.lupaAuditor,
          tarjetaOrden: 1,
        );
        expect(comodin.palabrasTrampa, ['sin aviso']);
        expect(comodin.inventario.lupa, 1);

        await repo.abandonarIntento('int-otro');
        expect(abandonado, isTrue);
      },
    );
  });

  group('Paso 4: Preferencias (GET/PUT /v1/me/preferencias) y zona horaria (PATCH /v1/me)', () {
    test('sincronizarZonaHoraria envía PATCH /v1/me solo cuando la zona IANA difiere', () async {
      final patches = <Map<String, dynamic>>[];
      final cliente = crearCliente(
        _AdaptadorMock((o) async {
          if (o.path == '/me' && o.method == 'GET') {
            return (
              status: 200,
              body: {
                'id': 'u-1',
                'nombre': 'Ana',
                'correo': 'ana@ejemplo.com',
                'perfil': 'desarrollador',
                'rol': 'jugador',
                'estado_cuenta': 'activo',
                'zona_horaria': 'America/Mexico_City',
                'nivel': 1,
                'xp': 0,
                'monedas': 0,
                'racha_actual': 0,
                'racha_maxima': 0,
                'creado_en': '2026-11-29T06:00:00Z',
              },
            );
          }
          if (o.path == '/me' && o.method == 'PATCH') {
            final body = o.data as Map<String, dynamic>;
            patches.add(body);
            return (
              status: 200,
              body: {
                'id': 'u-1',
                'nombre': 'Ana',
                'correo': 'ana@ejemplo.com',
                'perfil': 'desarrollador',
                'rol': 'jugador',
                'estado_cuenta': 'activo',
                'zona_horaria': body['zona_horaria'],
                'nivel': 1,
                'xp': 0,
                'monedas': 0,
                'racha_actual': 0,
                'racha_maxima': 0,
                'creado_en': '2026-11-29T06:00:00Z',
              },
            );
          }
          return (status: 404, body: null);
        }),
      );
      addTearDown(cliente.cerrar);

      final api = ApiAbogator(cliente);
      final igual = await sincronizarZonaHoraria(
        api,
        obtenerZonaLocal: () async => 'America/Mexico_City',
      );
      expect(igual.zonaHoraria, 'America/Mexico_City');
      expect(patches, isEmpty);

      final actualizada = await sincronizarZonaHoraria(
        api,
        obtenerZonaLocal: () async => 'America/Monterrey',
      );
      expect(actualizada.zonaHoraria, 'America/Monterrey');
      expect(patches, [
        {'zona_horaria': 'America/Monterrey'},
      ]);
    });

    test(
      'RepositorioAjustesHttp restaura GET /me/preferencias y envía objeto completo en PUT',
      () async {
        Map<String, dynamic>? ultimoPut;
        final cliente = crearCliente(
          _AdaptadorMock((o) async {
            if (o.path == '/me/preferencias' && o.method == 'GET') {
              return (
                status: 200,
                body: {
                  'modo_oscuro': true,
                  'escala_texto': 1.4,
                  'etiquetas_lector': false,
                  'botones_en_lugar_de_deslizar': true,
                  'haptica': false,
                  'tiempo_extendido': true,
                  'reducir_animaciones': true,
                  'notif_racha': true,
                  'notif_apelaciones': false,
                  'notif_vidas': true,
                },
              );
            }
            if (o.path == '/me/preferencias' && o.method == 'PUT') {
              ultimoPut = o.data as Map<String, dynamic>;
              return (status: 200, body: ultimoPut);
            }
            return (status: 404, body: null);
          }),
        );
        addTearDown(cliente.cerrar);

        final repo = RepositorioAjustesHttp(
          local: AjustesEnMemoria(),
          api: ApiAbogator(cliente),
          tieneSesion: () => true,
        );

        final sinc = await repo.sincronizarDesdeServidor();
        expect(sinc.ajustes.modoTema, ThemeMode.dark);
        expect(sinc.ajustes.escalaTexto, 140);
        expect(sinc.ajustes.soloBotones, isTrue);
        expect(sinc.ajustes.tiempoExtendido, isTrue);
        expect(sinc.ajustes.reducirAnimaciones, isTrue);

        await repo.guardar(sinc.ajustes.copyWith(escalaTexto: 160));
        expect(ultimoPut, isNotNull);
        expect(ultimoPut!.keys, hasLength(10));
        expect(ultimoPut!['escala_texto'], 1.6);
        expect(ultimoPut!['modo_oscuro'], isTrue);
        expect(ultimoPut!['tiempo_extendido'], isTrue);
      },
    );
  });

  group('Paso 5: Pausa/Reanudar examen (409 PAUSA_AGOTADA), Apelaciones y ARCO', () {
    test('reanudarConDetalle devuelve segundos_restantes y 409 PAUSA_AGOTADA se mapea', () async {
      var segundoLlamado = false;
      final cliente = crearCliente(
        _AdaptadorMock((o) async {
          if (o.path == '/intentos/ex-1/reanudar') {
            if (!segundoLlamado) {
              segundoLlamado = true;
              return (
                status: 200,
                body: {
                  'pausado': false,
                  'segundos_restantes': 11.5,
                  'decision': {
                    'orden': 2,
                    'hora_crisis': 6,
                    'segundos_limite': 22.0,
                    'tarjeta': {
                      'id': 'tar-ex-2',
                      'version': 1,
                      'categoria': 'datos',
                      'personaje_nombre': 'Inspectora',
                      'personaje_rol': 'INAI',
                      'iniciales': 'IN',
                      'texto': 'Notificación en 72 horas.',
                    },
                  },
                },
              );
            }
            return (
              status: 409,
              body: {
                'error': {
                  'codigo': 'PAUSA_AGOTADA',
                  'mensaje': 'Se excedió el máximo de 15 minutos en pausa.',
                  'request_id': 'req_pausa',
                },
              },
            );
          }
          return (status: 404, body: null);
        }),
      );
      addTearDown(cliente.cerrar);

      final api = ApiAbogator(cliente);
      final repo = RepositorioExamenHttp(
        api: api,
        progreso: RepositorioProgresoHttp(api),
        enLinea: () => true,
      );

      final detalle = await repo.reanudarConDetalle('ex-1');
      expect(detalle.pausado, isFalse);
      expect(detalle.segundosRestantes, 11.5);
      final decision = MapeadoresApi.decisionCrisisDesdeDto(
        detalle.decision,
        segundosRestantes: detalle.segundosRestantes,
      );
      expect(decision.limite, const Duration(milliseconds: 9500));

      await expectLater(
        () => repo.reanudarConDetalle('ex-1'),
        throwsA(
          isA<ExcepcionExamen>().having(
            (e) => e.motivo,
            'motivo',
            MotivoExcepcionExamen.pausaAgotada,
          ),
        ),
      );
    });

    test('RepositorioApelacionesHttp pide detalle solo de vencidas y nunca de proximas', () async {
      final detallesPedidos = <String>[];
      final cliente = crearCliente(
        _AdaptadorMock((o) async {
          if (o.path == '/apelaciones') {
            return (
              status: 200,
              body: {
                'vencidas': [
                  {
                    'id': 'ap-vencida',
                    'tarjeta_id': 't-1',
                    'tarjeta_version': 1,
                    'etapa': 1,
                    'proxima_revision': '2026-11-28T10:00:00Z',
                    'estado': 'pendiente',
                  },
                ],
                'proximas': [
                  {
                    'id': 'ap-futura',
                    'tarjeta_id': 't-2',
                    'tarjeta_version': 1,
                    'etapa': 2,
                    'proxima_revision': '2026-12-05T10:00:00Z',
                    'estado': 'pendiente',
                  },
                ],
              },
            );
          }
          if (o.path.startsWith('/apelaciones/')) {
            final id = o.path.replaceFirst('/apelaciones/', '');
            detallesPedidos.add(id);
            return (
              status: 200,
              body: {
                'id': id,
                'etapa': 1,
                'tarjeta_id': 't-1',
                'tarjeta_version': 1,
                'texto': 'Caso vencido listo para juicio.',
                'categoria': 'datos',
                'personaje_nombre': 'Luis',
                'personaje_rol': 'CTO',
                'iniciales': 'LU',
              },
            );
          }
          return (status: 404, body: null);
        }),
      );
      addTearDown(cliente.cerrar);

      final repo = RepositorioApelacionesHttp(
        api: ApiAbogator(cliente),
        ahora: () => DateTime.utc(2026, 11, 29, 12),
      );
      final buzon = await repo.obtenerBuzon();

      expect(detallesPedidos, ['ap-vencida']);
      expect(buzon.deHoy.map((a) => a.id), ['ap-vencida']);
      expect(buzon.total, 2);
    });

    test('ARCO (GET /v1/me/datos, DELETE /v1/me) y Perfil con movimientos', () async {
      var eliminada = false;
      final cliente = crearCliente(
        _AdaptadorMock((o) async {
          if (o.path == '/me/datos' && o.method == 'GET') {
            return (
              status: 200,
              body: {
                'id': 'u-arco',
                'nombre': 'Sofía',
                'correo': 'sofia@ejemplo.com',
                'perfil': 'legal',
                'zona_horaria': 'America/Mexico_City',
                'creado_en': '2026-11-01T00:00:00Z',
                'consentimientos': [
                  {'tipo': 'aviso_privacidad', 'version': 'v0-prueba'},
                ],
                'dispositivos_push': <Map<String, dynamic>>[],
              },
            );
          }
          if (o.path == '/me' && o.method == 'DELETE') {
            eliminada = true;
            return (status: 204, body: null);
          }
          if (o.path == '/me/movimientos') {
            return (
              status: 200,
              body: {
                'items': [
                  {
                    'id': 1,
                    'recurso': 'monedas',
                    'cantidad': 15,
                    'saldo_resultante': 15,
                    'motivo': 'reto_diario',
                    'detalle': null,
                    'creado_en': '2026-11-29T12:00:00Z',
                  },
                ],
                'total': 1,
                'pagina': 1,
                'por_pagina': 20,
              },
            );
          }
          return (status: 404, body: null);
        }),
      );
      addTearDown(cliente.cerrar);

      final api = ApiAbogator(cliente);
      final datos = await api.exportarDatosPersonales();
      expect(datos.correo, 'sofia@ejemplo.com');
      expect(datos.consentimientos, hasLength(1));

      final repoPerfil = RepositorioPerfilHttp(api);
      final movs = await repoPerfil.obtenerMovimientos();
      expect(movs.items.single.motivo, 'reto_diario');

      await api.eliminarMe();
      expect(eliminada, isTrue);
    });
  });
}
