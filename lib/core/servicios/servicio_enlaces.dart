import 'dart:async';

import 'package:app_links/app_links.dart';

import '../../app/rutas.dart';

/// Traduce enlaces profundos de la app a rutas internas de `GoRouter`.
///
/// Soporta:
/// - `abogator://restablecer?token=<TOKEN>` → `/recuperar/nueva?token=<TOKEN>`
/// - `https://<host>/restablecer?token=<TOKEN>` (App Links / Universal Links)
/// - `abogator://buzon/<apelacionId>` → `/buzon/<apelacionId>`
String? parsearEnlaceProfundo(Uri uri) {
  final esquema = uri.scheme.toLowerCase();
  final host = uri.host.toLowerCase();
  final ruta = uri.path.toLowerCase();

  final esRestablecer =
      (esquema == 'abogator' && (host == 'restablecer' || ruta == '/restablecer')) ||
      ((esquema == 'https' || esquema == 'http') &&
          (ruta == '/restablecer' || ruta == '/v1/auth/restablecer'));

  if (esRestablecer) {
    final token = uri.queryParameters['token']?.trim() ?? '';
    if (token.isEmpty) return Rutas.recuperarCaducado;
    return Rutas.recuperarNuevaCon(token);
  }

  if (esquema == 'abogator' && host == 'buzon') {
    final segmentos = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segmentos.isEmpty) return Rutas.buzon;
    return Rutas.juicioApelacionDe(segmentos.first);
  }

  return null;
}

/// Escucha deep links entrantes (`app_links`) en frío y en caliente.
class ServicioEnlaces {
  ServicioEnlaces({
    Future<Uri?> Function()? enlaceInicial,
    Stream<Uri> Function()? flujoEnlaces,
  }) : _enlaceInicial = enlaceInicial,
       _flujoEnlaces = flujoEnlaces;

  final Future<Uri?> Function()? _enlaceInicial;
  final Stream<Uri> Function()? _flujoEnlaces;

  AppLinks? _appLinks;
  StreamSubscription<Uri>? _suscripcion;

  /// Empieza a escuchar enlaces profundos y notifica la ruta interna resuelta.
  Future<void> iniciar(void Function(String ruta) alNavegar) async {
    try {
      final inicial = await (_enlaceInicial != null
          ? _enlaceInicial()
          : (_appLinks ??= AppLinks()).getInitialLink());
      if (inicial != null) {
        final ruta = parsearEnlaceProfundo(inicial);
        if (ruta != null) alNavegar(ruta);
      }

      await _suscripcion?.cancel();
      final flujo = _flujoEnlaces != null
          ? _flujoEnlaces()
          : (_appLinks ??= AppLinks()).uriLinkStream;
      _suscripcion = flujo.listen((uri) {
        final ruta = parsearEnlaceProfundo(uri);
        if (ruta != null) alNavegar(ruta);
      });
    } on Object {
      // Si el entorno no expone plataforma de enlaces (p. ej. pruebas sin canal),
      // se ignora sin afectar el arranque.
    }
  }

  Future<void> cerrar() async {
    await _suscripcion?.cancel();
    _suscripcion = null;
  }
}
