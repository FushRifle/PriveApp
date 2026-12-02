import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../firebase_options.dart';
import '../../models/calls.dart';
import '../../router/named_routes.dart';
import '../../services/calls/call_service.dart';
import '../../services/calls/stream_call_service.dart';
import '../../../ui/pages/main/chat/call/incoming_call_screen.dart';
import 'notification_service.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (!_isStreamVideoPayload(message.data)) return;
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  } catch (_) {}
  try {
    await StreamCallService.instance.handleBackgroundRingingPayload(
      Map<String, dynamic>.from(message.data),
    );
  } catch (error) {
    debugPrint('Background call notification failed: $error');
  }
}

class PushNotificationService with WidgetsBindingObserver {
  PushNotificationService._();

  static final PushNotificationService instance = PushNotificationService._();

  final NotificationService _notificationService = NotificationService();
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static const _androidChannel = AndroidNotificationChannel(
    'clique_notifications',
    'Clique notifications',
    description: 'Messages, social activity, and account notifications.',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
  );

  StreamSubscription<String>? _tokenRefreshSubscription;
  StreamSubscription<RemoteMessage>? _foregroundMessageSubscription;
  StreamSubscription<RemoteMessage>? _openedMessageSubscription;
  GlobalKey<NavigatorState>? _navigatorKey;
  IncomingCallNotification? _pendingIncomingCall;
  int? _presentedCallId;

  final _activityUpdates = StreamController<void>.broadcast();
  Stream<void> get activityUpdates => _activityUpdates.stream;

  Future<void>? _initializing;
  Timer? _registrationRetry;
  String? _registeredOwner;
  bool _pendingActivity = false;
  bool _firebaseReady = false;
  bool _syncInProgress = false;
  String? _registeredToken;
  String? _registeringToken;
  Future<void>? _registeringFuture;

  Future<void> initialize() => _initializing ??= _initialize();

  Future<void> _initialize() async {
    if (kIsWeb) {
      return;
    }

    WidgetsBinding.instance.addObserver(this);

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      _firebaseReady = true;
    } catch (error) {
      debugPrint('Push notifications disabled: $error');
      return;
    }

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    try {
      await _initializeLocalNotifications();
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (_) {
      debugPrint('Push notification presentation setup failed');
    }

    _foregroundMessageSubscription =
        FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
    _openedMessageSubscription =
        FirebaseMessaging.onMessageOpenedApp.listen(_handleOpenedMessage);

    try {
      final message = await FirebaseMessaging.instance.getInitialMessage();
      if (message != null) _handleOpenedMessage(message);
    } catch (_) {
      debugPrint('Could not read the initial push notification');
    }
  }

  void setNavigatorKey(GlobalKey<NavigatorState> navigatorKey) {
    _navigatorKey = navigatorKey;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _presentPendingIncomingCall();
      _presentPendingActivity();
    });
  }

  Future<void> syncDeviceToken() async {
    if (_syncInProgress) {
      return;
    }

    _syncInProgress = true;
    try {
      await _syncDeviceToken();
    } on FirebaseException catch (error) {
      debugPrint('Push token sync deferred: ${error.code}');
    } finally {
      _syncInProgress = false;
    }
  }

  Future<void> _syncDeviceToken({bool allowRetry = true}) async {
    await initialize();
    _registrationRetry?.cancel();
    if (!_firebaseReady) {
      return;
    }

    if (!_hasAuthenticatedSession) {
      return;
    }

    _presentPendingActivity();

    final settings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );

    if (settings.authorizationStatus == AuthorizationStatus.denied) {
      return;
    }

    _listenForTokenRefresh();

    if (!await _waitForApnsToken()) {
      debugPrint('Push token sync deferred: APNs token is still pending');
      if (allowRetry) {
        _registrationRetry = Timer(const Duration(seconds: 8), () async {
          if (_syncInProgress || !_hasAuthenticatedSession) return;
          _syncInProgress = true;
          try {
            await _syncDeviceToken(allowRetry: false);
          } on FirebaseException catch (error) {
            debugPrint('Push token retry failed: ${error.code}');
          } finally {
            _syncInProgress = false;
          }
        });
      }
      return;
    }

    final token = await _getMessagingToken();
    if (token == null || token.trim().isEmpty) {
      return;
    }

    await _registerToken(token);
  }

  void _listenForTokenRefresh() {
    _tokenRefreshSubscription ??=
        FirebaseMessaging.instance.onTokenRefresh.listen((token) async {
      if (await _isApnsReady()) await _registerToken(token);
    }, onError: (Object _) => debugPrint('FCM token refresh failed'));
  }

  Future<bool> _waitForApnsToken() async {
    if (defaultTargetPlatform != TargetPlatform.iOS &&
        defaultTargetPlatform != TargetPlatform.macOS) {
      return true;
    }

    const maxAttempts = 6;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (await _isApnsReady()) return true;
      if (attempt == maxAttempts - 1) break;

      final delay = Duration(
        milliseconds: (400 + (attempt * 200)).clamp(400, 1000),
      );
      await Future<void>.delayed(delay);
    }
    return false;
  }

  Future<bool> _isApnsReady() async {
    if (defaultTargetPlatform != TargetPlatform.iOS &&
        defaultTargetPlatform != TargetPlatform.macOS) {
      return true;
    }

    try {
      final apnsToken = await FirebaseMessaging.instance.getAPNSToken();
      return apnsToken != null && apnsToken.trim().isNotEmpty;
    } on FirebaseException catch (error) {
      debugPrint('APNS token not ready: ${error.code}');
      return false;
    } catch (error) {
      debugPrint('APNS token check failed: $error');
      return false;
    }
  }

  Future<String?> _getMessagingToken() async {
    try {
      return await FirebaseMessaging.instance.getToken();
    } on FirebaseException catch (error) {
      debugPrint('Push token sync skipped: ${error.code}');
      return null;
    } catch (error) {
      debugPrint('Push token sync failed: $error');
      return null;
    }
  }

  Future<void> deleteDeviceToken() async {
    _registrationRetry?.cancel();
    await _registeringFuture;
    _registeredOwner = null;
    if (_registeredToken == null || _registeredToken!.trim().isEmpty) {
      return;
    }

    final token = _registeredToken!;
    _registeredToken = null;

    try {
      await _notificationService.deleteDeviceToken(token);
    } catch (error) {
      debugPrint('Failed to delete push token: $error');
    }
  }

  Future<void> dispose() async {
    WidgetsBinding.instance.removeObserver(this);
    _registrationRetry?.cancel();
    await _tokenRefreshSubscription?.cancel();
    await _foregroundMessageSubscription?.cancel();
    await _openedMessageSubscription?.cancel();
    _tokenRefreshSubscription = null;
    _foregroundMessageSubscription = null;
    _openedMessageSubscription = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      syncDeviceToken();
    }
  }

  Future<void> _registerToken(String token) async {
    final owner = Supabase.instance.client.auth.currentUser?.id;
    if (owner == null) return;
    if (_registeredToken == token && _registeredOwner == owner) {
      return;
    }

    if (_registeringToken == token && _registeringFuture != null) {
      return _registeringFuture;
    }

    if (!_hasAuthenticatedSession) {
      return;
    }

    _registeringToken = token;
    _registeringFuture = _sendTokenRegistration(token, owner);

    try {
      await _registeringFuture;
    } finally {
      if (_registeringToken == token) {
        _registeringToken = null;
        _registeringFuture = null;
      }
    }
  }

  Future<void> _sendTokenRegistration(String token, String owner) async {
    try {
      await _notificationService.registerDeviceToken(
        token: token,
        platform: _platformName,
      );
      if (Supabase.instance.client.auth.currentUser?.id == owner) {
        _registeredToken = token;
        _registeredOwner = owner;
        debugPrint('Push device registered with Clique ($_platformName)');
      }
    } catch (_) {
      debugPrint('Failed to register push device with Clique');
    }
  }

  Future<void> _initializeLocalNotifications() async {
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    await _localNotifications.initialize(settings: settings);
    await _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_androidChannel);
  }

  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    debugPrint('Foreground push received: ${message.messageId}');
    if (_isStreamVideoPayload(message.data) &&
        StreamCallService.instance.isConnected) {
      try {
        final handled = await StreamCallService.instance.client
            .handleRingingFlowNotifications(message.data);
        if (handled) return;
      } catch (error) {
        debugPrint('Stream ringing notification failed: $error');
      }
    }
    _cacheIncomingCall(message);
    _presentPendingIncomingCall();

    if (_isActivity(message)) _activityUpdates.add(null);

    final notification = message.notification;
    final apple = defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
    if (apple && notification != null) return;

    final title = notification?.title ?? _readString(message.data['title']);
    final body = notification?.body ?? _readString(message.data['body']);
    if (title.isEmpty && body.isEmpty) return;

    await _localNotifications.show(
      id: message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'clique_notifications',
          'Clique notifications',
          channelDescription:
              'Messages, social activity, and account notifications.',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBanner: true,
          presentList: true,
          presentSound: true,
        ),
      ),
      payload: message.data.isEmpty ? null : message.data.toString(),
    );
  }

  void _handleOpenedMessage(RemoteMessage message) {
    debugPrint('Push opened: ${message.messageId}');
    final incomingCall = _readIncomingCallNotification(message);
    if (incomingCall == null) {
      if (_isActivity(message)) {
        _activityUpdates.add(null);
        _pendingActivity = true;
        _presentPendingActivity();
      }
      return;
    }

    _pendingIncomingCall = incomingCall;
    _presentPendingIncomingCall();
  }

  bool _isActivity(RemoteMessage message) =>
      (int.tryParse(_readString(message.data['notification_id'])) ?? 0) > 0;

  void _presentPendingActivity() {
    final navigator = _navigatorKey?.currentState;
    if (!_pendingActivity || navigator == null || !_hasAuthenticatedSession) {
      return;
    }
    _pendingActivity = false;
    unawaited(navigator.pushNamed<void>(NamedRoutes.notificationScreen));
  }

  void _cacheIncomingCall(RemoteMessage message) {
    final incomingCall = _readIncomingCallNotification(message);
    if (incomingCall != null) {
      _pendingIncomingCall = incomingCall;
    }
  }

  void _presentPendingIncomingCall() {
    final pendingCall = _pendingIncomingCall;
    final navigator = _navigatorKey?.currentState;
    if (pendingCall == null || navigator == null) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final currentNavigator = _navigatorKey?.currentState;
      if (currentNavigator == null) return;
      if (_presentedCallId == pendingCall.callId) {
        _pendingIncomingCall = null;
        return;
      }

      _presentedCallId = pendingCall.callId;
      currentNavigator
          .push(
        MaterialPageRoute(
          builder: (_) => IncomingCallScreen(
            notification: pendingCall,
            callService: CallService(),
          ),
        ),
      )
          .whenComplete(() {
        if (_presentedCallId == pendingCall.callId) {
          _presentedCallId = null;
        }
      });
      _pendingIncomingCall = null;
    });
  }

  IncomingCallNotification? _readIncomingCallNotification(
      RemoteMessage message) {
    final data = <String, dynamic>{...message.data};
    final type = _readString(data['type'] ?? data['notificationType']);
    final isCallNotification = type == 'incoming_call' ||
        type == 'call' ||
        type == 'incoming-call' ||
        data.containsKey('callId') ||
        data.containsKey('roomId');

    if (!isCallNotification) {
      return null;
    }

    final callId = _readInt(data['callId'] ?? data['call_id']);
    final roomId = _readString(data['roomId'] ?? data['room_id']);
    final callType = _readString(data['callType'] ?? data['call_type']);

    final caller = _readCallerMap(data);

    if (callId <= 0 || roomId.isEmpty || callType.isEmpty) {
      return null;
    }

    return IncomingCallNotification(
      callId: callId,
      caller: caller,
      callType: callType,
      roomId: roomId,
    );
  }

  UserInfo _readCallerMap(Map<String, dynamic> data) {
    final nestedCaller = data['caller'];
    if (nestedCaller is Map) {
      try {
        return UserInfo.fromJson(Map<String, dynamic>.from(nestedCaller));
      } catch (_) {}
    }

    return UserInfo(
      id: _readInt(data['callerId'] ?? data['caller_id']),
      name:
          _readString(data['callerName'] ?? data['caller_name'] ?? data['name'])
                  .isEmpty
              ? 'User'
              : _readString(
                  data['callerName'] ?? data['caller_name'] ?? data['name']),
      username: _readString(data['callerUsername'] ??
          data['caller_username'] ??
          data['username']),
      avatar: _readString(data['callerAvatar'] ?? data['caller_avatar']),
      verified:
          data['callerVerified'] == true || data['caller_verified'] == true,
    );
  }

  String _readString(dynamic value) {
    return value?.toString().trim() ?? '';
  }

  int _readInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String get _platformName {
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.android:
        return 'android';
      default:
        return 'unknown';
    }
  }

  bool get _hasAuthenticatedSession {
    final session = Supabase.instance.client.auth.currentSession;
    return session != null && session.accessToken.trim().isNotEmpty;
  }
}

bool _isStreamVideoPayload(Map<String, dynamic> data) {
  final sender = data['sender']?.toString().toLowerCase() ?? '';
  final type = data['type']?.toString().toLowerCase() ?? '';
  return sender == 'stream.video' || type.startsWith('call.');
}
