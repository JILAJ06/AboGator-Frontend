import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/rutas.dart';
import '../../datos/modelos/usuario.dart';
import '../../datos/repositorios/proveedores_repositorios.dart';
import '../../datos/repositorios/repositorio_autenticacion.dart';
import '../../datos/repositorios/repositorio_onboarding.dart';
import '../acceso/bootstrap_sesion.dart';
import '../acceso/sesion.dart';

/// Reglas del flujo de bienvenida (Splash → Onboarding → Inicio de sesión o Inicio).
/// Las pantallas solo piden el destino y navegan.
class FlujoBienvenida {
  const FlujoBienvenida(
    this._onboarding, {
    RepositorioAutenticacion? autenticacion,
    void Function(Usuario usuario)? alRestaurarSesion,
  }) : _autenticacion = autenticacion,
       _alRestaurarSesion = alRestaurarSesion;

  /// Tiempo que se muestra el Splash antes de avanzar.
  static const Duration duracionSplash = Duration(seconds: 2);

  final RepositorioOnboarding _onboarding;
  final RepositorioAutenticacion? _autenticacion;
  final void Function(Usuario usuario)? _alRestaurarSesion;

  /// A dónde ir al terminar el Splash: al onboarding la primera vez; si ya se
  /// vio y existe una sesión válida guardada, restaura la sesión y va al Inicio;
  /// de lo contrario va al inicio de sesión.
  Future<String> destinoTrasSplash() async {
    if (!await _onboarding.fueVisto()) return Rutas.onboarding;
    if (_autenticacion != null) {
      try {
        final usuario = await _autenticacion.usuarioActual();
        if (usuario != null) {
          _alRestaurarSesion?.call(usuario);
          return Rutas.inicio;
        }
      } on Object {
        // Sin red o sesión expirada: mostramos inicio de sesión.
      }
    }
    return Rutas.inicioSesion;
  }

  /// "Omitir" o "¡Comenzar!": marca el onboarding como visto y devuelve el destino.
  Future<String> terminarOnboarding() async {
    await _onboarding.marcarVisto();
    return Rutas.inicioSesion;
  }
}

final flujoBienvenidaProvider = Provider<FlujoBienvenida>((ref) {
  final onboarding = ref.watch(repositorioOnboardingProvider);
  if (!usarBackendReal) return FlujoBienvenida(onboarding);
  return FlujoBienvenida(
    onboarding,
    autenticacion: ref.watch(repositorioAutenticacionProvider),
    alRestaurarSesion: (usuario) {
      ref.read(sesionProvider.notifier).iniciar(usuario);
      unawaited(inicializarSesionAutenticada(ref));
    },
  );
});
