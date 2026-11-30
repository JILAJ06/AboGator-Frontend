import '../../core/utilidades/uuid.dart';
import '../criptografia/descifrador_offline.dart';
import '../local/almacen_paquetes_offline.dart';
import '../modelos/articulo_tienda.dart';
import '../modelos/estado_startup.dart';
import '../modelos/tarjeta.dart';
import '../red/api_abogator.dart';
import '../red/dtos_api.dart';
import '../red/error_api.dart';
import '../repositorios/repositorio_tarjetas.dart';
import 'mapeadores_api.dart';

/// Implementación HTTP + offline-first de [RepositorioTarjetas] para sprints.
///
/// Flujo con el backend:
/// 1. Al iniciar un sprint normal llama `POST /v1/sprints/{id}/intentos { id: uuid }`.
/// 2. Persiste el paquete cifrado (`clave_intento` + `resolucion_cifrada`) en
///    [AlmacenPaquetesOffline] (SQLite) para sobrevivir desconexiones.
/// 3. Si el jugador juega sin conexión, descifra `resolucion_cifrada` con
///    **AES-256-GCM** usando [EvaluadorSprintOffline] y [descifrarResolucionOffline].
/// 4. Expone también el uso de comodines (`POST /v1/intentos/{id}/comodines`),
///    envío online (`POST /v1/intentos/{id}/respuestas`), estado (`GET /v1/intentos/{id}`)
///    y abandono (`POST /v1/intentos/{id}/abandonar`).
class RepositorioTarjetasHttp implements RepositorioTarjetas {
  RepositorioTarjetasHttp({
    required this._api,
    required this._almacenPaquetes,
    required this._enLinea,
  });

  final ApiAbogator _api;
  final AlmacenPaquetesOffline _almacenPaquetes;
  final bool Function() _enLinea;

  final Map<String, String> _intentoActivoPorSprint = {};
  final Map<String, Tarjeta> _tarjetasPorId = {};
  final Map<String, int> _ordenPorTarjeta = {};

  /// UUID del intento actualmente abierto para [sprintId], si existe.
  String? intentoActivoDe(String sprintId) => _intentoActivoPorSprint[sprintId];

  /// Número de orden (1..10) de [tarjetaId] dentro del paquete activo.
  int? ordenDeTarjeta(String tarjetaId) => _ordenPorTarjeta[tarjetaId];

  /// Devuelve el paquete cifrado guardado en SQLite para [sprintId], si existe.
  Future<PaqueteSprintLocal?> obtenerPaqueteLocal(String sprintId) =>
      _almacenPaquetes.obtenerPorSprint(sprintId);

  /// Descarga (o recupera del caché SQLite) el paquete cifrado del sprint.
  ///
  /// En caso de `409 INTENTO_EN_CURSO`, recupera el paquete local si existe para
  /// ese `intento_id` o abandona el intento anterior solo cuando el usuario lo
  /// solicite explícitamente mediante [abandonarIntento].
  Future<PaqueteSprintLocal> obtenerOPedirPaquete(String sprintId, {String? intentoId}) async {
    final existente = await _almacenPaquetes.obtenerPorSprint(sprintId);
    if (!_enLinea()) {
      if (existente != null) {
        _intentoActivoPorSprint[sprintId] = existente.intentoId;
        return existente;
      }
      throw const ExcepcionApi(
        estadoHttp: 0,
        codigo: CodigoErrorApi.sinConexion,
        mensaje: 'Necesitas conexión para descargar este sprint por primera vez.',
        esErrorRed: true,
      );
    }

    final idNumerico = int.tryParse(sprintId);
    if (idNumerico == null) {
      throw StateError('Sprint inválido: $sprintId');
    }

    final uuid = intentoId ?? existente?.intentoId ?? generarUuidV4();
    try {
      final dto = await _api.iniciarSprint(idNumerico, id: uuid);
      final local = PaqueteSprintLocal.desdeDto(sprintId: sprintId, dto: dto);
      await _almacenPaquetes.guardar(local);
      _intentoActivoPorSprint[sprintId] = local.intentoId;
      return local;
    } on ExcepcionApi catch (e) {
      if (e.codigo == CodigoErrorApi.intentoEnCurso) {
        final activoId = e.intentoIdEnCurso;
        if (activoId != null) {
          final cacheado = await _almacenPaquetes.obtenerPorIntento(activoId);
          if (cacheado != null && cacheado.sprintId == sprintId) {
            _intentoActivoPorSprint[sprintId] = cacheado.intentoId;
            return cacheado;
          }
          // Verifica si el intento en curso pertenece a ESTE sprint; si pertenece a
          // otro sprint o examen, propagamos 409 para que la UI ofrezca abandonarlo.
          final estado = await _api.obtenerEstadoIntento(activoId);
          if (estado.sprintId == idNumerico) {
            final reconstruido = await _api.iniciarSprint(idNumerico, id: activoId);
            final local = PaqueteSprintLocal.desdeDto(sprintId: sprintId, dto: reconstruido);
            await _almacenPaquetes.guardar(local);
            _intentoActivoPorSprint[sprintId] = local.intentoId;
            return local;
          }
        }
      }
      rethrow;
    }
  }

  /// Evalúa una tarjeta offline descifrando su `resolucion_cifrada` bajo demanda
  /// con AES-256-GCM **después** de que el jugador elige su veredicto.
  Future<ResultadoEvaluacionOffline> evaluarOffline({
    required String intentoId,
    required String tarjetaId,
    required Veredicto veredicto,
    required EstadoStartup estadoActual,
    required bool amparoActivo,
    int? porQueOpcionId,
    List<int>? lineasSubrayadas,
    int? justificacionOpcionId,
  }) async {
    final paquete = await _almacenPaquetes.obtenerPorIntento(intentoId);
    if (paquete == null) {
      throw StateError('No existe paquete offline para el intento $intentoId');
    }
    final tarjeta = paquete.tarjetas.firstWhere((t) => t.tarjetaId == tarjetaId);
    return EvaluadorSprintOffline.evaluar(
      claveIntentoB64: paquete.claveIntento,
      intentoId: paquete.intentoId,
      tarjeta: tarjeta,
      veredicto: veredicto,
      estadoActual: estadoActual,
      amparoActivo: amparoActivo,
      porQueOpcionId: porQueOpcionId,
      lineasSubrayadas: lineasSubrayadas,
      justificacionOpcionId: justificacionOpcionId,
    );
  }

  /// Envía una respuesta directamente en línea (`POST /v1/intentos/{id}/respuestas`).
  Future<RespuestaEnvioDto> enviarRespuestaEnLinea(
    String intentoId,
    EnviarRespuestaInputDto entrada,
  ) async {
    final resp = await _api.enviarRespuesta(intentoId, entrada);
    if (resp.cierre != null || resp.estadoIntento != 'en_curso') {
      await _almacenPaquetes.eliminar(intentoId);
    }
    return resp;
  }

  /// Activa un comodín durante un sprint (`POST /v1/intentos/{id}/comodines`).
  Future<UsarComodinDto> usarComodin({
    required String intentoId,
    required Comodin comodin,
    int? tarjetaOrden,
  }) => _api.usarComodin(
    intentoId,
    comodin: MapeadoresApi.claveDesdeComodin(comodin),
    tarjetaOrden: comodin == Comodin.amparo ? null : tarjetaOrden,
  );

  /// Consulta estado vivo del intento (`GET /v1/intentos/{id}`).
  Future<EstadoIntentoDto> consultarEstadoIntento(String intentoId) =>
      _api.obtenerEstadoIntento(intentoId);

  /// Abandona el intento en curso (`POST /v1/intentos/{id}/abandonar`) y limpia su paquete local.
  Future<void> abandonarIntento(String intentoId) async {
    try {
      await _api.abandonarIntento(intentoId);
    } finally {
      await _almacenPaquetes.eliminar(intentoId);
      _intentoActivoPorSprint.removeWhere((_, id) => id == intentoId);
    }
  }

  @override
  Future<List<Tarjeta>> obtenerTarjetasDelSprint(String sprintId) async {
    final paquete = await obtenerOPedirPaquete(sprintId);
    final ordenadas = [...paquete.tarjetas]..sort((a, b) => a.orden.compareTo(b.orden));
    final tarjetas = <Tarjeta>[];
    for (final t in ordenadas) {
      final resolucion = await descifrarResolucionOffline(
        claveIntentoB64: paquete.claveIntento,
        intentoId: paquete.intentoId,
        tarjetaId: t.tarjetaId,
        resolucionCifradaB64: t.resolucionCifrada,
      );
      final modelo = MapeadoresApi.tarjetaDesdePaquete(t, resolucion);
      _tarjetasPorId[modelo.id] = modelo;
      _ordenPorTarjeta[modelo.id] = t.orden;
      tarjetas.add(modelo);
    }
    return tarjetas;
  }

  @override
  Future<Tarjeta> obtenerTarjeta(String id) async {
    final enCache = _tarjetasPorId[id];
    if (enCache != null) return enCache;
    throw StateError('Tarjeta $id no encontrada en el paquete activo.');
  }

  /// Registra una tarjeta obtenida por otro flujo (p. ej. detalle de apelación).
  void registrarEnCache(Tarjeta tarjeta) {
    _tarjetasPorId[tarjeta.id] = tarjeta;
  }
}
