import 'package:dio/dio.dart';

import 'almacen_tokens.dart';
import 'configuracion_api.dart';
import 'error_api.dart';
import 'interceptor_autenticacion.dart';

/// Par de clientes `Dio`: [dio] para el API general (con interceptor de auth) y
/// [refreshDio] limpio exclusivamente para `POST /v1/auth/renovar`.
class ClienteApi {
  ClienteApi({
    required this.configuracion,
    required this.almacen,
    required Future<void> Function() onSesionRevocada,
    HttpClientAdapter? adaptador,
  }) : refreshDio = _crearDioBase(configuracion, adaptador: adaptador),
       dio = _crearDioBase(configuracion, adaptador: adaptador) {
    dio.interceptors.add(
      InterceptorAutenticacion(
        dio: dio,
        refreshDio: refreshDio,
        almacen: almacen,
        onSesionRevocada: onSesionRevocada,
      ),
    );
  }

  final ConfiguracionApi configuracion;
  final AlmacenTokens almacen;
  final Dio dio;
  final Dio refreshDio;

  static Dio _crearDioBase(ConfiguracionApi cfg, {HttpClientAdapter? adaptador}) {
    final cliente = Dio(
      BaseOptions(
        baseUrl: cfg.urlBase,
        connectTimeout: cfg.tiempoConexion,
        receiveTimeout: cfg.tiempoRecepcion,
        sendTimeout: cfg.tiempoEnvio,
        headers: const <String, dynamic>{
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        responseType: ResponseType.json,
      ),
    );
    if (adaptador != null) {
      cliente.httpClientAdapter = adaptador;
    }
    return cliente;
  }

  /// Ejecuta una llamada Dio y traduce cualquier [DioException] a [ExcepcionApi].
  Future<T> ejecutar<T>(Future<T> Function() llamada) async {
    try {
      return await llamada();
    } on DioException catch (e) {
      throw ExcepcionApi.desdeDio(e);
    }
  }

  void cerrar() {
    dio.close();
    refreshDio.close();
  }
}
