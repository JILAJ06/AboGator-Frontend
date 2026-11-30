// Contratos DTO 1:1 con `ESPECIFICACION_BACKEND_ENDPOINTS.md` (47 endpoints).
// Todos los serializadores de entrada respetan `extra="forbid"` del backend.

DateTime? _parseFecha(Object? valor) =>
    valor is String && valor.isNotEmpty ? DateTime.tryParse(valor)?.toUtc() : null;

DateTime _parseFechaRequerida(Object? valor) =>
    DateTime.parse(valor! as String).toUtc();

Map<String, dynamic> _comoMapa(Object? valor) =>
    valor is Map<String, dynamic> ? valor : const <String, dynamic>{};

List<Map<String, dynamic>> _comoListaMapas(Object? valor) {
  if (valor is! List<dynamic>) return const [];
  return [
    for (final item in valor)
      if (item is Map<String, dynamic>) item,
  ];
}

List<String> _comoListaStrings(Object? valor) {
  if (valor is! List<dynamic>) return const [];
  return [for (final item in valor) item.toString()];
}

List<int> _comoListaInts(Object? valor) {
  if (valor is! List<dynamic>) return const [];
  return [for (final item in valor) (item as num).toInt()];
}

// ---------------------------------------------------------------------------
// 6.1 Infraestructura
// ---------------------------------------------------------------------------

class SaludDto {
  const SaludDto({required this.api, required this.baseDatos, required this.redis});

  final String api;
  final String baseDatos;
  final String redis;

  bool get saludable => api == 'ok' && baseDatos == 'ok' && redis == 'ok';

  factory SaludDto.fromJson(Map<String, dynamic> json) => SaludDto(
    api: json['api'] as String? ?? 'error',
    baseDatos: json['base_datos'] as String? ?? 'error',
    redis: json['redis'] as String? ?? 'error',
  );
}

// ---------------------------------------------------------------------------
// 6.2 Autenticación
// ---------------------------------------------------------------------------

class ConsentimientoInputDto {
  const ConsentimientoInputDto({required this.documento, required this.version});

  final String documento;
  final String version;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'documento': documento,
    'version': version,
  };
}

class TokensDto {
  const TokensDto({
    required this.accessToken,
    required this.refreshToken,
    this.tokenType = 'bearer',
  });

  final String accessToken;
  final String refreshToken;
  final String tokenType;

  factory TokensDto.fromJson(Map<String, dynamic> json) => TokensDto(
    accessToken: json['access_token'] as String,
    refreshToken: json['refresh_token'] as String,
    tokenType: json['token_type'] as String? ?? 'bearer',
  );
}

class MensajeDto {
  const MensajeDto({required this.mensaje});

  final String mensaje;

  factory MensajeDto.fromJson(Map<String, dynamic> json) =>
      MensajeDto(mensaje: json['mensaje'] as String? ?? '');
}

// ---------------------------------------------------------------------------
// 6.3 Cuenta, Perfil, Economía y Reto Diario
// ---------------------------------------------------------------------------

class UsuarioApiDto {
  const UsuarioApiDto({
    required this.id,
    required this.nombre,
    required this.correo,
    required this.perfil,
    required this.rol,
    required this.estadoCuenta,
    required this.zonaHoraria,
    required this.nivel,
    required this.xp,
    required this.monedas,
    required this.rachaActual,
    required this.rachaMaxima,
    required this.creadoEn,
    this.ultimoAcceso,
  });

  final String id;
  final String nombre;
  final String correo;
  final String perfil;
  final String rol;
  final String estadoCuenta;
  final String zonaHoraria;
  final int nivel;
  final int xp;
  final int monedas;
  final int rachaActual;
  final int rachaMaxima;
  final DateTime creadoEn;
  final DateTime? ultimoAcceso;

  factory UsuarioApiDto.fromJson(Map<String, dynamic> json) => UsuarioApiDto(
    id: json['id'] as String,
    nombre: json['nombre'] as String,
    correo: json['correo'] as String,
    perfil: json['perfil'] as String,
    rol: json['rol'] as String? ?? 'jugador',
    estadoCuenta: json['estado_cuenta'] as String? ?? 'activo',
    zonaHoraria: json['zona_horaria'] as String? ?? 'America/Mexico_City',
    nivel: (json['nivel'] as num).toInt(),
    xp: (json['xp'] as num).toInt(),
    monedas: (json['monedas'] as num).toInt(),
    rachaActual: (json['racha_actual'] as num).toInt(),
    rachaMaxima: (json['racha_maxima'] as num).toInt(),
    creadoEn: _parseFechaRequerida(json['creado_en']),
    ultimoAcceso: _parseFecha(json['ultimo_acceso']),
  );
}

class EstadoJugadorDto {
  const EstadoJugadorDto({
    required this.vidas,
    required this.vidasMax,
    required this.proximaVidaEn,
    required this.monedas,
    required this.xp,
    required this.nivel,
    required this.rachaActual,
    required this.amparoActivo,
  });

  final int vidas;
  final int vidasMax;
  final DateTime? proximaVidaEn;
  final int monedas;
  final int xp;
  final int nivel;
  final int rachaActual;
  final bool amparoActivo;

  factory EstadoJugadorDto.fromJson(Map<String, dynamic> json) => EstadoJugadorDto(
    vidas: (json['vidas'] as num).toInt(),
    vidasMax: (json['vidas_max'] as num? ?? 5).toInt(),
    proximaVidaEn: _parseFecha(json['proxima_vida_en']),
    monedas: (json['monedas'] as num).toInt(),
    xp: (json['xp'] as num).toInt(),
    nivel: (json['nivel'] as num).toInt(),
    rachaActual: (json['racha_actual'] as num).toInt(),
    amparoActivo: json['amparo_activo'] as bool? ?? false,
  );
}

class PreferenciasApiDto {
  const PreferenciasApiDto({
    this.modoOscuro = false,
    this.escalaTexto = 1.0,
    this.etiquetasLector = false,
    this.botonesEnLugarDeDeslizar = false,
    this.haptica = true,
    this.tiempoExtendido = false,
    this.reducirAnimaciones = false,
    this.notifRacha = true,
    this.notifApelaciones = true,
    this.notifVidas = true,
  });

  final bool modoOscuro;
  final double escalaTexto;
  final bool etiquetasLector;
  final bool botonesEnLugarDeDeslizar;
  final bool haptica;
  final bool tiempoExtendido;
  final bool reducirAnimaciones;
  final bool notifRacha;
  final bool notifApelaciones;
  final bool notifVidas;

  factory PreferenciasApiDto.fromJson(Map<String, dynamic> json) => PreferenciasApiDto(
    modoOscuro: json['modo_oscuro'] as bool? ?? false,
    escalaTexto: ((json['escala_texto'] as num?)?.toDouble() ?? 1.0).clamp(1.0, 2.0),
    etiquetasLector: json['etiquetas_lector'] as bool? ?? false,
    botonesEnLugarDeDeslizar: json['botones_en_lugar_de_deslizar'] as bool? ?? false,
    haptica: json['haptica'] as bool? ?? true,
    tiempoExtendido: json['tiempo_extendido'] as bool? ?? false,
    reducirAnimaciones: json['reducir_animaciones'] as bool? ?? false,
    notifRacha: json['notif_racha'] as bool? ?? true,
    notifApelaciones: json['notif_apelaciones'] as bool? ?? true,
    notifVidas: json['notif_vidas'] as bool? ?? true,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'modo_oscuro': modoOscuro,
    'escala_texto': escalaTexto.clamp(1.0, 2.0),
    'etiquetas_lector': etiquetasLector,
    'botones_en_lugar_de_deslizar': botonesEnLugarDeDeslizar,
    'haptica': haptica,
    'tiempo_extendido': tiempoExtendido,
    'reducir_animaciones': reducirAnimaciones,
    'notif_racha': notifRacha,
    'notif_apelaciones': notifApelaciones,
    'notif_vidas': notifVidas,
  };

  PreferenciasApiDto copyWith({
    bool? modoOscuro,
    double? escalaTexto,
    bool? etiquetasLector,
    bool? botonesEnLugarDeDeslizar,
    bool? haptica,
    bool? tiempoExtendido,
    bool? reducirAnimaciones,
    bool? notifRacha,
    bool? notifApelaciones,
    bool? notifVidas,
  }) => PreferenciasApiDto(
    modoOscuro: modoOscuro ?? this.modoOscuro,
    escalaTexto: escalaTexto ?? this.escalaTexto,
    etiquetasLector: etiquetasLector ?? this.etiquetasLector,
    botonesEnLugarDeDeslizar: botonesEnLugarDeDeslizar ?? this.botonesEnLugarDeDeslizar,
    haptica: haptica ?? this.haptica,
    tiempoExtendido: tiempoExtendido ?? this.tiempoExtendido,
    reducirAnimaciones: reducirAnimaciones ?? this.reducirAnimaciones,
    notifRacha: notifRacha ?? this.notifRacha,
    notifApelaciones: notifApelaciones ?? this.notifApelaciones,
    notifVidas: notifVidas ?? this.notifVidas,
  );
}

class DispositivoApiDto {
  const DispositivoApiDto({required this.id, required this.plataforma, required this.activo});

  final String id;
  final String plataforma;
  final bool activo;

  factory DispositivoApiDto.fromJson(Map<String, dynamic> json) => DispositivoApiDto(
    id: json['id'] as String,
    plataforma: json['plataforma'] as String,
    activo: json['activo'] as bool? ?? true,
  );
}

class DatosPersonalesDto {
  const DatosPersonalesDto({
    required this.id,
    required this.nombre,
    required this.correo,
    required this.perfil,
    required this.zonaHoraria,
    required this.creadoEn,
    required this.consentimientos,
    required this.dispositivosPush,
  });

  final String id;
  final String nombre;
  final String correo;
  final String perfil;
  final String zonaHoraria;
  final DateTime creadoEn;
  final List<Map<String, dynamic>> consentimientos;
  final List<Map<String, dynamic>> dispositivosPush;

  factory DatosPersonalesDto.fromJson(Map<String, dynamic> json) => DatosPersonalesDto(
    id: json['id'] as String,
    nombre: json['nombre'] as String,
    correo: json['correo'] as String,
    perfil: json['perfil'] as String,
    zonaHoraria: json['zona_horaria'] as String,
    creadoEn: _parseFechaRequerida(json['creado_en']),
    consentimientos: _comoListaMapas(json['consentimientos']),
    dispositivosPush: _comoListaMapas(json['dispositivos_push']),
  );
}

class InventarioApiDto {
  const InventarioApiDto({
    this.lupa = 0,
    this.abogado = 0,
    this.amparo = 0,
    this.congelarRacha = 0,
  });

  final int lupa;
  final int abogado;
  final int amparo;
  final int congelarRacha;

  factory InventarioApiDto.fromJson(Map<String, dynamic> json) {
    final mapa = json['inventario'] is Map<String, dynamic>
        ? json['inventario'] as Map<String, dynamic>
        : json;
    return InventarioApiDto(
      lupa: (mapa['lupa'] as num? ?? 0).toInt(),
      abogado: (mapa['abogado'] as num? ?? 0).toInt(),
      amparo: (mapa['amparo'] as num? ?? 0).toInt(),
      congelarRacha: (mapa['congelar_racha'] as num? ?? 0).toInt(),
    );
  }
}

class MovimientoEconomiaDto {
  const MovimientoEconomiaDto({
    required this.id,
    required this.recurso,
    required this.cantidad,
    required this.saldoResultante,
    required this.motivo,
    required this.detalle,
    required this.creadoEn,
  });

  final int id;
  final String recurso;
  final int cantidad;
  final int saldoResultante;
  final String motivo;
  final Map<String, dynamic>? detalle;
  final DateTime creadoEn;

  factory MovimientoEconomiaDto.fromJson(Map<String, dynamic> json) => MovimientoEconomiaDto(
    id: (json['id'] as num).toInt(),
    recurso: json['recurso'] as String,
    cantidad: (json['cantidad'] as num).toInt(),
    saldoResultante: (json['saldo_resultante'] as num).toInt(),
    motivo: json['motivo'] as String,
    detalle: json['detalle'] is Map<String, dynamic>
        ? json['detalle'] as Map<String, dynamic>
        : null,
    creadoEn: _parseFechaRequerida(json['creado_en']),
  );
}

class MovimientosPaginadosDto {
  const MovimientosPaginadosDto({
    required this.items,
    required this.total,
    required this.pagina,
    required this.porPagina,
  });

  final List<MovimientoEconomiaDto> items;
  final int total;
  final int pagina;
  final int porPagina;

  factory MovimientosPaginadosDto.fromJson(Map<String, dynamic> json) => MovimientosPaginadosDto(
    items: [for (final item in _comoListaMapas(json['items'])) MovimientoEconomiaDto.fromJson(item)],
    total: (json['total'] as num).toInt(),
    pagina: (json['pagina'] as num).toInt(),
    porPagina: (json['por_pagina'] as num).toInt(),
  );
}

class ProgresoModuloPerfilDto {
  const ProgresoModuloPerfilDto({
    required this.moduloId,
    required this.numero,
    required this.titulo,
    required this.sprintsCompletados,
    required this.totalSprints,
    required this.examenAprobado,
  });

  final int moduloId;
  final int numero;
  final String titulo;
  final int sprintsCompletados;
  final int totalSprints;
  final bool examenAprobado;

  factory ProgresoModuloPerfilDto.fromJson(Map<String, dynamic> json) => ProgresoModuloPerfilDto(
    moduloId: (json['modulo_id'] as num).toInt(),
    numero: (json['numero'] as num).toInt(),
    titulo: json['titulo'] as String,
    sprintsCompletados: (json['sprints_completados'] as num).toInt(),
    totalSprints: (json['total_sprints'] as num).toInt(),
    examenAprobado: json['examen_aprobado'] as bool? ?? false,
  );
}

class PerfilApiDto {
  const PerfilApiDto({
    required this.precisionGlobal,
    required this.rachaActual,
    required this.rachaMaxima,
    required this.sprintsPerfectos,
    required this.progresoModulos,
  });

  final double precisionGlobal;
  final int rachaActual;
  final int rachaMaxima;
  final int sprintsPerfectos;
  final List<ProgresoModuloPerfilDto> progresoModulos;

  factory PerfilApiDto.fromJson(Map<String, dynamic> json) => PerfilApiDto(
    precisionGlobal: (json['precision_global'] as num? ?? 0).toDouble(),
    rachaActual: (json['racha_actual'] as num? ?? 0).toInt(),
    rachaMaxima: (json['racha_maxima'] as num? ?? 0).toInt(),
    sprintsPerfectos: (json['sprints_perfectos'] as num? ?? 0).toInt(),
    progresoModulos: [
      for (final item in _comoListaMapas(json['progreso_modulos']))
        ProgresoModuloPerfilDto.fromJson(item),
    ],
  );
}

class InsigniaApiDto {
  const InsigniaApiDto({
    required this.clave,
    required this.nombre,
    required this.descripcion,
    required this.icono,
    required this.obtenida,
    this.obtenidaEn,
  });

  final String clave;
  final String nombre;
  final String descripcion;
  final String icono;
  final bool obtenida;
  final DateTime? obtenidaEn;

  factory InsigniaApiDto.fromJson(Map<String, dynamic> json) => InsigniaApiDto(
    clave: json['clave'] as String,
    nombre: json['nombre'] as String,
    descripcion: json['descripcion'] as String? ?? '',
    icono: json['icono'] as String? ?? '',
    obtenida: json['obtenida'] as bool? ?? false,
    obtenidaEn: _parseFecha(json['obtenida_en']),
  );
}

class CertificadoApiDto {
  const CertificadoApiDto({
    required this.folio,
    required this.moduloNumero,
    required this.moduloTitulo,
    required this.emitidoEn,
    required this.nombreUsuario,
  });

  final String folio;
  final int moduloNumero;
  final String moduloTitulo;
  final DateTime emitidoEn;
  final String nombreUsuario;

  factory CertificadoApiDto.fromJson(Map<String, dynamic> json) => CertificadoApiDto(
    folio: json['folio'] as String,
    moduloNumero: (json['modulo_numero'] as num).toInt(),
    moduloTitulo: json['modulo_titulo'] as String,
    emitidoEn: _parseFechaRequerida(json['emitido_en']),
    nombreUsuario: json['nombre_usuario'] as String,
  );
}

class RetoDiarioDto {
  const RetoDiarioDto({
    required this.fechaReto,
    required this.tipo,
    required this.descripcion,
    required this.meta,
    required this.avance,
    required this.completado,
    required this.recompensaMonedas,
  });

  final String fechaReto;
  final String tipo;
  final String descripcion;
  final int meta;
  final int avance;
  final bool completado;
  final int recompensaMonedas;

  factory RetoDiarioDto.fromJson(Map<String, dynamic> json) => RetoDiarioDto(
    fechaReto: json['fecha_reto'] as String,
    tipo: json['tipo'] as String,
    descripcion: json['descripcion'] as String,
    meta: (json['meta'] as num).toInt(),
    avance: (json['avance'] as num).toInt(),
    completado: json['completado'] as bool? ?? false,
    recompensaMonedas: (json['recompensa_monedas'] as num? ?? 15).toInt(),
  );
}

// ---------------------------------------------------------------------------
// 6.4 Contenido y Progreso
// ---------------------------------------------------------------------------

class ModuloProgresoDto {
  const ModuloProgresoDto({
    required this.id,
    required this.numero,
    required this.titulo,
    required this.etapaStartup,
    required this.colorToken,
    required this.activo,
    required this.sprintsCompletados,
    required this.totalSprints,
    required this.examenAprobado,
  });

  final int id;
  final int numero;
  final String titulo;
  final String etapaStartup;
  final String colorToken;
  final bool activo;
  final int sprintsCompletados;
  final int totalSprints;
  final bool examenAprobado;

  factory ModuloProgresoDto.fromJson(Map<String, dynamic> json) => ModuloProgresoDto(
    id: (json['id'] as num).toInt(),
    numero: (json['numero'] as num).toInt(),
    titulo: json['titulo'] as String,
    etapaStartup: json['etapa_startup'] as String? ?? '',
    colorToken: json['color_token'] as String? ?? '',
    activo: json['activo'] as bool? ?? true,
    sprintsCompletados: (json['sprints_completados'] as num? ?? 0).toInt(),
    totalSprints: (json['total_sprints'] as num? ?? 6).toInt(),
    examenAprobado: json['examen_aprobado'] as bool? ?? false,
  );
}

class SprintApiDto {
  const SprintApiDto({
    required this.id,
    required this.moduloId,
    required this.orden,
    required this.esExamen,
    required this.titulo,
    required this.objetivo,
    required this.estado,
    required this.estrellas,
    required this.mejorAciertos,
    required this.perfecto,
  });

  final int id;
  final int moduloId;
  final int orden;
  final bool esExamen;
  final String titulo;
  final String objetivo;
  final String estado;
  final int estrellas;
  final int mejorAciertos;
  final bool perfecto;

  factory SprintApiDto.fromJson(Map<String, dynamic> json) => SprintApiDto(
    id: (json['id'] as num).toInt(),
    moduloId: (json['modulo_id'] as num).toInt(),
    orden: (json['orden'] as num).toInt(),
    esExamen: json['es_examen'] as bool? ?? false,
    titulo: json['titulo'] as String,
    objetivo: json['objetivo'] as String? ?? '',
    estado: json['estado'] as String? ?? 'bloqueado',
    estrellas: (json['estrellas'] as num? ?? 0).toInt(),
    mejorAciertos: (json['mejor_aciertos'] as num? ?? 0).toInt(),
    perfecto: json['perfecto'] as bool? ?? false,
  );
}

class SprintIntroApiDto {
  const SprintIntroApiDto({
    required this.id,
    required this.moduloId,
    required this.orden,
    required this.esExamen,
    required this.titulo,
    required this.objetivo,
    required this.iniPresupuesto,
    required this.iniReputacion,
    required this.iniVelocidad,
    required this.iniRiesgo,
    required this.monedasMax,
  });

  final int id;
  final int moduloId;
  final int orden;
  final bool esExamen;
  final String titulo;
  final String objetivo;
  final int iniPresupuesto;
  final int iniReputacion;
  final int iniVelocidad;
  final int iniRiesgo;
  final int monedasMax;

  factory SprintIntroApiDto.fromJson(Map<String, dynamic> json) => SprintIntroApiDto(
    id: (json['id'] as num).toInt(),
    moduloId: (json['modulo_id'] as num).toInt(),
    orden: (json['orden'] as num).toInt(),
    esExamen: json['es_examen'] as bool? ?? false,
    titulo: json['titulo'] as String,
    objetivo: json['objetivo'] as String? ?? '',
    iniPresupuesto: (json['ini_presupuesto'] as num? ?? 70).toInt(),
    iniReputacion: (json['ini_reputacion'] as num? ?? 60).toInt(),
    iniVelocidad: (json['ini_velocidad'] as num? ?? 50).toInt(),
    iniRiesgo: (json['ini_riesgo'] as num? ?? 25).toInt(),
    monedasMax: (json['monedas_max'] as num? ?? 60).toInt(),
  );
}

// ---------------------------------------------------------------------------
// 6.5 Juego: Sprints y 6.6 Exámenes Finales
// ---------------------------------------------------------------------------

class IndicadoresApiDto {
  const IndicadoresApiDto({
    required this.presupuesto,
    required this.reputacion,
    required this.velocidad,
    required this.riesgoLegal,
  });

  final int presupuesto;
  final int reputacion;
  final int velocidad;
  final int riesgoLegal;

  factory IndicadoresApiDto.fromJson(Map<String, dynamic> json) => IndicadoresApiDto(
    presupuesto: (json['presupuesto'] as num? ?? 0).toInt(),
    reputacion: (json['reputacion'] as num? ?? 0).toInt(),
    velocidad: (json['velocidad'] as num? ?? 0).toInt(),
    riesgoLegal: (json['riesgo_legal'] as num? ?? 0).toInt(),
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'presupuesto': presupuesto,
    'reputacion': reputacion,
    'velocidad': velocidad,
    'riesgo_legal': riesgoLegal,
  };
}

class EvidenciaPublicaDto {
  const EvidenciaPublicaDto({
    required this.formato,
    required this.nombreArchivo,
    required this.contenidoTexto,
  });

  final String formato;
  final String nombreArchivo;
  final String contenidoTexto;

  factory EvidenciaPublicaDto.fromJson(Map<String, dynamic> json) => EvidenciaPublicaDto(
    formato: json['formato'] as String? ?? 'codigo',
    nombreArchivo: json['nombre_archivo'] as String? ?? 'evidencia.txt',
    contenidoTexto: json['contenido_texto'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'formato': formato,
    'nombre_archivo': nombreArchivo,
    'contenido_texto': contenidoTexto,
  };
}

class OpcionMicroPreguntaDto {
  const OpcionMicroPreguntaDto({required this.id, required this.texto});

  final int id;
  final String texto;

  factory OpcionMicroPreguntaDto.fromJson(Map<String, dynamic> json) => OpcionMicroPreguntaDto(
    id: (json['id'] as num).toInt(),
    texto: json['texto'] as String,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{'id': id, 'texto': texto};
}

class MicroPreguntaPublicaDto {
  const MicroPreguntaPublicaDto({
    required this.tipo,
    required this.enunciado,
    required this.opciones,
  });

  final String tipo;
  final String enunciado;
  final List<OpcionMicroPreguntaDto> opciones;

  factory MicroPreguntaPublicaDto.fromJson(Map<String, dynamic> json) => MicroPreguntaPublicaDto(
    tipo: json['tipo'] as String? ?? 'por_que',
    enunciado: json['enunciado'] as String? ?? '',
    opciones: [
      for (final op in _comoListaMapas(json['opciones'])) OpcionMicroPreguntaDto.fromJson(op),
    ],
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'tipo': tipo,
    'enunciado': enunciado,
    'opciones': [for (final op in opciones) op.toJson()],
  };
}

class PaqueteTarjetaDto {
  const PaqueteTarjetaDto({
    required this.orden,
    required this.tarjetaId,
    required this.version,
    required this.tipo,
    required this.categoria,
    required this.personajeNombre,
    required this.personajeRol,
    required this.iniciales,
    required this.texto,
    required this.evidencia,
    required this.microPregunta,
    required this.resolucionCifrada,
  });

  final int orden;
  final String tarjetaId;
  final int version;
  final String tipo;
  final String categoria;
  final String personajeNombre;
  final String personajeRol;
  final String iniciales;
  final String texto;
  final EvidenciaPublicaDto? evidencia;
  final MicroPreguntaPublicaDto? microPregunta;
  final String resolucionCifrada;

  factory PaqueteTarjetaDto.fromJson(Map<String, dynamic> json) => PaqueteTarjetaDto(
    orden: (json['orden'] as num).toInt(),
    tarjetaId: json['tarjeta_id'] as String,
    version: (json['version'] as num? ?? 1).toInt(),
    tipo: json['tipo'] as String,
    categoria: json['categoria'] as String? ?? '',
    personajeNombre: json['personaje_nombre'] as String? ?? '',
    personajeRol: json['personaje_rol'] as String? ?? '',
    iniciales: json['iniciales'] as String? ?? '',
    texto: json['texto'] as String,
    evidencia: json['evidencia'] is Map<String, dynamic>
        ? EvidenciaPublicaDto.fromJson(json['evidencia'] as Map<String, dynamic>)
        : null,
    microPregunta: json['micro_pregunta'] is Map<String, dynamic>
        ? MicroPreguntaPublicaDto.fromJson(json['micro_pregunta'] as Map<String, dynamic>)
        : null,
    resolucionCifrada: json['resolucion_cifrada'] as String,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'orden': orden,
    'tarjeta_id': tarjetaId,
    'version': version,
    'tipo': tipo,
    'categoria': categoria,
    'personaje_nombre': personajeNombre,
    'personaje_rol': personajeRol,
    'iniciales': iniciales,
    'texto': texto,
    'evidencia': evidencia?.toJson(),
    'micro_pregunta': microPregunta?.toJson(),
    'resolucion_cifrada': resolucionCifrada,
  };
}

class PaqueteSprintDto {
  const PaqueteSprintDto({
    required this.intentoId,
    required this.claveIntento,
    required this.vidas,
    required this.indicadores,
    required this.tarjetas,
  });

  final String intentoId;
  final String claveIntento;
  final int vidas;
  final IndicadoresApiDto indicadores;
  final List<PaqueteTarjetaDto> tarjetas;

  factory PaqueteSprintDto.fromJson(Map<String, dynamic> json) => PaqueteSprintDto(
    intentoId: json['intento_id'] as String,
    claveIntento: json['clave_intento'] as String,
    vidas: (json['vidas'] as num).toInt(),
    indicadores: IndicadoresApiDto.fromJson(_comoMapa(json['indicadores'])),
    tarjetas: [
      for (final t in _comoListaMapas(json['tarjetas'])) PaqueteTarjetaDto.fromJson(t),
    ],
  );
}

class ResolucionVeredictoDto {
  const ResolucionVeredictoDto({
    required this.resultado,
    required this.dPresupuesto,
    required this.dReputacion,
    required this.dVelocidad,
    required this.dRiesgo,
  });

  final String resultado;
  final int dPresupuesto;
  final int dReputacion;
  final int dVelocidad;
  final int dRiesgo;

  factory ResolucionVeredictoDto.fromJson(Map<String, dynamic> json) => ResolucionVeredictoDto(
    resultado: json['resultado'] as String,
    dPresupuesto: (json['d_presupuesto'] as num? ?? 0).toInt(),
    dReputacion: (json['d_reputacion'] as num? ?? 0).toInt(),
    dVelocidad: (json['d_velocidad'] as num? ?? 0).toInt(),
    dRiesgo: (json['d_riesgo'] as num? ?? 0).toInt(),
  );
}

class ResolucionDescifradaDto {
  const ResolucionDescifradaDto({
    required this.veredictos,
    required this.explicacion,
    this.lineasInfractoras,
    this.opcionCorrectaMicroPregunta,
  });

  final Map<String, ResolucionVeredictoDto> veredictos;
  final String explicacion;
  final List<int>? lineasInfractoras;
  final int? opcionCorrectaMicroPregunta;

  factory ResolucionDescifradaDto.fromJson(Map<String, dynamic> json) {
    final mapaVeredictos = _comoMapa(json['veredictos']);
    return ResolucionDescifradaDto(
      veredictos: {
        for (final entry in mapaVeredictos.entries)
          if (entry.value is Map<String, dynamic>)
            entry.key: ResolucionVeredictoDto.fromJson(entry.value as Map<String, dynamic>),
      },
      explicacion: json['explicacion'] as String? ?? '',
      lineasInfractoras: json['lineas_infractoras'] == null
          ? null
          : _comoListaInts(json['lineas_infractoras']),
      opcionCorrectaMicroPregunta: (json['opcion_correcta_micro_pregunta'] as num?)?.toInt(),
    );
  }
}

class EnviarRespuestaInputDto {
  const EnviarRespuestaInputDto({
    required this.tarjetaId,
    required this.veredicto,
    required this.segundos,
    this.id,
    this.porQueOpcionId,
    this.lineasSubrayadas,
    this.justificacionOpcionId,
    this.respondidoEn,
  });

  final String? id;
  final String tarjetaId;
  final String veredicto;
  final double segundos;
  final int? porQueOpcionId;
  final List<int>? lineasSubrayadas;
  final int? justificacionOpcionId;
  final DateTime? respondidoEn;

  Map<String, dynamic> toJson() {
    // Acota segundos a [0.0, 999.99] para evitar overflow en NUMERIC(5,2) de PostgreSQL.
    final seg = double.parse(segundos.clamp(0.0, 999.99).toStringAsFixed(2));
    return <String, dynamic>{
      if (id != null) 'id': id,
      'tarjeta_id': tarjetaId,
      'veredicto': veredicto,
      'segundos': seg,
      if (porQueOpcionId != null) 'por_que_opcion_id': porQueOpcionId,
      if (lineasSubrayadas != null) 'lineas_subrayadas': lineasSubrayadas,
      if (justificacionOpcionId != null) 'justificacion_opcion_id': justificacionOpcionId,
      if (respondidoEn != null) 'respondido_en': respondidoEn!.toUtc().toIso8601String(),
    };
  }
}

class RecompensaRespuestaDto {
  const RecompensaRespuestaDto({
    required this.xp,
    required this.monedas,
    required this.bonos,
  });

  final int xp;
  final int monedas;
  final List<String> bonos;

  factory RecompensaRespuestaDto.fromJson(Map<String, dynamic> json) => RecompensaRespuestaDto(
    xp: (json['xp'] as num? ?? 0).toInt(),
    monedas: (json['monedas'] as num? ?? 0).toInt(),
    bonos: _comoListaStrings(json['bonos']),
  );
}

class CierreIntentoDto {
  const CierreIntentoDto({
    required this.estado,
    required this.estrellas,
    required this.xpAcreditada,
    required this.monedasAcreditadas,
    required this.indicadores,
    required this.insigniasNuevas,
  });

  final String estado;
  final int estrellas;
  final int xpAcreditada;
  final int monedasAcreditadas;
  final IndicadoresApiDto indicadores;
  final List<String> insigniasNuevas;

  factory CierreIntentoDto.fromJson(Map<String, dynamic> json) => CierreIntentoDto(
    estado: json['estado'] as String,
    estrellas: (json['estrellas'] as num? ?? 0).toInt(),
    xpAcreditada: (json['xp_acreditada'] as num? ?? 0).toInt(),
    monedasAcreditadas: (json['monedas_acreditadas'] as num? ?? 0).toInt(),
    indicadores: IndicadoresApiDto.fromJson(_comoMapa(json['indicadores'])),
    insigniasNuevas: _comoListaStrings(json['insignias_nuevas']),
  );
}

class FundamentoExamenDto {
  const FundamentoExamenDto({required this.id, required this.texto});

  final int id;
  final String texto;

  factory FundamentoExamenDto.fromJson(Map<String, dynamic> json) => FundamentoExamenDto(
    id: (json['id'] as num).toInt(),
    texto: json['texto'] as String,
  );
}

class ContraargumentoInfoDto {
  const ContraargumentoInfoDto({
    required this.replicaJefe,
    required this.fundamentos,
    required this.segundosLimite,
  });

  final String replicaJefe;
  final List<FundamentoExamenDto> fundamentos;
  final double segundosLimite;

  factory ContraargumentoInfoDto.fromJson(Map<String, dynamic> json) => ContraargumentoInfoDto(
    replicaJefe: json['replica_jefe'] as String,
    fundamentos: [
      for (final f in _comoListaMapas(json['fundamentos'])) FundamentoExamenDto.fromJson(f),
    ],
    segundosLimite: (json['segundos_limite'] as num).toDouble(),
  );
}

class TarjetaExamenDto {
  const TarjetaExamenDto({
    required this.id,
    required this.version,
    required this.tipo,
    required this.categoria,
    required this.personajeNombre,
    required this.personajeRol,
    required this.iniciales,
    required this.texto,
    this.evidencia,
  });

  final String id;
  final int version;
  final String tipo;
  final String categoria;
  final String personajeNombre;
  final String personajeRol;
  final String iniciales;
  final String texto;
  final EvidenciaPublicaDto? evidencia;

  factory TarjetaExamenDto.fromJson(Map<String, dynamic> json) => TarjetaExamenDto(
    id: json['id'] as String,
    version: (json['version'] as num? ?? 1).toInt(),
    tipo: json['tipo'] as String? ?? 'normal',
    categoria: json['categoria'] as String? ?? '',
    personajeNombre: json['personaje_nombre'] as String? ?? '',
    personajeRol: json['personaje_rol'] as String? ?? '',
    iniciales: json['iniciales'] as String? ?? '',
    texto: json['texto'] as String,
    evidencia: json['evidencia'] is Map<String, dynamic>
        ? EvidenciaPublicaDto.fromJson(json['evidencia'] as Map<String, dynamic>)
        : null,
  );
}

class DecisionExamenDto {
  const DecisionExamenDto({
    required this.orden,
    required this.horaCrisis,
    required this.tarjeta,
    required this.segundosLimite,
  });

  final int orden;
  final int horaCrisis;
  final TarjetaExamenDto tarjeta;
  final double segundosLimite;

  factory DecisionExamenDto.fromJson(Map<String, dynamic> json) => DecisionExamenDto(
    orden: (json['orden'] as num).toInt(),
    horaCrisis: (json['hora_crisis'] as num).toInt(),
    tarjeta: TarjetaExamenDto.fromJson(_comoMapa(json['tarjeta'])),
    segundosLimite: (json['segundos_limite'] as num).toDouble(),
  );
}

class RespuestaEnvioDto {
  const RespuestaEnvioDto({
    required this.resultado,
    required this.veredictoCorrecto,
    required this.explicacion,
    required this.impacto,
    required this.indicadores,
    required this.recompensa,
    required this.vidas,
    required this.amparoUsado,
    required this.estadoIntento,
    this.siguienteOrden,
    this.cierre,
    this.contraargumento,
    this.siguienteDecision,
  });

  final String resultado;
  final String veredictoCorrecto;
  final String explicacion;
  final IndicadoresApiDto impacto;
  final IndicadoresApiDto indicadores;
  final RecompensaRespuestaDto recompensa;
  final int vidas;
  final bool amparoUsado;
  final String estadoIntento;
  final int? siguienteOrden;
  final CierreIntentoDto? cierre;
  final ContraargumentoInfoDto? contraargumento;
  final DecisionExamenDto? siguienteDecision;

  factory RespuestaEnvioDto.fromJson(Map<String, dynamic> json) => RespuestaEnvioDto(
    resultado: json['resultado'] as String,
    veredictoCorrecto: json['veredicto_correcto'] as String? ?? '',
    explicacion: json['explicacion'] as String? ?? '',
    impacto: IndicadoresApiDto.fromJson(_comoMapa(json['impacto'])),
    indicadores: IndicadoresApiDto.fromJson(_comoMapa(json['indicadores'])),
    recompensa: RecompensaRespuestaDto.fromJson(_comoMapa(json['recompensa'])),
    vidas: (json['vidas'] as num).toInt(),
    amparoUsado: json['amparo_usado'] as bool? ?? false,
    estadoIntento: json['estado_intento'] as String,
    siguienteOrden: (json['siguiente_orden'] as num?)?.toInt(),
    cierre: json['cierre'] is Map<String, dynamic>
        ? CierreIntentoDto.fromJson(json['cierre'] as Map<String, dynamic>)
        : null,
    contraargumento: json['contraargumento'] is Map<String, dynamic>
        ? ContraargumentoInfoDto.fromJson(json['contraargumento'] as Map<String, dynamic>)
        : null,
    siguienteDecision: json['siguiente_decision'] is Map<String, dynamic>
        ? DecisionExamenDto.fromJson(json['siguiente_decision'] as Map<String, dynamic>)
        : null,
  );
}

class EstadoIntentoDto {
  const EstadoIntentoDto({
    required this.id,
    required this.sprintId,
    required this.tipo,
    required this.estado,
    required this.vidas,
    required this.indicadores,
    required this.respuestasCompletadas,
    required this.totalTarjetas,
    required this.xpGanada,
    required this.monedasGanadas,
    required this.claveIntento,
  });

  final String id;
  final int sprintId;
  final String tipo;
  final String estado;
  final int vidas;
  final IndicadoresApiDto indicadores;
  final int respuestasCompletadas;
  final int totalTarjetas;
  final int xpGanada;
  final int monedasGanadas;
  final String claveIntento;

  factory EstadoIntentoDto.fromJson(Map<String, dynamic> json) => EstadoIntentoDto(
    id: json['id'] as String,
    sprintId: (json['sprint_id'] as num).toInt(),
    tipo: json['tipo'] as String,
    estado: json['estado'] as String,
    vidas: (json['vidas'] as num).toInt(),
    indicadores: IndicadoresApiDto.fromJson(_comoMapa(json['indicadores'])),
    respuestasCompletadas: (json['respuestas_completadas'] as num? ?? 0).toInt(),
    totalTarjetas: (json['total_tarjetas'] as num? ?? 10).toInt(),
    xpGanada: (json['xp_ganada'] as num? ?? 0).toInt(),
    monedasGanadas: (json['monedas_ganadas'] as num? ?? 0).toInt(),
    claveIntento: json['clave_intento'] as String? ?? '',
  );
}

class AbandonarIntentoDto {
  const AbandonarIntentoDto({
    required this.id,
    required this.estado,
    required this.mensaje,
  });

  final String id;
  final String estado;
  final String mensaje;

  factory AbandonarIntentoDto.fromJson(Map<String, dynamic> json) => AbandonarIntentoDto(
    id: json['id'] as String,
    estado: json['estado'] as String,
    mensaje: json['mensaje'] as String? ?? '',
  );
}

class UsarComodinDto {
  const UsarComodinDto({
    required this.comodin,
    required this.efecto,
    required this.inventario,
    required this.amparoActivo,
  });

  final String comodin;
  final Map<String, dynamic> efecto;
  final InventarioApiDto inventario;
  final bool amparoActivo;

  List<String> get palabrasTrampa => _comoListaStrings(
    efecto['palabras_trampa'] ?? efecto['array_palabras_trampa'],
  );

  String? get notaAbogado => efecto['nota_abogado'] as String?;

  factory UsarComodinDto.fromJson(Map<String, dynamic> json) => UsarComodinDto(
    comodin: json['comodin'] as String,
    efecto: _comoMapa(json['efecto']),
    inventario: InventarioApiDto.fromJson(_comoMapa(json['inventario'])),
    amparoActivo: json['amparo_activo'] as bool? ?? false,
  );
}

class IniciarExamenDto {
  const IniciarExamenDto({
    required this.intentoId,
    required this.hpJefe,
    required this.vidas,
    required this.tituloCrisis,
    required this.descripcionCrisis,
    required this.decision,
  });

  final String intentoId;
  final int hpJefe;
  final int vidas;
  final String tituloCrisis;
  final String descripcionCrisis;
  final DecisionExamenDto decision;

  factory IniciarExamenDto.fromJson(Map<String, dynamic> json) => IniciarExamenDto(
    intentoId: json['intento_id'] as String,
    hpJefe: (json['hp_jefe'] as num).toInt(),
    vidas: (json['vidas'] as num).toInt(),
    tituloCrisis: json['titulo_crisis'] as String,
    descripcionCrisis: json['descripcion_crisis'] as String,
    decision: DecisionExamenDto.fromJson(_comoMapa(json['decision'])),
  );
}

class ContraargumentoRespuestaDto {
  const ContraargumentoRespuestaDto({
    required this.hpJefe,
    required this.vidas,
    required this.contraargumentoOk,
    this.siguienteDecision,
    this.cierre,
  });

  final int hpJefe;
  final int vidas;
  final bool contraargumentoOk;
  final DecisionExamenDto? siguienteDecision;
  final CierreIntentoDto? cierre;

  factory ContraargumentoRespuestaDto.fromJson(Map<String, dynamic> json) =>
      ContraargumentoRespuestaDto(
        hpJefe: (json['hp_jefe'] as num).toInt(),
        vidas: (json['vidas'] as num).toInt(),
        contraargumentoOk: json['contraargumento_ok'] as bool? ?? false,
        siguienteDecision: json['siguiente_decision'] is Map<String, dynamic>
            ? DecisionExamenDto.fromJson(json['siguiente_decision'] as Map<String, dynamic>)
            : null,
        cierre: json['cierre'] is Map<String, dynamic>
            ? CierreIntentoDto.fromJson(json['cierre'] as Map<String, dynamic>)
            : null,
      );
}

class PausaExamenDto {
  const PausaExamenDto({
    required this.pausado,
    required this.pausadoEn,
    required this.pausaAcumuladaS,
  });

  final bool pausado;
  final DateTime pausadoEn;
  final int pausaAcumuladaS;

  factory PausaExamenDto.fromJson(Map<String, dynamic> json) => PausaExamenDto(
    pausado: json['pausado'] as bool? ?? true,
    pausadoEn: _parseFechaRequerida(json['pausado_en']),
    pausaAcumuladaS: (json['pausa_acumulada_s'] as num? ?? 0).toInt(),
  );
}

class ReanudarExamenDto {
  const ReanudarExamenDto({
    required this.pausado,
    required this.decision,
    required this.segundosRestantes,
  });

  final bool pausado;
  final DecisionExamenDto decision;
  final double segundosRestantes;

  factory ReanudarExamenDto.fromJson(Map<String, dynamic> json) => ReanudarExamenDto(
    pausado: json['pausado'] as bool? ?? false,
    decision: DecisionExamenDto.fromJson(_comoMapa(json['decision'])),
    segundosRestantes: (json['segundos_restantes'] as num).toDouble(),
  );
}

// ---------------------------------------------------------------------------
// 6.7 Sincronización Offline
// ---------------------------------------------------------------------------

class ElementoSyncInputDto {
  const ElementoSyncInputDto({
    required this.intentoId,
    required this.id,
    required this.tarjetaId,
    required this.veredicto,
    required this.segundos,
    this.porQueOpcionId,
    this.lineasSubrayadas,
    this.justificacionOpcionId,
    this.respondidoEn,
  });

  final String intentoId;
  final String id;
  final String tarjetaId;
  final String veredicto;
  final double segundos;
  final int? porQueOpcionId;
  final List<int>? lineasSubrayadas;
  final int? justificacionOpcionId;
  final DateTime? respondidoEn;

  Map<String, dynamic> toJson() {
    final seg = double.parse(segundos.clamp(0.0, 999.99).toStringAsFixed(2));
    return <String, dynamic>{
      'intento_id': intentoId,
      'id': id,
      'tarjeta_id': tarjetaId,
      'veredicto': veredicto,
      'segundos': seg,
      if (porQueOpcionId != null) 'por_que_opcion_id': porQueOpcionId,
      if (lineasSubrayadas != null) 'lineas_subrayadas': lineasSubrayadas,
      if (justificacionOpcionId != null) 'justificacion_opcion_id': justificacionOpcionId,
      if (respondidoEn != null) 'respondido_en': respondidoEn!.toUtc().toIso8601String(),
    };
  }
}

class ResultadoSyncItemDto {
  const ResultadoSyncItemDto({
    required this.id,
    required this.estado,
    this.resultado,
    this.motivo,
  });

  final String id;
  final String estado;
  final String? resultado;
  final String? motivo;

  bool get esIrrecuperable =>
      motivo == 'INTENTO_CERRADO' ||
      motivo == 'YA_RESPONDIDA' ||
      motivo == 'NO_ENCONTRADO' ||
      motivo == 'PETICION_INVALIDA';

  factory ResultadoSyncItemDto.fromJson(Map<String, dynamic> json) => ResultadoSyncItemDto(
    id: json['id'] as String,
    estado: json['estado'] as String,
    resultado: json['resultado'] as String?,
    motivo: json['motivo'] as String?,
  );
}

class JugadorSyncDto {
  const JugadorSyncDto({
    required this.vidas,
    required this.monedas,
    required this.xp,
    required this.nivel,
    required this.rachaActual,
    required this.amparoActivo,
  });

  final int vidas;
  final int monedas;
  final int xp;
  final int nivel;
  final int rachaActual;
  final bool amparoActivo;

  factory JugadorSyncDto.fromJson(Map<String, dynamic> json) => JugadorSyncDto(
    vidas: (json['vidas'] as num).toInt(),
    monedas: (json['monedas'] as num).toInt(),
    xp: (json['xp'] as num).toInt(),
    nivel: (json['nivel'] as num).toInt(),
    rachaActual: (json['racha_actual'] as num).toInt(),
    amparoActivo: json['amparo_activo'] as bool? ?? false,
  );
}

class IntentoSyncDto {
  const IntentoSyncDto({
    required this.id,
    required this.estado,
    required this.indicadores,
    this.cierre,
  });

  final String id;
  final String estado;
  final IndicadoresApiDto indicadores;
  final CierreIntentoDto? cierre;

  factory IntentoSyncDto.fromJson(Map<String, dynamic> json) => IntentoSyncDto(
    id: json['id'] as String,
    estado: json['estado'] as String,
    indicadores: IndicadoresApiDto.fromJson(_comoMapa(json['indicadores'])),
    cierre: json['cierre'] is Map<String, dynamic>
        ? CierreIntentoDto.fromJson(json['cierre'] as Map<String, dynamic>)
        : null,
  );
}

class SyncRespuestasDto {
  const SyncRespuestasDto({
    required this.resultados,
    required this.jugador,
    required this.intentos,
  });

  final List<ResultadoSyncItemDto> resultados;
  final JugadorSyncDto jugador;
  final List<IntentoSyncDto> intentos;

  factory SyncRespuestasDto.fromJson(Map<String, dynamic> json) => SyncRespuestasDto(
    resultados: [
      for (final r in _comoListaMapas(json['resultados'])) ResultadoSyncItemDto.fromJson(r),
    ],
    jugador: JugadorSyncDto.fromJson(_comoMapa(json['jugador'])),
    intentos: [
      for (final i in _comoListaMapas(json['intentos'])) IntentoSyncDto.fromJson(i),
    ],
  );
}

// ---------------------------------------------------------------------------
// 6.8 Tienda y 6.9 Apelaciones
// ---------------------------------------------------------------------------

class ComodinTiendaDto {
  const ComodinTiendaDto({
    required this.clave,
    required this.nombre,
    required this.descripcion,
    required this.precio,
    required this.permitidoEnExamen,
  });

  final String clave;
  final String nombre;
  final String descripcion;
  final int precio;
  final bool permitidoEnExamen;

  factory ComodinTiendaDto.fromJson(Map<String, dynamic> json) => ComodinTiendaDto(
    clave: json['clave'] as String,
    nombre: json['nombre'] as String,
    descripcion: json['descripcion'] as String? ?? '',
    precio: (json['precio'] as num).toInt(),
    permitidoEnExamen: json['permitido_en_examen'] as bool? ?? false,
  );
}

class CompraApiDto {
  const CompraApiDto({required this.monedas, required this.inventario});

  final int monedas;
  final InventarioApiDto inventario;

  factory CompraApiDto.fromJson(Map<String, dynamic> json) => CompraApiDto(
    monedas: (json['monedas'] as num).toInt(),
    inventario: InventarioApiDto.fromJson(_comoMapa(json['inventario'])),
  );
}

class ApelacionResumenDto {
  const ApelacionResumenDto({
    required this.id,
    required this.tarjetaId,
    required this.tarjetaVersion,
    required this.etapa,
    required this.proximaRevision,
    required this.estado,
  });

  final String id;
  final String tarjetaId;
  final int tarjetaVersion;
  final int etapa;
  final DateTime proximaRevision;
  final String estado;

  factory ApelacionResumenDto.fromJson(Map<String, dynamic> json) => ApelacionResumenDto(
    id: json['id'] as String,
    tarjetaId: json['tarjeta_id'] as String,
    tarjetaVersion: (json['tarjeta_version'] as num? ?? 1).toInt(),
    etapa: (json['etapa'] as num).toInt(),
    proximaRevision: _parseFechaRequerida(json['proxima_revision']),
    estado: json['estado'] as String,
  );
}

class BuzonApelacionesDto {
  const BuzonApelacionesDto({required this.vencidas, required this.proximas});

  final List<ApelacionResumenDto> vencidas;
  final List<ApelacionResumenDto> proximas;

  factory BuzonApelacionesDto.fromJson(Map<String, dynamic> json) => BuzonApelacionesDto(
    vencidas: [
      for (final a in _comoListaMapas(json['vencidas'])) ApelacionResumenDto.fromJson(a),
    ],
    proximas: [
      for (final a in _comoListaMapas(json['proximas'])) ApelacionResumenDto.fromJson(a),
    ],
  );
}

class DetalleApelacionDto {
  const DetalleApelacionDto({
    required this.id,
    required this.etapa,
    required this.tarjetaId,
    required this.tarjetaVersion,
    required this.texto,
    required this.categoria,
    required this.personajeNombre,
    required this.personajeRol,
    required this.iniciales,
    this.evidencia,
  });

  final String id;
  final int etapa;
  final String tarjetaId;
  final int tarjetaVersion;
  final String texto;
  final String categoria;
  final String personajeNombre;
  final String personajeRol;
  final String iniciales;
  final EvidenciaPublicaDto? evidencia;

  factory DetalleApelacionDto.fromJson(Map<String, dynamic> json) => DetalleApelacionDto(
    id: json['id'] as String,
    etapa: (json['etapa'] as num).toInt(),
    tarjetaId: json['tarjeta_id'] as String,
    tarjetaVersion: (json['tarjeta_version'] as num? ?? 1).toInt(),
    texto: json['texto'] as String,
    categoria: json['categoria'] as String? ?? '',
    personajeNombre: json['personaje_nombre'] as String? ?? '',
    personajeRol: json['personaje_rol'] as String? ?? '',
    iniciales: json['iniciales'] as String? ?? '',
    evidencia: json['evidencia'] is Map<String, dynamic>
        ? EvidenciaPublicaDto.fromJson(json['evidencia'] as Map<String, dynamic>)
        : null,
  );
}

class JuicioRespuestaDto {
  const JuicioRespuestaDto({
    required this.resultado,
    required this.vidaRecuperada,
    required this.etapa,
    required this.estado,
    required this.vidas,
    this.proximaRevision,
  });

  final String resultado;
  final bool vidaRecuperada;
  final int etapa;
  final DateTime? proximaRevision;
  final String estado;
  final int vidas;

  factory JuicioRespuestaDto.fromJson(Map<String, dynamic> json) => JuicioRespuestaDto(
    resultado: json['resultado'] as String,
    vidaRecuperada: json['vida_recuperada'] as bool? ?? false,
    etapa: (json['etapa'] as num).toInt(),
    proximaRevision: _parseFecha(json['proxima_revision']),
    estado: json['estado'] as String,
    vidas: (json['vidas'] as num).toInt(),
  );
}

// ---------------------------------------------------------------------------
// 6.10 Administración
// ---------------------------------------------------------------------------

class TarjetaAdminDto {
  const TarjetaAdminDto({
    required this.id,
    required this.version,
    required this.sprintId,
    required this.tipo,
    required this.categoria,
    required this.personajeNombre,
    required this.personajeRol,
    required this.iniciales,
    required this.texto,
    required this.explicacion,
    required this.notaAbogado,
    required this.arrayPalabrasTrampa,
    required this.contenidoInteractivo,
    required this.activa,
    required this.actualizadoEn,
  });

  final String id;
  final int version;
  final int sprintId;
  final String tipo;
  final String categoria;
  final String personajeNombre;
  final String personajeRol;
  final String iniciales;
  final String texto;
  final String explicacion;
  final String notaAbogado;
  final List<String> arrayPalabrasTrampa;
  final Map<String, dynamic> contenidoInteractivo;
  final bool activa;
  final DateTime actualizadoEn;

  factory TarjetaAdminDto.fromJson(Map<String, dynamic> json) => TarjetaAdminDto(
    id: json['id'] as String,
    version: (json['version'] as num).toInt(),
    sprintId: (json['sprint_id'] as num).toInt(),
    tipo: json['tipo'] as String,
    categoria: json['categoria'] as String? ?? '',
    personajeNombre: json['personaje_nombre'] as String? ?? '',
    personajeRol: json['personaje_rol'] as String? ?? '',
    iniciales: json['iniciales'] as String? ?? '',
    texto: json['texto'] as String,
    explicacion: json['explicacion'] as String? ?? '',
    notaAbogado: json['nota_abogado'] as String? ?? '',
    arrayPalabrasTrampa: _comoListaStrings(json['array_palabras_trampa']),
    contenidoInteractivo: _comoMapa(json['contenido_interactivo']),
    activa: json['activa'] as bool? ?? false,
    actualizadoEn: _parseFechaRequerida(json['actualizado_en']),
  );
}

class ComodinAdminDto {
  const ComodinAdminDto({
    required this.clave,
    required this.nombre,
    required this.descripcion,
    required this.precio,
    required this.permitidoEnExamen,
    required this.activo,
  });

  final String clave;
  final String nombre;
  final String descripcion;
  final int precio;
  final bool permitidoEnExamen;
  final bool activo;

  factory ComodinAdminDto.fromJson(Map<String, dynamic> json) => ComodinAdminDto(
    clave: json['clave'] as String,
    nombre: json['nombre'] as String,
    descripcion: json['descripcion'] as String? ?? '',
    precio: (json['precio'] as num).toInt(),
    permitidoEnExamen: json['permitido_en_examen'] as bool? ?? false,
    activo: json['activo'] as bool? ?? true,
  );
}

class MetricasAdminDto {
  const MetricasAdminDto({
    required this.tasaAciertoTarjetas,
    required this.quiebrasPorSprint,
    required this.retencionApelaciones,
  });

  final List<Map<String, dynamic>> tasaAciertoTarjetas;
  final List<Map<String, dynamic>> quiebrasPorSprint;
  final Map<String, dynamic> retencionApelaciones;

  factory MetricasAdminDto.fromJson(Map<String, dynamic> json) => MetricasAdminDto(
    tasaAciertoTarjetas: _comoListaMapas(json['tasa_acierto_tarjetas']),
    quiebrasPorSprint: _comoListaMapas(json['quiebras_por_sprint']),
    retencionApelaciones: _comoMapa(json['retencion_apelaciones']),
  );
}
