import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:abogator/datos/red/almacen_tokens.dart';
import 'package:abogator/datos/red/cliente_api.dart';
import 'package:abogator/datos/red/configuracion_api.dart';
import 'package:abogator/datos/red/error_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _HandlerHttp =
    Future<({int status, Object? body, Map<String, List<String>> headers})> Function(
      RequestOptions options,
    );

class _AdaptadorFalso implements HttpClientAdapter {
  _AdaptadorFalso(this._handler);

  final _HandlerHttp _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final res = await _handler(options);
    final bytes = res.body == null ? const <int>[] : utf8.encode(jsonEncode(res.body));
    return ResponseBody.fromBytes(
      bytes,
      res.status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
        ...res.headers,
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  const cfg = ConfiguracionApi(
    urlBase: 'https://abogator-api-production.up.railway.app/v1',
    versionAvisoPrivacidad: 'v0-prueba',
    versionTerminos: 'v0-prueba',
  );

  test('kApiBaseUrl apunta por defecto a Railway producción HTTPS', () {
    expect(kApiBaseUrl, 'https://abogator-api-production.up.railway.app/v1');
    expect(
      ConfiguracionApi.desdeEntorno().urlBase,
      'https://abogator-api-production.up.railway.app/v1',
    );
  });

  group('InterceptorAutenticacion (Dio + mutex single-flight)', () {
    test(
      '4 peticiones paralelas con 401 TOKEN_EXPIRADO solo llaman /auth/renovar UNA vez',
      () async {
        final almacen = AlmacenTokensEnMemoria(
          accessToken: 'access-expirado',
          refreshToken: 'refresh-inicial-64hex',
        );
        var llamadasRefresh = 0;
        var sesionRevocada = false;

        final adaptador = _AdaptadorFalso((options) async {
          expect(options.headers['X-Request-ID'], startsWith('fl_'));

          if (options.path == '/auth/renovar') {
            llamadasRefresh++;
            // Simula latencia de red mientras llegan más 401.
            await Future<void>.delayed(const Duration(milliseconds: 20));
            expect(
              (options.data as Map<String, dynamic>)['refresh_token'],
              'refresh-inicial-64hex',
            );
            return (
              status: 200,
              body: {
                'access_token': 'access-nuevo',
                'refresh_token': 'refresh-rotado',
                'token_type': 'bearer',
              },
              headers: const <String, List<String>>{},
            );
          }

          if (options.headers['Authorization'] == 'Bearer access-expirado') {
            return (
              status: 401,
              body: {
                'error': {
                  'codigo': 'TOKEN_EXPIRADO',
                  'mensaje': 'El token ha expirado.',
                  'detalle': null,
                  'request_id': 'req_12345678',
                },
              },
              headers: const <String, List<String>>{},
            );
          }

          expect(options.headers['Authorization'], 'Bearer access-nuevo');
          return (
            status: 200,
            body: {'ruta': options.path, 'ok': true},
            headers: const <String, List<String>>{},
          );
        });

        final cliente = ClienteApi(
          configuracion: cfg,
          almacen: almacen,
          onSesionRevocada: () async => sesionRevocada = true,
          adaptador: adaptador,
        );
        addTearDown(cliente.cerrar);

        final respuestas = await Future.wait([
          cliente.dio.get<Map<String, dynamic>>('/me'),
          cliente.dio.get<Map<String, dynamic>>('/me/estado'),
          cliente.dio.get<Map<String, dynamic>>('/modulos'),
          cliente.dio.get<Map<String, dynamic>>('/retos/hoy'),
        ]);

        expect(llamadasRefresh, 1);
        expect(sesionRevocada, isFalse);
        expect(respuestas.every((r) => r.statusCode == 200), isTrue);
        expect(await almacen.leerAccessToken(), 'access-nuevo');
        expect(await almacen.leerRefreshToken(), 'refresh-rotado');
      },
    );

    test('si /auth/renovar falla limpia tokens e invoca onSesionRevocada', () async {
      final almacen = AlmacenTokensEnMemoria(
        accessToken: 'access-expirado',
        refreshToken: 'refresh-revocado',
      );
      var sesionRevocada = false;

      final adaptador = _AdaptadorFalso((options) async {
        if (options.path == '/auth/renovar') {
          return (
            status: 401,
            body: {
              'error': {
                'codigo': 'NO_AUTENTICADO',
                'mensaje': 'Autenticación requerida.',
                'detalle': null,
                'request_id': 'req_revocado',
              },
            },
            headers: const <String, List<String>>{},
          );
        }
        return (
          status: 401,
          body: {
            'error': {
              'codigo': 'TOKEN_EXPIRADO',
              'mensaje': 'El token ha expirado.',
              'detalle': null,
              'request_id': 'req_expirado',
            },
          },
          headers: const <String, List<String>>{},
        );
      });

      final cliente = ClienteApi(
        configuracion: cfg,
        almacen: almacen,
        onSesionRevocada: () async => sesionRevocada = true,
        adaptador: adaptador,
      );
      addTearDown(cliente.cerrar);

      await expectLater(
        () => cliente.ejecutar(() => cliente.dio.get<Map<String, dynamic>>('/me')),
        throwsA(
          isA<ExcepcionApi>().having((e) => e.codigo, 'codigo', CodigoErrorApi.tokenExpirado),
        ),
      );
      expect(sesionRevocada, isTrue);
      expect(await almacen.leerAccessToken(), isNull);
      expect(await almacen.leerRefreshToken(), isNull);
    });

    test(
      'extra auth=false omite Authorization y ExcepcionApi parsea 429 con Retry-After',
      () async {
        final almacen = AlmacenTokensEnMemoria(accessToken: 'token-secreto');
        final adaptador = _AdaptadorFalso((options) async {
          expect(options.headers.containsKey('Authorization'), isFalse);
          return (
            status: 429,
            body: {
              'error': {
                'codigo': 'DEMASIADAS_PETICIONES',
                'mensaje': 'Demasiadas peticiones. Intenta más tarde.',
                'detalle': {'retry_after': 45},
                'request_id': 'req_rl000001',
              },
            },
            headers: const {
              'retry-after': ['45'],
            },
          );
        });

        final cliente = ClienteApi(
          configuracion: cfg,
          almacen: almacen,
          onSesionRevocada: () async {},
          adaptador: adaptador,
        );
        addTearDown(cliente.cerrar);

        await expectLater(
          () => cliente.ejecutar(
            () => cliente.dio.post<Map<String, dynamic>>(
              '/auth/login',
              data: {'correo': 'a@b.com', 'contrasena': 'x'},
              options: Options(extra: const {'auth': false}),
            ),
          ),
          throwsA(
            isA<ExcepcionApi>()
                .having((e) => e.estadoHttp, 'estadoHttp', 429)
                .having((e) => e.codigo, 'codigo', CodigoErrorApi.demasiadasPeticiones)
                .having((e) => e.retryAfterSegundos, 'retryAfterSegundos', 45)
                .having((e) => e.requestId, 'requestId', 'req_rl000001'),
          ),
        );
      },
    );
  });
}
