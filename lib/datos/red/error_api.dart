import 'package:dio/dio.dart';

/// Catálogo exacto de códigos de error (`error.codigo`) del backend AboGator.
enum CodigoErrorApi {
  validacion('VALIDACION'),
  peticionInvalida('PETICION_INVALIDA'),
  noAutenticado('NO_AUTENTICADO'),
  tokenExpirado('TOKEN_EXPIRADO'),
  credencialesInvalidas('CREDENCIALES_INVALIDAS'),
  sinVidas('SIN_VIDAS'),
  sprintBloqueado('SPRINT_BLOQUEADO'),
  sinPermiso('SIN_PERMISO'),
  pausaNoPermitida('PAUSA_NO_PERMITIDA'),
  noEncontrado('NO_ENCONTRADO'),
  intentoEnCurso('INTENTO_EN_CURSO'),
  intentoCerrado('INTENTO_CERRADO'),
  yaRespondida('YA_RESPONDIDA'),
  emailEnUso('EMAIL_EN_USO'),
  comodinYaUsado('COMODIN_YA_USADO'),
  saldoInsuficiente('SALDO_INSUFICIENTE'),
  pausaAgotada('PAUSA_AGOTADA'),
  demasiadasPeticiones('DEMASIADAS_PETICIONES'),
  errorInterno('ERROR_INTERNO'),
  sinConexion('SIN_CONEXION'),
  desconocido('DESCONOCIDO');

  const CodigoErrorApi(this.valor);

  final String valor;

  static CodigoErrorApi desdeCadena(String? valor) {
    if (valor == null) return CodigoErrorApi.desconocido;
    for (final codigo in CodigoErrorApi.values) {
      if (codigo.valor == valor) return codigo;
    }
    return CodigoErrorApi.desconocido;
  }
}

/// Detalle de un campo inválido en respuestas `422 VALIDACION`.
class ErrorCampoApi {
  const ErrorCampoApi({required this.campo, required this.error});

  final String campo;
  final String error;

  factory ErrorCampoApi.fromJson(Map<String, dynamic> json) => ErrorCampoApi(
    campo: json['campo']?.toString() ?? '',
    error: json['error']?.toString() ?? '',
  );
}

/// Excepción tipada para el sobre de error uniforme del backend:
/// `{ "error": { "codigo", "mensaje", "detalle", "request_id" } }`.
class ExcepcionApi implements Exception {
  const ExcepcionApi({
    required this.estadoHttp,
    required this.codigo,
    required this.mensaje,
    this.detalle,
    this.requestId = '',
    this.retryAfterSegundos,
    this.esErrorRed = false,
  });

  final int estadoHttp;
  final CodigoErrorApi codigo;
  final String mensaje;
  final Map<String, dynamic>? detalle;
  final String requestId;
  final int? retryAfterSegundos;
  final bool esErrorRed;

  /// Motivo estructurado en `detalle.motivo` (p. ej. `sprints_previos_incompletos`).
  String? get motivo => detalle?['motivo'] as String?;

  /// UUID del intento activo en `409 INTENTO_EN_CURSO`.
  String? get intentoIdEnCurso => detalle?['intento_id'] as String?;

  /// Timestamp ISO-8601 en `403 SIN_VIDAS`.
  DateTime? get proximaVidaEn {
    final raw = detalle?['proxima_vida_en'] as String?;
    return raw == null ? null : DateTime.tryParse(raw)?.toUtc();
  }

  /// Campos inválidos en `422 VALIDACION`.
  List<ErrorCampoApi> get camposValidacion {
    final raw = detalle?['campos'];
    if (raw is! List<dynamic>) return const [];
    return [
      for (final item in raw)
        if (item is Map<String, dynamic>) ErrorCampoApi.fromJson(item),
    ];
  }

  /// Convierte un [DioException] en [ExcepcionApi] sin filtrar tokens ni secretos.
  factory ExcepcionApi.desdeDio(DioException error) {
    final respuesta = error.response;
    if (respuesta == null) {
      final esRed =
          error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout;
      return ExcepcionApi(
        estadoHttp: 0,
        codigo: esRed ? CodigoErrorApi.sinConexion : CodigoErrorApi.errorInterno,
        mensaje: esRed
            ? 'No pudimos conectar con el servidor. Revisa tu conexión.'
            : 'Ocurrió un error inesperado al comunicarnos con el servidor.',
        esErrorRed: esRed,
      );
    }

    final status = respuesta.statusCode ?? 0;
    final headerRetry = respuesta.headers.value('retry-after');
    final headerReqId = respuesta.headers.value('x-request-id') ?? '';
    final cuerpo = respuesta.data;

    if (cuerpo is Map<String, dynamic> && cuerpo['error'] is Map<String, dynamic>) {
      final sobre = cuerpo['error'] as Map<String, dynamic>;
      final detalleRaw = sobre['detalle'];
      final detalle = detalleRaw is Map<String, dynamic> ? detalleRaw : null;
      final retry =
          int.tryParse(headerRetry ?? '') ??
          (detalle?['retry_after'] is num ? (detalle!['retry_after'] as num).toInt() : null);
      return ExcepcionApi(
        estadoHttp: status,
        codigo: CodigoErrorApi.desdeCadena(sobre['codigo'] as String?),
        mensaje: (sobre['mensaje'] as String?) ?? 'Ocurrió un error en el servidor.',
        detalle: detalle,
        requestId: (sobre['request_id'] as String?) ?? headerReqId,
        retryAfterSegundos: retry,
      );
    }

    return ExcepcionApi(
      estadoHttp: status,
      codigo: status == 401
          ? CodigoErrorApi.noAutenticado
          : status == 429
          ? CodigoErrorApi.demasiadasPeticiones
          : CodigoErrorApi.errorInterno,
      mensaje: 'Error HTTP $status al contactar el servidor.',
      requestId: headerReqId,
      retryAfterSegundos: int.tryParse(headerRetry ?? ''),
    );
  }

  @override
  String toString() =>
      'ExcepcionApi($estadoHttp, ${codigo.valor}, req=$requestId): $mensaje';
}
