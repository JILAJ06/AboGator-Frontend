import 'package:material_ui/material_ui.dart' show Color, ThemeMode;

import '../../core/tema/colores_marca.dart';
import '../modelos/ajustes.dart';
import '../modelos/ajustes_notificaciones.dart';
import '../modelos/articulo_tienda.dart';
import '../modelos/estado_startup.dart';
import '../modelos/examen.dart';
import '../modelos/insignia.dart';
import '../modelos/modulo.dart';
import '../modelos/resultado_examen.dart';
import '../modelos/tarjeta.dart';
import '../modelos/usuario.dart';
import '../modelos/vidas.dart';
import '../red/dtos_api.dart';

/// Mapeadores puros entre DTOs del contrato backend (47 endpoints) y los
/// modelos de dominio de la app Flutter.
abstract final class MapeadoresApi {
  static PerfilUsuario perfilDesdeApi(String valor) => switch (valor) {
    'estudiante' => PerfilUsuario.estudiante,
    'legal' => PerfilUsuario.legal,
    _ => PerfilUsuario.desarrollador,
  };

  static String perfilHaciaApi(PerfilUsuario perfil) => perfil.name;

  static Usuario usuarioDesdeDto(UsuarioApiDto dto) => Usuario(
    id: dto.id,
    nombre: dto.nombre,
    correo: dto.correo,
    perfil: perfilDesdeApi(dto.perfil),
    nivel: dto.nivel,
    xp: dto.xp,
    racha: dto.rachaActual,
  );

  static Color colorModulo(String colorToken, int numero) {
    switch (colorToken) {
      case 'modulo-1':
        return ColoresModulo.proteccionDeDatos;
      case 'modulo-2':
        return ColoresModulo.licenciasYPropiedadIntelectual;
      case 'modulo-3':
        return ColoresModulo.delitosInformaticos;
      case 'modulo-4':
        return ColoresModulo.contratosDigitales;
      case 'modulo-5':
        return ColoresModulo.auditoriaYCumplimiento;
      default:
        final indice = (numero - 1).clamp(0, ColoresModulo.enOrden.length - 1);
        return ColoresModulo.enOrden[indice];
    }
  }

  static EstadoSprint estadoSprintDesdeApi(String estado, {required bool marcarEnCurso}) =>
      switch (estado) {
        'completado' => EstadoSprint.completado,
        'disponible' => marcarEnCurso ? EstadoSprint.enCurso : EstadoSprint.disponible,
        _ => EstadoSprint.bloqueado,
      };

  static Sprint sprintDesdeDto(SprintApiDto dto, {required bool marcarEnCurso}) => Sprint(
    id: '${dto.id}',
    titulo: dto.titulo,
    objetivo: dto.objetivo,
    tarjetasNormales: dto.esExamen ? 10 : 6,
    tarjetasConEvidencia: dto.esExamen ? 0 : 3,
    dilemas: dto.esExamen ? 0 : 1,
    monedasMaximas: dto.esExamen ? 100 : 60,
    minutosEstimados: 4,
    estado: estadoSprintDesdeApi(dto.estado, marcarEnCurso: marcarEnCurso),
    estrellas: dto.estrellas.clamp(0, Sprint.maximoEstrellas),
    esExamenFinal: dto.esExamen,
  );

  static EstadoStartup estadoStartupDesdeDto(IndicadoresApiDto dto) => EstadoStartup(
    presupuesto: dto.presupuesto.clamp(0, 100),
    reputacion: dto.reputacion.clamp(0, 100),
    velocidad: dto.velocidad.clamp(0, 100),
    riesgoLegal: dto.riesgoLegal.clamp(0, 100),
  );

  static Vidas vidasDesdeEstado(EstadoJugadorDto dto, {DateTime? ahora}) {
    final proxima = dto.proximaVidaEn;
    Duration? falta;
    if (dto.vidas < dto.vidasMax && proxima != null) {
      final diff = proxima.difference((ahora ?? DateTime.now()).toUtc());
      falta = diff.isNegative ? Duration.zero : diff;
    }
    return Vidas(cantidad: dto.vidas.clamp(0, Vidas.maximo), faltaParaProxima: falta);
  }

  static Comodin? comodinDesdeClave(String clave) => switch (clave) {
    'lupa' => Comodin.lupaAuditor,
    'abogado' => Comodin.abogadoSenior,
    'amparo' => Comodin.amparo,
    _ => null,
  };

  static String claveDesdeComodin(Comodin comodin) => switch (comodin) {
    Comodin.lupaAuditor => 'lupa',
    Comodin.abogadoSenior => 'abogado',
    Comodin.amparo => 'amparo',
  };

  /// Mapea el `articuloId` de la UI (`congelar-racha`) a la clave del backend (`congelar_racha`).
  static String claveBackendDesdeArticuloId(String articuloId) => switch (articuloId) {
    ArticuloTienda.idCongelarRacha => 'congelar_racha',
    _ => articuloId,
  };

  static String articuloIdDesdeClaveBackend(String clave) => switch (clave) {
    'congelar_racha' => ArticuloTienda.idCongelarRacha,
    _ => clave,
  };

  static ArticuloTienda articuloDesdeDto(ComodinTiendaDto dto) => ArticuloTienda(
    id: articuloIdDesdeClaveBackend(dto.clave),
    comodin: comodinDesdeClave(dto.clave),
    nombre: dto.nombre,
    descripcion: dto.descripcion,
    precio: dto.precio,
  );

  static Map<Comodin, int> comodinesDesdeInventario(InventarioApiDto inv) => <Comodin, int>{
    Comodin.lupaAuditor: inv.lupa,
    Comodin.abogadoSenior: inv.abogado,
    Comodin.amparo: inv.amparo,
  };

  static TipoTarjeta tipoTarjetaDesdeApi(String tipo) => switch (tipo) {
    'evidencia' => TipoTarjeta.evidencia,
    'justificacion' => TipoTarjeta.justificacion,
    _ => TipoTarjeta.normal,
  };

  static Veredicto veredictoDesdeApi(String valor) =>
      Veredicto.values.where((v) => v.name == valor).firstOrNull ?? Veredicto.ilegal;

  static Tarjeta tarjetaDesdePaquete(PaqueteTarjetaDto dto, ResolucionDescifradaDto resolucion) {
    final tipo = tipoTarjetaDesdeApi(dto.tipo);
    Veredicto respuestaCorrecta = Veredicto.ilegal;
    var impactoAcierto = const ImpactoTarjeta();
    var impactoFallo = const ImpactoTarjeta();
    var impactoParcial = const ImpactoTarjeta();

    for (final entry in resolucion.veredictos.entries) {
      final impacto = ImpactoTarjeta(
        presupuesto: entry.value.dPresupuesto,
        reputacion: entry.value.dReputacion,
        velocidad: entry.value.dVelocidad,
        riesgoLegal: entry.value.dRiesgo,
      );
      switch (entry.value.resultado) {
        case 'correcto':
          respuestaCorrecta = veredictoDesdeApi(entry.key);
          impactoAcierto = impacto;
        case 'parcial':
          impactoParcial = impacto;
        case 'incorrecto':
          impactoFallo = impacto;
      }
    }

    EvidenciaTarjeta? evidencia;
    if (dto.evidencia != null) {
      final ev = dto.evidencia!;
      evidencia = EvidenciaTarjeta(
        archivo: ev.nombreArchivo,
        lineas: ev.contenidoTexto.split(RegExp(r'\r?\n')),
        lineasClave: resolucion.lineasInfractoras ?? const [],
        mensajeAcierto: 'Identificaste la evidencia infractora.',
        mensajeFallo: 'Esa línea no contiene la infracción principal.',
      );
    }

    MicroPregunta? microPregunta;
    Justificacion? justificacion;
    final mp = dto.microPregunta;
    if (mp != null && mp.opciones.isNotEmpty) {
      final opcionesTexto = [for (final op in mp.opciones) op.texto];
      final idsOpciones = [for (final op in mp.opciones) op.id];
      final idCorrecto = resolucion.opcionCorrectaMicroPregunta;
      final indice = idCorrecto == null
          ? 0
          : mp.opciones.indexWhere((op) => op.id == idCorrecto).clamp(0, mp.opciones.length - 1);
      if (tipo == TipoTarjeta.justificacion || mp.tipo == 'justificacion') {
        justificacion = Justificacion(
          opciones: opcionesTexto,
          indiceCorrecto: indice,
          idsOpciones: idsOpciones,
        );
      } else {
        microPregunta = MicroPregunta(
          enunciado: mp.enunciado,
          opciones: opcionesTexto,
          indiceCorrecto: indice,
          idsOpciones: idsOpciones,
        );
      }
    }

    return Tarjeta(
      id: dto.tarjetaId,
      tipo: tipo,
      etiquetaCaso: 'CASO ${dto.orden} · ${dto.categoria.toUpperCase()}',
      personaje: dto.personajeNombre,
      rol: dto.personajeRol,
      iniciales: dto.iniciales.isEmpty ? null : dto.iniciales,
      texto: dto.texto,
      tema: dto.categoria,
      respuestaCorrecta: respuestaCorrecta,
      explicacion: resolucion.explicacion,
      evidencia: evidencia,
      impactoAcierto: impactoAcierto,
      impactoFallo: impactoFallo,
      impactoParcial: impactoParcial,
      microPregunta: microPregunta,
      justificacion: justificacion,
      comodinesRemotos: true,
    );
  }

  static Tarjeta tarjetaDesdeDetalleApelacion(DetalleApelacionDto dto) {
    final ev = dto.evidencia;
    return Tarjeta(
      id: dto.tarjetaId,
      tipo: ev == null ? TipoTarjeta.normal : TipoTarjeta.evidencia,
      etiquetaCaso: 'APELACIÓN · ${dto.categoria.toUpperCase()}',
      personaje: dto.personajeNombre,
      rol: dto.personajeRol,
      iniciales: dto.iniciales.isEmpty ? null : dto.iniciales,
      texto: dto.texto,
      tema: dto.categoria,
      // El veredicto definitivo en apelaciones siempre lo decide el servidor en
      // `POST /v1/apelaciones/{id}/juicios`.
      respuestaCorrecta: Veredicto.ilegal,
      explicacion: '',
      evidencia: ev == null
          ? null
          : EvidenciaTarjeta(
              archivo: ev.nombreArchivo,
              lineas: ev.contenidoTexto.split(RegExp(r'\r?\n')),
              lineasClave: const [],
              mensajeAcierto: '',
              mensajeFallo: '',
            ),
    );
  }

  static DecisionCrisis decisionCrisisDesdeDto(DecisionExamenDto dto, {double? segundosRestantes}) {
    final t = dto.tarjeta;
    // Restar 2 s visuales de tolerancia de red como recomienda Sección 5.5,
    // con mínimo de 1 s.
    final baseSegundos = segundosRestantes ?? dto.segundosLimite;
    final limiteVisual = (baseSegundos - 2.0).clamp(1.0, 300.0);
    return DecisionCrisis(
      id: t.id,
      indice: dto.orden,
      hora: dto.horaCrisis,
      limite: Duration(milliseconds: (limiteVisual * 1000).round()),
      etiquetaCaso: 'CRISIS ${dto.orden} · ${t.categoria.toUpperCase()}',
      personaje: t.personajeNombre,
      rol: t.personajeRol,
      iniciales: t.iniciales.isEmpty ? null : t.iniciales,
      texto: t.texto,
    );
  }

  static Certificado certificadoDesdeDto(CertificadoApiDto dto, {int aciertos = 10}) => Certificado(
    folio: dto.folio,
    moduloId: '${dto.moduloNumero}',
    nombreModulo: dto.moduloTitulo,
    nombrePersona: dto.nombreUsuario,
    aciertos: aciertos,
    totalDecisiones: 10,
    fecha: dto.emitidoEn,
  );

  static Insignia insigniaDesdeDto(InsigniaApiDto dto) {
    final iconoFigma = switch (dto.icono) {
      'primer_sprint' => 'shield-check',
      'racha_7' => 'flame',
      'sprint_perfecto' => 'trophy',
      'modulo_aprobado' => 'trophy',
      _ => dto.icono.isEmpty ? 'star' : dto.icono,
    };
    return Insignia(
      id: dto.clave,
      nombre: dto.nombre,
      icono: iconoFigma,
      desbloqueada: dto.obtenida,
    );
  }

  static PreferenciasApiDto preferenciasDesdeLocal({
    required Ajustes ajustes,
    required AjustesNotificaciones notificaciones,
  }) => PreferenciasApiDto(
    modoOscuro: ajustes.modoTema == ThemeMode.dark,
    escalaTexto: (ajustes.escalaTexto / 100.0).clamp(1.0, 2.0),
    botonesEnLugarDeDeslizar: ajustes.soloBotones,
    haptica: ajustes.haptica,
    tiempoExtendido: ajustes.tiempoExtendido,
    reducirAnimaciones: ajustes.reducirAnimaciones,
    notifRacha: notificaciones.rachaEnRiesgo && notificaciones.activadas,
    notifApelaciones: notificaciones.apelaciones && notificaciones.activadas,
    notifVidas: notificaciones.activadas,
  );

  static Ajustes ajustesDesdePreferencias(PreferenciasApiDto dto, {Ajustes? base}) {
    final pct = (dto.escalaTexto * 100).round();
    var cercana = Ajustes.escalas.first;
    var mejorDiff = (pct - cercana).abs();
    for (final e in Ajustes.escalas) {
      final d = (pct - e).abs();
      if (d < mejorDiff) {
        mejorDiff = d;
        cercana = e;
      }
    }
    return Ajustes(
      modoTema: dto.modoOscuro
          ? ThemeMode.dark
          : (base?.modoTema == ThemeMode.light ? ThemeMode.light : ThemeMode.system),
      escalaTexto: cercana,
      soloBotones: dto.botonesEnLugarDeDeslizar,
      haptica: dto.haptica,
      tiempoExtendido: dto.tiempoExtendido,
      reducirAnimaciones: dto.reducirAnimaciones,
    );
  }

  static AjustesNotificaciones notificacionesDesdePreferencias(
    PreferenciasApiDto dto, {
    AjustesNotificaciones? base,
  }) {
    final prev = base ?? const AjustesNotificaciones();
    final alguna = dto.notifRacha || dto.notifApelaciones || dto.notifVidas;
    return prev.copyWith(
      rachaEnRiesgo: dto.notifRacha,
      apelaciones: dto.notifApelaciones,
      activadas: alguna,
      decidido: prev.decidido || alguna,
    );
  }
}
