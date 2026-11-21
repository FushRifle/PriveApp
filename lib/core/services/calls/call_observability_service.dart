import 'dart:convert';

import 'package:flutter/foundation.dart';

class CallObservabilityService {
  CallObservabilityService._();

  static final CallObservabilityService instance = CallObservabilityService._();

  void record(
    String stage, {
    String outcome = 'started',
    String? callType,
    String? roomId,
    Object? error,
    Map<String, Object?> fields = const {},
  }) {
    final safeRoomId = roomId == null || roomId.isEmpty
        ? null
        : roomId.length <= 8
            ? roomId
            : roomId.substring(roomId.length - 8);

    debugPrint(
      jsonEncode({
        'event': 'call_lifecycle',
        'stage': stage,
        'outcome': outcome,
        if (callType != null && callType.isNotEmpty) 'call_type': callType,
        if (safeRoomId != null) 'room_suffix': safeRoomId,
        if (error != null) 'error_type': error.runtimeType.toString(),
        ...fields,
      }),
    );
  }
}
