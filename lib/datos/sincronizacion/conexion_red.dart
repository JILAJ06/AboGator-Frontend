import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

import 'servicio_conexion.dart';

/// Implementación real de [ServicioConexion] respaldada por `connectivity_plus`.
///
/// Detecta transiciones entre sin conexión y en línea para disparar
/// automáticamente `POST /v1/sync/respuestas` al reconectar.
class ConexionRed implements ServicioConexion {
  ConexionRed({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity() {
    unawaited(_inicializar());
  }

  final Connectivity _connectivity;
  final _cambios = StreamController<EstadoConexion>.broadcast();
  StreamSubscription<List<ConnectivityResult>>? _suscripcion;
  EstadoConexion _estado = EstadoConexion.enLinea;

  @override
  EstadoConexion get estado => _estado;

  @override
  Stream<EstadoConexion> get cambios => _cambios.stream;

  Future<void> _inicializar() async {
    try {
      final inicial = await _connectivity.checkConnectivity();
      _actualizar(_mapear(inicial));
      _suscripcion = _connectivity.onConnectivityChanged.listen(
        (resultados) => _actualizar(_mapear(resultados)),
      );
    } on Object {
      // Si el plugin no está disponible en el entorno actual, conservamos el último estado.
    }
  }

  static EstadoConexion _mapear(List<ConnectivityResult> resultados) {
    final hayRed = resultados.any((r) => r != ConnectivityResult.none);
    return hayRed ? EstadoConexion.enLinea : EstadoConexion.sinConexion;
  }

  void _actualizar(EstadoConexion nuevo) {
    if (nuevo == _estado || _cambios.isClosed) return;
    _estado = nuevo;
    _cambios.add(nuevo);
  }

  Future<void> cerrar() async {
    await _suscripcion?.cancel();
    await _cambios.close();
  }
}
