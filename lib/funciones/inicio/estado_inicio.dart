import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../datos/modelos/modulo.dart';
import '../../datos/modelos/vidas.dart';
import '../../datos/red/dtos_api.dart';
import '../../datos/repositorios/proveedores_repositorios.dart';

/// Datos que muestra el Inicio, pedidos en paralelo a los repositorios.
class DatosInicio {
  const DatosInicio({
    required this.modulos,
    required this.monedas,
    required this.vidas,
    required this.apelacionesPendientes,
    this.retoDiario,
  });

  final List<Modulo> modulos;
  final int monedas;
  final Vidas vidas;
  final int apelacionesPendientes;

  /// Reto diario en vivo desde `GET /v1/retos/hoy` (`null` en modo mock o si falló).
  final RetoDiarioDto? retoDiario;
}

/// Carga los datos del Inicio. Para reintentar: `ref.invalidate(datosInicioProvider)`.
final datosInicioProvider = FutureProvider.autoDispose<DatosInicio>((ref) async {
  final progreso = ref.watch(repositorioProgresoProvider);
  final tienda = ref.watch(repositorioTiendaProvider);
  final vidas = ref.watch(repositorioVidasProvider);
  final apelaciones = ref.watch(repositorioApelacionesProvider);

  Future<RetoDiarioDto?> cargarReto() async {
    if (!usarBackendReal) return null;
    try {
      return await ref.read(apiAbogatorProvider).obtenerRetoHoy();
    } on Object {
      return null;
    }
  }

  final (modulos, monedas, vidasActuales, buzon, reto) = await (
    progreso.obtenerModulos(),
    tienda.obtenerMonedas(),
    vidas.obtenerVidas(),
    apelaciones.obtenerBuzon(),
    cargarReto(),
  ).wait;

  return DatosInicio(
    modulos: modulos,
    monedas: monedas,
    vidas: vidasActuales,
    // El botón Buzón muestra el total del Buzón.
    apelacionesPendientes: buzon.total,
    retoDiario: reto,
  );
});

/// Precisión del usuario para "Tu semana" (Inicio en tablet), del Perfil. Va
/// aparte de [datosInicioProvider] para que, si el Perfil falla o tarda, el
/// Inicio se muestre igual (con "—").
final precisionInicioProvider = FutureProvider.autoDispose<int>((ref) async {
  final perfil = await ref.watch(repositorioPerfilProvider).obtenerPerfil();
  return perfil.precision;
});
