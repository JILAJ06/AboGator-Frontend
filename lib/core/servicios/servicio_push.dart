import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../app/rutas.dart';
import '../../datos/red/api_abogator.dart';
import '../../firebase_options.dart';

/// Servicio de notificaciones push (FCM/APNs) conectado a `POST /v1/me/dispositivos`.
abstract interface class ServicioPush {
  /// Solicita permiso al SO, obtiene el token FCM, lo registra en el backend y
  /// escucha rotaciones de token (`onTokenRefresh`), mensajes en primer plano
  /// (`onMessage`) y apertura de notificaciones.
  Future<void> inicializarTrasLogin({void Function(String ruta)? alAbrirRuta});

  Future<void> cerrar();
}

/// Implementación real con `firebase_core`, `firebase_messaging` y
/// `flutter_local_notifications` (Paso 2 de `GUIA_FINAL_CONEXION_FLUTTER.md`).
///
/// Nunca imprime ni registra el token FCM en logs.
class ServicioPushFirebase implements ServicioPush {
  ServicioPushFirebase({
    required this._api,
    this._inicializarFirebase,
    this._pedirPermiso,
    this._obtenerToken,
    this._flujoRotacionToken,
    this._plataforma,
  });

  static const AndroidNotificationChannel _canalAndroid = AndroidNotificationChannel(
    'abogator_notificaciones',
    'Notificaciones AboGator',
    description: 'Avisos de racha diaria, vidas regeneradas y apelaciones vencidas.',
    importance: Importance.high,
  );

  final ApiAbogator _api;
  final Future<bool> Function()? _inicializarFirebase;
  final Future<AuthorizationStatus> Function()? _pedirPermiso;
  final Future<String?> Function()? _obtenerToken;
  final Stream<String> Function()? _flujoRotacionToken;
  final String Function()? _plataforma;

  final FlutterLocalNotificationsPlugin _locales = FlutterLocalNotificationsPlugin();
  bool _localesInicializadas = false;
  StreamSubscription<String>? _subToken;
  StreamSubscription<RemoteMessage>? _subPrimerPlano;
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
        await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      }
      return true;
    } on Object {
      return false;
    }
  }

  Future<void> _inicializarNotificacionesLocales(void Function(String ruta)? alAbrirRuta) async {
    if (_localesInicializadas || kIsWeb) return;
    const ajustes = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    await _locales.initialize(
      settings: ajustes,
      onDidReceiveNotificationResponse: (respuesta) {
        final ruta = respuesta.payload;
        if (ruta != null && ruta.isNotEmpty) {
          alAbrirRuta?.call(ruta);
        }
      },
    );

    final android = _locales
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(_canalAndroid);
    await android?.requestNotificationsPermission();

    await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );
    _localesInicializadas = true;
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

    if (_inicializarFirebase == null) {
      await _inicializarNotificacionesLocales(alAbrirRuta);
    }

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

    if (_inicializarFirebase == null) {
      await _subPrimerPlano?.cancel();
      _subPrimerPlano = FirebaseMessaging.onMessage.listen((msg) {
        unawaited(_mostrarNotificacionPrimerPlano(msg));
      });

      if (alAbrirRuta != null) {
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
  }

  Future<void> _mostrarNotificacionPrimerPlano(RemoteMessage msg) async {
    final notif = msg.notification;
    final titulo = notif?.title ?? msg.data['titulo']?.toString();
    final cuerpo = notif?.body ?? msg.data['cuerpo']?.toString();
    if ((titulo == null || titulo.isEmpty) && (cuerpo == null || cuerpo.isEmpty)) return;

    final ruta = rutaDesdeMensajePush(msg.data);
    await _locales.show(
      id: msg.hashCode,
      title: titulo,
      body: cuerpo,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _canalAndroid.id,
          _canalAndroid.name,
          channelDescription: _canalAndroid.description,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      payload: ruta,
    );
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
    await _subPrimerPlano?.cancel();
    await _subApertura?.cancel();
    _subToken = null;
    _subPrimerPlano = null;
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
