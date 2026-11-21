import 'dart:async';
import 'dart:convert';

import 'package:clique/app/configs/api_config.dart';
import 'package:clique/core/services/calls/call_observability_service.dart';
import 'package:clique/core/services/calls/call_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:stream_video_flutter/stream_video_flutter.dart' as stream;
import 'package:stream_video_push_notification/stream_video_push_notification.dart';

class StreamCallService {
  StreamCallService._();

  static final StreamCallService instance = StreamCallService._();

  final CallService _callService = CallService();
  static const _secureStorage = FlutterSecureStorage();
  static const _backgroundAuthKey = 'stream_video_background_auth';

  stream.StreamVideo? _client;
  String? _connectedUserId;
  Future<void>? _connectFuture;
  StreamSubscription<Never>? _ringingSubscriptions;
  void Function(stream.Call call)? _onNativeCallAccepted;

  bool get isConnected => _client != null;

  void setOnNativeCallAccepted(void Function(stream.Call call)? callback) {
    _onNativeCallAccepted = callback;
  }

  void setAuthToken(String token) {
    _callService.setAuthToken(token);
  }

  void clearAuthToken() {
    _callService.clearAuthToken();
  }

  stream.StreamVideo get client {
    final client = _client;
    if (client == null) {
      throw StateError('Stream Video is not connected');
    }
    return client;
  }

  Future<void> connect() async {
    final existing = _connectFuture;
    if (existing != null) {
      return existing;
    }

    final future = _connectInternal();
    _connectFuture = future;

    try {
      await future;
    } finally {
      if (_connectFuture == future) {
        _connectFuture = null;
      }
    }
  }

  Future<void> _connectInternal() async {
    final telemetry = CallObservabilityService.instance;
    telemetry.record('stream_auth');
    final auth = await _callService.getStreamAuth();
    final userId = auth.user.id.toString();

    if (_client != null && _connectedUserId == userId) {
      return;
    }

    await disconnect();

    if (auth.apiKey.trim().isEmpty || auth.token.trim().isEmpty) {
      throw StateError('Stream auth is not configured');
    }

    final user = stream.User.regular(
      userId: userId,
      name: auth.user.name.isEmpty ? auth.user.username : auth.user.name,
      image: auth.user.avatar.isEmpty ? null : auth.user.avatar,
    );

    final pushManager = kIsWeb
        ? null
        : StreamVideoPushNotificationManager.create(
            iosPushProvider: const StreamVideoPushProvider.apn(
              name: ApiConfig.streamVideoIosPushProviderName,
            ),
            androidPushProvider: const StreamVideoPushProvider.firebase(
              name: ApiConfig.streamVideoAndroidPushProviderName,
            ),
            pushConfiguration: const StreamVideoPushConfiguration(
              ios: IOSPushConfiguration(
                iconName: 'AppIcon',
                includesCallsInRecents: false,
              ),
              android: AndroidPushConfiguration(
                incomingCallNotificationChannelName: 'Clique calls',
                missedCallNotificationChannelName: 'Missed Clique calls',
                showFullScreenOnLockScreen: true,
              ),
            ),
          );

    final initializedClient = stream.StreamVideo(
      auth.apiKey,
      user: user,
      userToken: auth.token,
      options: stream.StreamVideoOptions(
        keepConnectionsAliveWhenInBackground: true,
      ),
      tokenLoader: (_) async {
        final refreshed = await _callService.getStreamAuth();
        return refreshed.token;
      },
      failIfSingletonExists: false,
      pushNotificationManagerProvider: pushManager,
    );
    final connectResult = await initializedClient.connect();
    if (connectResult.isFailure) {
      try {
        await initializedClient.dispose();
      } catch (_) {}
      throw connectResult.getErrorOrNull() ??
          StateError('Could not connect to Stream Video');
    }
    _client = initializedClient;
    _connectedUserId = userId;
    await _secureStorage.write(
      key: _backgroundAuthKey,
      value: jsonEncode({
        'apiKey': auth.apiKey,
        'token': auth.token,
        'userId': userId,
        'name': user.name,
        'image': user.image,
      }),
    );
    final previousRingingSubscriptions = _ringingSubscriptions;
    if (previousRingingSubscriptions != null) {
      unawaited(previousRingingSubscriptions.cancel());
    }
    _ringingSubscriptions = initializedClient.observeCoreRingingEvents(
      onCallAccepted: (call) {
        telemetry.record(
          'native_call_accepted',
          outcome: 'success',
          roomId: call.id,
        );
        _onNativeCallAccepted?.call(call);
      },
    );
    telemetry.record('stream_auth', outcome: 'success');
  }

  Future<void> disconnect() async {
    final ringingSubscriptions = _ringingSubscriptions;
    if (ringingSubscriptions != null) {
      unawaited(ringingSubscriptions.cancel());
    }
    _ringingSubscriptions = null;
    final client = _client;
    _client = null;
    _connectedUserId = null;
    try {
      await _secureStorage.delete(key: _backgroundAuthKey);
    } catch (_) {}

    if (client == null) {
      return;
    }

    try {
      await client.disconnect();
    } catch (_) {}

    try {
      await client.dispose();
    } catch (_) {}

    if (stream.StreamVideo.isInitialized()) {
      try {
        await stream.StreamVideo.reset();
      } catch (_) {}
    }
  }

  Future<bool> handleBackgroundRingingPayload(
    Map<String, dynamic> payload,
  ) async {
    if (kIsWeb) return false;
    final encoded = await _secureStorage.read(key: _backgroundAuthKey);
    if (encoded == null || encoded.isEmpty) return false;

    final data = jsonDecode(encoded);
    if (data is! Map) return false;
    final apiKey = data['apiKey']?.toString() ?? '';
    final token = data['token']?.toString() ?? '';
    final userId = data['userId']?.toString() ?? '';
    if (apiKey.isEmpty || token.isEmpty || userId.isEmpty) return false;

    final backgroundClient = stream.StreamVideo(
      apiKey,
      user: stream.User.regular(
        userId: userId,
        name: data['name']?.toString(),
        image: data['image']?.toString(),
      ),
      userToken: token,
      options: stream.StreamVideoOptions(
        keepConnectionsAliveWhenInBackground: true,
      ),
      failIfSingletonExists: false,
      pushNotificationManagerProvider:
          StreamVideoPushNotificationManager.create(
        iosPushProvider: const StreamVideoPushProvider.apn(
          name: ApiConfig.streamVideoIosPushProviderName,
        ),
        androidPushProvider: const StreamVideoPushProvider.firebase(
          name: ApiConfig.streamVideoAndroidPushProviderName,
        ),
      ),
    );
    final connectResult = await backgroundClient.connect();
    if (connectResult.isFailure) {
      await backgroundClient.dispose();
      return false;
    }

    final subscriptions =
        backgroundClient.observeCoreRingingEventsForBackground();
    backgroundClient.disposeAfterResolvingRinging(
      disposingCallback: () => unawaited(subscriptions.cancel()),
    );
    final handled =
        await backgroundClient.handleRingingFlowNotifications(payload);
    if (!handled) {
      await subscriptions.cancel();
      await backgroundClient.dispose();
    }
    return handled;
  }

  Future<stream.Call> prepareOutgoingCall({
    required String callId,
    required List<String> memberIds,
    required bool isVideo,
  }) async {
    final telemetry = CallObservabilityService.instance;
    telemetry.record(
      'stream_room_create',
      callType: isVideo ? 'video' : 'voice',
      roomId: callId,
    );
    await connect();

    final call = client.makeCall(
      callType: stream.StreamCallType.defaultType(),
      id: callId,
    );

    final result = await call.getOrCreate(
      memberIds: memberIds,
      ringing: true,
      video: isVideo,
    );

    if (result.isFailure) {
      telemetry.record(
        'stream_room_create',
        outcome: 'failure',
        callType: isVideo ? 'video' : 'voice',
        roomId: callId,
        error: result.getErrorOrNull(),
      );
      throw result.getErrorOrNull() ?? StateError('Failed to create call');
    }
    if (!isVideo) {
      await call.setCameraEnabled(enabled: false);
    }

    telemetry.record(
      'stream_room_create',
      outcome: 'success',
      callType: isVideo ? 'video' : 'voice',
      roomId: callId,
    );
    return call;
  }

  Future<stream.Call> prepareIncomingCall({
    required String callId,
    required bool isVideo,
  }) async {
    final telemetry = CallObservabilityService.instance;
    telemetry.record(
      'stream_room_open',
      callType: isVideo ? 'video' : 'voice',
      roomId: callId,
    );
    await connect();

    final call = client.makeCall(
      callType: stream.StreamCallType.defaultType(),
      id: callId,
    );

    final result = await call.getOrCreate();
    if (result.isFailure) {
      telemetry.record(
        'stream_room_open',
        outcome: 'failure',
        callType: isVideo ? 'video' : 'voice',
        roomId: callId,
        error: result.getErrorOrNull(),
      );
      throw result.getErrorOrNull() ?? StateError('Failed to open call');
    }
    if (!isVideo) {
      await call.setCameraEnabled(enabled: false);
    }

    telemetry.record(
      'stream_room_open',
      outcome: 'success',
      callType: isVideo ? 'video' : 'voice',
      roomId: callId,
    );
    return call;
  }
}
