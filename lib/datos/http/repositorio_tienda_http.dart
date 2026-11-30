import '../modelos/articulo_tienda.dart';
import '../modelos/excepcion_tienda.dart';
import '../modelos/resultado_compra.dart';
import '../red/api_abogator.dart';
import '../red/error_api.dart';
import '../repositorios/repositorio_tienda.dart';
import 'mapeadores_api.dart';

/// Implementación HTTP de [RepositorioTienda] contra:
/// - `GET /v1/tienda`
/// - `POST /v1/tienda/compras`
/// - `GET /v1/me/estado` (monedas)
/// - `GET /v1/me/inventario` (comodines y `congelar_racha`)
class RepositorioTiendaHttp implements RepositorioTienda {
  RepositorioTiendaHttp(this._api);

  final ApiAbogator _api;

  @override
  Future<List<ArticuloTienda>> obtenerArticulos() async {
    final items = await _api.obtenerTienda();
    return [for (final dto in items) MapeadoresApi.articuloDesdeDto(dto)];
  }

  @override
  Future<int> obtenerMonedas() async {
    final estado = await _api.obtenerEstado();
    return estado.monedas;
  }

  @override
  Future<int> sumarMonedas(int cantidad) => obtenerMonedas();

  @override
  Future<Map<Comodin, int>> obtenerComodines() async {
    final inv = await _api.obtenerInventario();
    return MapeadoresApi.comodinesDesdeInventario(inv);
  }

  @override
  Future<void> consumirComodin(Comodin comodin) async {
    // En modo HTTP los comodines se consumen en el servidor mediante
    // `POST /v1/intentos/{id}/comodines` desde `RepositorioTarjetasHttp.usarComodin`.
  }

  @override
  Future<int> obtenerCongeladoresRacha() async {
    final inv = await _api.obtenerInventario();
    return inv.congelarRacha;
  }

  @override
  Future<ResultadoCompra> comprarArticulo(String articuloId) =>
      comprarCantidad(articuloId, cantidad: 1);

  /// Compra `1..10` unidades de un artículo (`POST /v1/tienda/compras`).
  Future<ResultadoCompra> comprarCantidad(String articuloId, {int cantidad = 1}) async {
    final articulos = await obtenerArticulos();
    final articulo = articulos.where((a) => a.id == articuloId).firstOrNull;
    if (articulo == null) {
      throw const ExcepcionTienda(MotivoExcepcionTienda.articuloInexistente);
    }

    final claveBackend = MapeadoresApi.claveBackendDesdeArticuloId(articuloId);
    try {
      final res = await _api.comprarComodin(comodin: claveBackend, cantidad: cantidad);
      final cantidadNueva = switch (claveBackend) {
        'lupa' => res.inventario.lupa,
        'abogado' => res.inventario.abogado,
        'amparo' => res.inventario.amparo,
        'congelar_racha' => res.inventario.congelarRacha,
        _ => 0,
      };
      return ResultadoCompra(
        articulo: articulo,
        cantidadNueva: cantidadNueva,
        monedasRestantes: res.monedas,
      );
    } on ExcepcionApi catch (e) {
      if (e.codigo == CodigoErrorApi.saldoInsuficiente) {
        throw const ExcepcionTienda(MotivoExcepcionTienda.monedasInsuficientes);
      }
      if (e.codigo == CodigoErrorApi.noEncontrado) {
        throw const ExcepcionTienda(MotivoExcepcionTienda.articuloInexistente);
      }
      rethrow;
    }
  }
}
