import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../../app/rutas.dart';
import '../../datos/red/api_abogator.dart';

/// Servicio de notificaciones push (FCM/APNs) conectado a `POST /v1/me/dispositivos`.
abstract interface class ServicioPush {
  /// Solicita permiso al SO, obtiene el token FCM, lo registra en el backend y
  /// escucha rotaciones de token (`onTokenRefresh`) y apertura de notificaciones.
  Future<void> inicializarTrasLogin({void Function(String ruta)? alAbrirRuta});

  Future<void> cerrar();
}

/// Implementación real con `firebase_core` + `firebase_messaging` (Sección 7.3).
///
/// Nunca imprime ni registra el token FCM en logs.
class ServicioPushFirebase implements ServicioPush {
  ServicioPushFirebase({
    required ApiAbogator api,
    Future<bool> Function()? inicializarFirebase,
    Future<AuthorizationStatus> Function()? pedirPermiso,
    Future<String?> Function()? obtenerToken,
    Stream<String> Function()? flujoRotacionToken,
    String Function()? plataforma,
  }) : _api = api,
       _inicializarFirebase = inicializarFirebase,
       _pedirPermiso = pedirPermiso,
       _obtenerToken = obtenerToken,
       _flujoRotacionToken = flujoRotacionToken,
       _plataforma = plataforma;

  final ApiAbogator _api;
  final Future<bool> Function()? _inicializarFirebase;
  final Future<AuthorizationStatus> Function()? _pedirPermiso;
  final Future<String?> Function()? _obtenerToken;
  final Stream<String> Function()? _flujoRotacionToken;
  final String Function()? _plataforma;

  StreamSubscription<String>? _subToken;
  StreamSubscription<RemoteMessage>? _subApertura;

  String _detectarPlataforma() {
    if (_plataforma != null) return _plataforma();
    if (!kIsWeb && Platform.isIOS) return 'ios';
    return 'android';
  }

  Future<bool> _asegurarFirebase() async {
    if (_inicializarFirebase != null) return _inicializarFirebase();
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      return true;
    } on Object {
      // Permite correr la app en local sin `google-services.json` / `GoogleService-Info.plist`.
      return false;
    }
  }

  @override
  Future<void> inicializarTrasLogin({void Function(String ruta)? alAbrirRuta}) async {
    if (kIsWeb && _inicializarFirebase == null) return;
    final listo = await _asegurarFirebase();
    if (!listo) return;

    final estadoPermiso = await (_pedirPermiso != null
        ? _pedirPermiso()
        : FirebaseMessaging.instance.requestPermission().then((s) => s.authorizationStatus));

    final autorizado =
        estadoPermiso == AuthorizationStatus.authorized ||
        estadoPermiso == AuthorizationStatus.provisional;
    if (!autorizado) return;

    final token = await (_obtenerToken != null
        ? _obtenerToken()
        : FirebaseMessaging.instance.getToken());
    if (token != null && token.isNotEmpty) {
      await _registrarTokenSeguro(token);
    }

    await _subToken?.cancel();
    final streamRotacion = _flujoRotacionToken != null
        ? _flujoRotacionToken()
        : FirebaseMessaging.instance.onTokenRefresh;
    _subToken = streamRotacion.listen((nuevoToken) {
      if (nuevoToken.isNotEmpty) {
        unawaited(_registrarTokenSeguro(nuevoToken));
      }
    });

    if (_inicializarFirebase == null && alAbrirRuta != null) {
      final inicial = await FirebaseMessaging.instance.getInitialMessage();
      if (inicial != null) {
        final ruta = rutaDesdeMensajePush(inicial.data);
        if (ruta != null) alAbrirRuta(ruta);
      }
      await _subApertura?.cancel();
      _subApertura = FirebaseMessaging.onMessageOpenedApp.listen((msg) {
        final ruta = rutaDesdeMensajePush(msg.data);
        if (ruta != null) alAbrirRuta(ruta);
      });
    }
  }

  /// Traduce el payload `data` de una notificación push a una ruta de la app.
  static String? rutaDesdeMensajePush(Map<String, dynamic> data) {
    final apelacionId = data['apelacion_id']?.toString();
    if (apelacionId != null && apelacionId.isNotEmpty) {
      return Rutas.juicioApelacionDe(apelacionId);
    }
    final tipo = data['tipo']?.toString();
    return switch (tipo) {
      'apelacion' => Rutas.buzon,
      'vidas' || 'racha' => Rutas.inicio,
      _ => null,
    };
  }

  Future<void> _registrarTokenSeguro(String token) async {
    try {
      await _api.registrarDispositivo(plataforma: _detectarPlataforma(), token: token);
    } on Object {
      // No interrumpimos la sesión si falla el registro push; se reintentará al reabrir.
    }
  }

  @override
  Future<void> cerrar() async {
    await _subToken?.cancel();
    await _subApertura?.cancel();
    _subToken = null;
    _subApertura = null;
  }
}

/// Implementación inerte para pruebas y modo mock.
class ServicioPushNoOp implements ServicioPush {
  const ServicioPushNoOp();

  @override
  Future<void> inicializarTrasLogin({void Function(String ruta)? alAbrirRuta}) async {}

  @override
  Future<void> cerrar() async {}
}
