import '../modelos/vidas.dart';
import '../red/api_abogator.dart';
import '../repositorios/repositorio_vidas.dart';
import 'mapeadores_api.dart';

/// Implementación HTTP de [RepositorioVidas] basada en `GET /v1/me/estado`.
///
/// El servidor es la única fuente de verdad de vidas y regeneración lazy
/// (`proxima_vida_en`).
class RepositorioVidasHttp implements RepositorioVidas {
  RepositorioVidasHttp(this._api, {DateTime Function()? ahora}) : _ahora = ahora;

  final ApiAbogator _api;
  final DateTime Function()? _ahora;

  @override
  Future<Vidas> obtenerVidas() async {
    final estado = await _api.obtenerEstado();
    return MapeadoresApi.vidasDesdeEstado(estado, ahora: _ahora?.call());
  }

  @override
  Future<Vidas> guardarVidas(int cantidad) => obtenerVidas();

  @override
  Future<Vidas> recuperarVida() => obtenerVidas();
}
