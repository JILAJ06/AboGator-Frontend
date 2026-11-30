import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../red/dtos_api.dart';
import 'base_local.dart';

/// Paquete de sprint descargado y almacenado en SQLite para juego offline.
///
/// Conserva `claveIntento` y `tarjetas` con `resolucionCifrada` intacta
/// (nunca descifrada por adelantado).
class PaqueteSprintLocal {
  const PaqueteSprintLocal({
    required this.intentoId,
    required this.sprintId,
    required this.claveIntento,
    required this.vidas,
    required this.indicadores,
    required this.tarjetas,
    required this.iniciadoEn,
  });

  final String intentoId;
  final String sprintId;
  final String claveIntento;
  final int vidas;
  final IndicadoresApiDto indicadores;
  final List<PaqueteTarjetaDto> tarjetas;
  final DateTime iniciadoEn;

  /// El worker del backend marca como `abandonado` todo intento con >= 24 h.
  bool estaPorExpirar(DateTime ahora) => ahora.toUtc().difference(iniciadoEn).inHours >= 20;

  Map<String, Object?> aFila() => <String, Object?>{
    'intento_id': intentoId,
    'sprint_id': sprintId,
    'clave_intento': claveIntento,
    'vidas': vidas,
    'indicadores_json': jsonEncode(indicadores.toJson()),
    'tarjetas_json': jsonEncode([for (final t in tarjetas) t.toJson()]),
    'iniciado_en': iniciadoEn.toUtc().toIso8601String(),
  };

  factory PaqueteSprintLocal.deFila(Map<String, Object?> fila) {
    final indMap = jsonDecode(fila['indicadores_json']! as String) as Map<String, dynamic>;
    final tarList = jsonDecode(fila['tarjetas_json']! as String) as List<dynamic>;
    return PaqueteSprintLocal(
      intentoId: fila['intento_id']! as String,
      sprintId: fila['sprint_id']! as String,
      claveIntento: fila['clave_intento']! as String,
      vidas: (fila['vidas']! as num).toInt(),
      indicadores: IndicadoresApiDto.fromJson(indMap),
      tarjetas: [
        for (final t in tarList) PaqueteTarjetaDto.fromJson(t as Map<String, dynamic>),
      ],
      iniciadoEn: DateTime.parse(fila['iniciado_en']! as String).toUtc(),
    );
  }

  factory PaqueteSprintLocal.desdeDto({
    required String sprintId,
    required PaqueteSprintDto dto,
    DateTime? iniciadoEn,
  }) => PaqueteSprintLocal(
    intentoId: dto.intentoId,
    sprintId: sprintId,
    claveIntento: dto.claveIntento,
    vidas: dto.vidas,
    indicadores: dto.indicadores,
    tarjetas: dto.tarjetas,
    iniciadoEn: (iniciadoEn ?? DateTime.now()).toUtc(),
  );
}

/// Persistencia local de paquetes cifrados de sprint (offline-first).
abstract interface class AlmacenPaquetesOffline {
  Future<void> guardar(PaqueteSprintLocal paquete);
  Future<PaqueteSprintLocal?> obtenerPorIntento(String intentoId);
  Future<PaqueteSprintLocal?> obtenerPorSprint(String sprintId);
  Future<void> eliminar(String intentoId);
  Future<void> limpiarTodo();
}

/// Implementación SQLite en `BaseLocal.tablaPaquetesSprint`.
class AlmacenPaquetesSqlite implements AlmacenPaquetesOffline {
  AlmacenPaquetesSqlite(this._base);

  final BaseLocal _base;
  static const String _tabla = BaseLocal.tablaPaquetesSprint;

  @override
  Future<void> guardar(PaqueteSprintLocal paquete) async {
    final db = await _base.base;
    await db.insert(_tabla, paquete.aFila(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<PaqueteSprintLocal?> obtenerPorIntento(String intentoId) async {
    final db = await _base.base;
    final filas = await db.query(
      _tabla,
      where: 'intento_id = ?',
      whereArgs: [intentoId],
      limit: 1,
    );
    if (filas.isEmpty) return null;
    return PaqueteSprintLocal.deFila(filas.first);
  }

  @override
  Future<PaqueteSprintLocal?> obtenerPorSprint(String sprintId) async {
    final db = await _base.base;
    final filas = await db.query(
      _tabla,
      where: 'sprint_id = ?',
      whereArgs: [sprintId],
      orderBy: 'iniciado_en DESC',
      limit: 1,
    );
    if (filas.isEmpty) return null;
    return PaqueteSprintLocal.deFila(filas.first);
  }

  @override
  Future<void> eliminar(String intentoId) async {
    final db = await _base.base;
    await db.delete(_tabla, where: 'intento_id = ?', whereArgs: [intentoId]);
  }

  @override
  Future<void> limpiarTodo() async {
    final db = await _base.base;
    await db.delete(_tabla);
  }
}

/// Implementación en memoria (pruebas y web).
class AlmacenPaquetesEnMemoria implements AlmacenPaquetesOffline {
  final Map<String, PaqueteSprintLocal> _porIntento = {};

  @override
  Future<void> guardar(PaqueteSprintLocal paquete) async {
    _porIntento[paquete.intentoId] = paquete;
  }

  @override
  Future<PaqueteSprintLocal?> obtenerPorIntento(String intentoId) async => _porIntento[intentoId];

  @override
  Future<PaqueteSprintLocal?> obtenerPorSprint(String sprintId) async {
    final coincidencias = _porIntento.values.where((p) => p.sprintId == sprintId).toList()
      ..sort((a, b) => b.iniciadoEn.compareTo(a.iniciadoEn));
    return coincidencias.isEmpty ? null : coincidencias.first;
  }

  @override
  Future<void> eliminar(String intentoId) async {
    _porIntento.remove(intentoId);
  }

  @override
  Future<void> limpiarTodo() async {
    _porIntento.clear();
  }
}
