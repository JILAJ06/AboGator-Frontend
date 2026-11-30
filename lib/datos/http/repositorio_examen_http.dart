import '../../core/utilidades/uuid.dart';
import '../modelos/examen.dart';
import '../modelos/resultado_examen.dart';
import '../modelos/tarjeta.dart';
import '../red/api_abogator.dart';
import '../red/dtos_api.dart';
import '../red/error_api.dart';
import '../repositorios/repositorio_examen.dart';
import 'mapeadores_api.dart';
import 'repositorio_progreso_http.dart';

class _EstadoIntentoExamenActivo {
  _EstadoIntentoExamenActivo({
    required this.moduloId,
    required this.sprintId,
    required this.hpJefe,
    required this.vidas,
    required this.decisionActual,
    required this.iniciadoDecisionEn,
  });

  final String moduloId;
  final int sprintId;
  int hpJefe;
  int vidas;
  DecisionExamenDto decisionActual;
  DateTime iniciadoDecisionEn;
  String? ultimaRespuestaId;
  List<FundamentoExamenDto> fundamentosActuales = const [];
  CierreIntentoDto? cierre;
  EstadoExamen estado = EstadoExamen.enCurso;
  int aciertos = 0;
}

/// Implementación **estrictamente online** de [RepositorioExamen] contra:
/// - `POST /v1/examenes/{sprint_id}/intentos`
/// - `POST /v1/intentos/{id}/respuestas`
/// - `POST /v1/intentos/{id}/contraargumento`
/// - `POST /v1/intentos/{id}/pausa`
/// - `POST /v1/intentos/{id}/reanudar`
/// - `POST /v1/intentos/{id}/abandonar`
/// - `GET /v1/me/certificados`
///
/// Nunca descarga paquetes cifrados: todos los relojes y evaluaciones son
/// autoritativos del servidor (Sección 5.5 de `GUIA_INTEGRACION_FRONTEND.md`).
class RepositorioExamenHttp implements RepositorioExamen {
  RepositorioExamenHttp({
    required ApiAbogator api,
    required RepositorioProgresoHttp progreso,
    required bool Function() enLinea,
    DateTime Function()? ahora,
  }) : _api = api,
       _progreso = progreso,
       _enLinea = enLinea,
       _ahora = ahora;

  final ApiAbogator _api;
  final RepositorioProgresoHttp _progreso;
  final bool Function() _enLinea;
  final DateTime Function()? _ahora;

  final Map<String, _EstadoIntentoExamenActivo> _activos = {};

  DateTime _now() => (_ahora?.call() ?? DateTime.now()).toUtc();

  void _asegurarConexion() {
    if (!_enLinea()) {
      throw const ExcepcionExamen(MotivoExcepcionExamen.sinConexion);
    }
  }

  @override
  Future<InfoExamen> consultar(String moduloId) async {
    _asegurarConexion();
    final sprintId = await _progreso.obtenerSprintIdExamen(moduloId);
    if (sprintId == null) {
      throw const ExcepcionExamen(MotivoExcepcionExamen.examenNoDisponible);
    }
    try {
      final intro = await _api.obtenerDetalleSprint(sprintId);
      return InfoExamen(
        moduloId: moduloId,
        titulo: intro.titulo,
        descripcion: intro.objetivo,
        totalDecisiones: 10,
      );
    } on ExcepcionApi catch (e) {
      throw _traducirError(e);
    }
  }

  @override
  Future<IntentoExamen> iniciar(String moduloId, {bool tiempoExtendido = false}) async {
    _asegurarConexion();
    final sprintId = await _progreso.obtenerSprintIdExamen(moduloId);
    if (sprintId == null) {
      throw const ExcepcionExamen(MotivoExcepcionExamen.examenNoDisponible);
    }

    try {
      final res = await _api.iniciarExamen(sprintId, id: generarUuidV4());
      _activos[res.intentoId] = _EstadoIntentoExamenActivo(
        moduloId: moduloId,
        sprintId: sprintId,
        hpJefe: res.hpJefe,
        vidas: res.vidas,
        decisionActual: res.decision,
        iniciadoDecisionEn: _now(),
      );
      return IntentoExamen(
        id: res.intentoId,
        moduloId: moduloId,
        hpJefe: res.hpJefe,
        vidas: res.vidas,
        totalDecisiones: 10,
        decision: MapeadoresApi.decisionCrisisDesdeDto(res.decision),
      );
    } on ExcepcionApi catch (e) {
      throw _traducirError(e);
    }
  }

  @override
  Future<ResultadoDecision> responderDecision(String intentoId, {Veredicto? veredicto}) async {
    _asegurarConexion();
    final activo = _activos[intentoId];
    if (activo == null) {
      throw const ExcepcionExamen(MotivoExcepcionExamen.intentoCerrado);
    }

    final respuestaId = generarUuidV4();
    final transcurrido = _now().difference(activo.iniciadoDecisionEn).inMilliseconds / 1000.0;
    // El backend exige un veredicto válido incluso cuando el tiempo expiró;
    // al exceder el límite el servidor evalúa `tiempo_agotado`.
    final veredictoEnvio = (veredicto ?? Veredicto.escalar).name;

    try {
      final res = await _api.enviarRespuesta(
        intentoId,
        EnviarRespuestaInputDto(
          id: respuestaId,
          tarjetaId: activo.decisionActual.tarjeta.id,
          veredicto: veredictoEnvio,
          segundos: transcurrido.clamp(0.0, 999.99),
          respondidoEn: _now(),
        ),
      );

      activo.vidas = res.vidas;
      activo.ultimaRespuestaId = respuestaId;

      final correcta = res.resultado == 'correcto';
      final tiempoAgotado = res.resultado == 'tiempo_agotado' || veredicto == null;
      if (correcta) activo.aciertos++;

      Replica? replica;
      Duration? limiteReplica;
      if (correcta && res.contraargumento != null) {
        final contra = res.contraargumento!;
        activo.fundamentosActuales = contra.fundamentos;
        replica = Replica(
          texto: contra.replicaJefe,
          fundamentos: [for (final f in contra.fundamentos) f.texto],
        );
        final visualS = (contra.segundosLimite - 2.0).clamp(1.0, 120.0);
        limiteReplica = Duration(milliseconds: (visualS * 1000).round());
      }

      DecisionCrisis? siguiente;
      if (res.siguienteDecision != null) {
        activo.decisionActual = res.siguienteDecision!;
        activo.iniciadoDecisionEn = _now();
        siguiente = MapeadoresApi.decisionCrisisDesdeDto(res.siguienteDecision!);
      }

      activo.cierre = res.cierre;
      activo.estado = _estadoDesdeApi(res.estadoIntento, res.cierre);

      return ResultadoDecision(
        correcta: correcta,
        tiempoAgotado: tiempoAgotado,
        vidas: res.vidas,
        hpJefe: activo.hpJefe,
        estado: activo.estado,
        replica: replica,
        limiteReplica: limiteReplica,
        siguiente: siguiente,
        respuestaCorrecta: res.veredictoCorrecto.isEmpty
            ? null
            : MapeadoresApi.veredictoDesdeApi(res.veredictoCorrecto),
      );
    } on ExcepcionApi catch (e) {
      throw _traducirError(e);
    }
  }

  @override
  Future<ResultadoContraargumento> responderContraargumento(
    String intentoId, {
    int? fundamento,
  }) async {
    _asegurarConexion();
    final activo = _activos[intentoId];
    final respuestaId = activo?.ultimaRespuestaId;
    if (activo == null || respuestaId == null) {
      throw const ExcepcionExamen(MotivoExcepcionExamen.intentoCerrado);
    }

    final fundamentos = activo.fundamentosActuales;
    final fundamentoId =
        (fundamento != null && fundamento >= 0 && fundamento < fundamentos.length)
        ? fundamentos[fundamento].id
        : (fundamentos.isNotEmpty ? fundamentos.first.id : 1);

    try {
      final hpAntes = activo.hpJefe;
      final res = await _api.enviarContraargumento(
        intentoId,
        respuestaId: respuestaId,
        fundamentoId: fundamentoId,
      );

      activo.hpJefe = res.hpJefe;
      activo.vidas = res.vidas;
      activo.cierre = res.cierre;
      activo.estado = _estadoDesdeCierre(res.cierre, hpJefe: res.hpJefe);

      DecisionCrisis? siguiente;
      if (res.siguienteDecision != null) {
        activo.decisionActual = res.siguienteDecision!;
        activo.iniciadoDecisionEn = _now();
        siguiente = MapeadoresApi.decisionCrisisDesdeDto(res.siguienteDecision!);
      }

      return ResultadoContraargumento(
        correcto: res.contraargumentoOk,
        tiempoAgotado: fundamento == null && !res.contraargumentoOk,
        vidas: res.vidas,
        hpJefe: res.hpJefe,
        danio: (hpAntes - res.hpJefe).clamp(0, hpAntes),
        estado: activo.estado,
        siguiente: siguiente,
      );
    } on ExcepcionApi catch (e) {
      throw _traducirError(e);
    }
  }

  @override
  Future<void> pausar(String intentoId) async {
    _asegurarConexion();
    try {
      await _api.pausarExamen(intentoId);
    } on ExcepcionApi catch (e) {
      throw _traducirError(e);
    }
  }

  /// Reanuda un examen pausado y devuelve el DTO completo con `segundos_restantes`.
  Future<ReanudarExamenDto> reanudarConDetalle(String intentoId) async {
    _asegurarConexion();
    try {
      final res = await _api.reanudarExamen(intentoId);
      final activo = _activos[intentoId];
      if (activo != null) {
        activo.decisionActual = res.decision;
        activo.iniciadoDecisionEn = _now();
      }
      return res;
    } on ExcepcionApi catch (e) {
      throw _traducirError(e);
    }
  }

  @override
  Future<void> reanudar(String intentoId) async {
    await reanudarConDetalle(intentoId);
  }

  @override
  Future<void> abandonar(String intentoId) async {
    _activos.remove(intentoId);
    if (!_enLinea()) return;
    try {
      await _api.abandonarIntento(intentoId);
    } on ExcepcionApi {
      // Si ya cerró en el servidor, no interrumpimos la salida.
    }
  }

  @override
  Future<ResultadoRegistrado> registrarResultado(String intentoId) async {
    _asegurarConexion();
    final activo = _activos[intentoId];
    if (activo == null || activo.estado == EstadoExamen.enCurso) {
      throw const ExcepcionExamen(MotivoExcepcionExamen.intentoCerrado);
    }

    try {
      final aprobado = activo.estado == EstadoExamen.aprobado;
      final estadoJugador = await _api.obtenerEstado();
      final vidas = MapeadoresApi.vidasDesdeEstado(estadoJugador, ahora: _now());

      Certificado? certificado;
      ModuloDesbloqueado? siguienteModulo;
      if (aprobado) {
        final (certificadosDto, modulosDto) = await (
          _api.obtenerCertificados(),
          _api.obtenerModulos(),
        ).wait;
        final moduloActual = modulosDto
            .where((m) => '${m.id}' == activo.moduloId)
            .firstOrNull;
        if (moduloActual != null) {
          final certDto = certificadosDto
              .where((c) => c.moduloNumero == moduloActual.numero)
              .firstOrNull;
          if (certDto != null) {
            certificado = MapeadoresApi.certificadoDesdeDto(certDto, aciertos: activo.aciertos);
          }
          final sig = modulosDto
              .where((m) => m.numero == moduloActual.numero + 1)
              .firstOrNull;
          if (sig != null) {
            siguienteModulo = ModuloDesbloqueado(
              id: '${sig.id}',
              numero: sig.numero,
              nombre: sig.titulo,
            );
          }
        }
      }

      return ResultadoRegistrado(
        aprobado: aprobado,
        certificado: certificado,
        siguienteModulo: siguienteModulo,
        vidas: vidas.cantidad,
        faltaParaProximaVida: vidas.faltaParaProxima,
      );
    } on ExcepcionApi catch (e) {
      throw _traducirError(e);
    }
  }

  @override
  Future<List<Certificado>> obtenerCertificados() async {
    final certs = await _api.obtenerCertificados();
    return [for (final c in certs) MapeadoresApi.certificadoDesdeDto(c)];
  }

  EstadoExamen _estadoDesdeApi(String estadoIntento, CierreIntentoDto? cierre) {
    final valor = cierre?.estado ?? estadoIntento;
    return switch (valor) {
      'completado' || 'aprobado' => EstadoExamen.aprobado,
      'reprobado' || 'quebrado' || 'abandonado' => EstadoExamen.reprobado,
      _ => EstadoExamen.enCurso,
    };
  }

  EstadoExamen _estadoDesdeCierre(CierreIntentoDto? cierre, {required int hpJefe}) {
    if (cierre == null) return EstadoExamen.enCurso;
    if (cierre.estado == 'completado' || cierre.estado == 'aprobado' || hpJefe <= 0) {
      return EstadoExamen.aprobado;
    }
    return EstadoExamen.reprobado;
  }

  ExcepcionExamen _traducirError(ExcepcionApi e) {
    if (e.esErrorRed || e.codigo == CodigoErrorApi.sinConexion) {
      return const ExcepcionExamen(MotivoExcepcionExamen.sinConexion);
    }
    return switch (e.codigo) {
      CodigoErrorApi.sinVidas => const ExcepcionExamen(MotivoExcepcionExamen.sinVidas),
      CodigoErrorApi.sprintBloqueado ||
      CodigoErrorApi.noEncontrado =>
        const ExcepcionExamen(MotivoExcepcionExamen.examenNoDisponible),
      CodigoErrorApi.intentoCerrado ||
      CodigoErrorApi.intentoEnCurso ||
      CodigoErrorApi.pausaAgotada =>
        const ExcepcionExamen(MotivoExcepcionExamen.intentoCerrado),
      _ => const ExcepcionExamen(MotivoExcepcionExamen.examenNoDisponible),
    };
  }
}
