import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/adaptativo/clase_pantalla.dart';
import '../core/tema/modo_tema.dart';
import '../core/tema/tema_app.dart';
import '../core/textos/textos.dart';
import '../datos/repositorios/proveedores_repositorios.dart';
import '../funciones/acceso/sesion.dart';
import '../funciones/ajustes/estado_ajustes.dart';
import '../funciones/ajustes/logica_ajustes.dart';
import 'enrutador.dart';
import 'foco_siempre_visible.dart';
import 'rutas.dart';

/// Idioma único de la app: español de México.
const Locale localeApp = Locale('es', 'MX');

class AppAbogator extends ConsumerStatefulWidget {
  const AppAbogator({super.key});

  @override
  ConsumerState<AppAbogator> createState() => _AppAbogatorState();
}

class _AppAbogatorState extends ConsumerState<AppAbogator> {
  @override
  void initState() {
    super.initState();
    if (usarBackendReal) {
      unawaited(
        ref.read(servicioEnlacesProvider).iniciar((ruta) {
          if (!mounted) return;
          ref.read(enrutadorProvider).go(ruta);
        }),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final modo = ref.watch(modoTemaProvider);
    final ajustes = ref.watch(ajustesProvider);
    final enrutador = ref.watch(enrutadorProvider);

    // Si el refresh token fue revocado en segundo plano, redirigimos a Login.
    ref.listen(sesionProvider, (anterior, actual) {
      if (usarBackendReal && anterior != null && actual == null) {
        enrutador.go(Rutas.inicioSesion);
      }
    });

    return MaterialApp.router(
      title: Textos.nombreApp,
      debugShowCheckedModeBanner: false,
      theme: crearTemaClaro(),
      darkTheme: crearTemaOscuro(),
      themeMode: modo,
      locale: localeApp,
      supportedLocales: const [localeApp],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: enrutador,
      // Tamaño de texto y "reducir animaciones" de los ajustes (pantalla 26):
      // aquí llegan también a diálogos y paneles.
      // El ámbito publica la clase de pantalla (móvil o tablet) del ancho real.
      builder: (context, hijo) => MediaQuery(
        data: LogicaAjustes.aplicar(MediaQuery.of(context), ajustes),
        child: AmbitoClasePantalla(
          child: FocoSiempreVisible(child: hijo ?? const SizedBox.shrink()),
        ),
      ),
    );
  }
}
