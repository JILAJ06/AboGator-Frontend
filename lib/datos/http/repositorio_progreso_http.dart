import '../modelos/estado_startup.dart';
import '../modelos/modulo.dart';
import '../red/api_abogator.dart';
import '../red/dtos_api.dart';
import '../repositorios/repositorio_progreso.dart';
import 'mapeadores_api.dart';

/// Implementación HTTP de [RepositorioProgreso] usando:
/// - `GET /v1/modulos`
/// - `GET /v1/modulos/{id}/sprints`
/// - `GET /v1/sprints/{id}`
class RepositorioProgresoHttp implements RepositorioProgreso {
  RepositorioProgresoHttp(this._api);

  final ApiAbogator _api;

  /// Caché `moduloId -> sprintId` del examen final (`es_examen == true`).
  final Map<String, int> _examenPorModulo = {};
  EstadoStartup _ultimoEstadoStartup = const EstadoStartup(
    presupuesto: 70,
    reputacion: 60,
    velocidad: 50,
    riesgoLegal: 25,
  );

  /// Devuelve el `sprint_id` numérico del examen final del módulo (p. ej. `6, 12, 18, 24`).
  Future<int?> obtenerSprintIdExamen(String moduloId) async {
    if (_examenPorModulo.containsKey(moduloId)) return _examenPorModulo[moduloId];
    final modInt = int.tryParse(moduloId);
    if (modInt == null) return null;
    final sprints = await _api.obtenerSprintsModulo(modInt);
    for (final s in sprints) {
      if (s.esExamen) {
        _examenPorModulo[moduloId] = s.id;
        return s.id;
      }
    }
    return null;
  }

  /// Consulta la ficha introductoria de un sprint (`GET /v1/sprints/{id}`) y
  /// actualiza el estado inicial de la Startup cacheado.
  Future<SprintIntroApiDto> obtenerDetalleSprint(String sprintId) async {
    final id = int.parse(sprintId);
    final intro = await _api.obtenerDetalleSprint(id);
    _ultimoEstadoStartup = EstadoStartup(
      presupuesto: intro.iniPresupuesto,
      reputacion: intro.iniReputacion,
      velocidad: intro.iniVelocidad,
      riesgoLegal: intro.iniRiesgo,
    );
    return intro;
  }

  @override
  Future<List<Modulo>> obtenerModulos() async {
    final modulosDto = await _api.obtenerModulos();
    final listasSprints = await Future.wait([
      for (final m in modulosDto) _api.obtenerSprintsModulo(m.id),
    ]);

    final resultado = <Modulo>[];
    for (var i = 0; i < modulosDto.length; i++) {
      final m = modulosDto[i];
      final sprintsDto = [...listasSprints[i]]..sort((a, b) => a.orden.compareTo(b.orden));
      var primeroDisponibleMarcado = false;
      final sprints = <Sprint>[];
      for (final s in sprintsDto) {
        if (s.esExamen) _examenPorModulo['${m.id}'] = s.id;
        final marcarEnCurso = !s.esExamen && !primeroDisponibleMarcado && s.estado == 'disponible';
        if (marcarEnCurso) primeroDisponibleMarcado = true;
        sprints.add(MapeadoresApi.sprintDesdeDto(s, marcarEnCurso: marcarEnCurso));
      }
      resultado.add(
        Modulo(
          id: '${m.id}',
          numero: m.numero,
          nombre: m.titulo,
          color: MapeadoresApi.colorModulo(m.colorToken, m.numero),
          sprints: sprints,
        ),
      );
    }
    return resultado;
  }

  @override
  Future<EstadoStartup> obtenerEstadoStartup() async => _ultimoEstadoStartup;

  @override
  Future<void> registrarSprintCompletado({
    required String sprintId,
    required int estrellas,
    required EstadoStartup estadoFinal,
  }) async {
    // En modo HTTP el servidor actualiza el progreso automáticamente al cerrar
    // el intento o sincronizar las respuestas (`/v1/intentos/{id}/respuestas` o
    // `/v1/sync/respuestas`).
    _ultimoEstadoStartup = estadoFinal;
  }

  @override
  Future<void> registrarExamenAprobado({required String moduloId}) async {
    // El servidor marca el examen como aprobado, emite el certificado y
    // desbloquea el siguiente módulo al llegar `hp_jefe == 0`.
  }
}
