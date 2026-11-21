import 'package:equatable/equatable.dart';

class Call extends Equatable {
  final int id;
  final int callerId;
  final int receiverId;
  final String roomId;
  final String callType; // voice, video
  final String status; // ringing, accepted, rejected, ended, missed
  final DateTime startedAt;
  final DateTime? acceptedAt;
  final DateTime? endedAt;
  final int duration; // seconds

  const Call({
    required this.id,
    required this.callerId,
    required this.receiverId,
    required this.roomId,
    required this.callType,
    required this.status,
    required this.startedAt,
    this.acceptedAt,
    this.endedAt,
    this.duration = 0,
  });

  factory Call.fromJson(Map<String, dynamic> json) {
    return Call(
      id: _readInt(json['id']),
      callerId: _readInt(json['callerId'] ?? json['caller_id']),
      receiverId: _readInt(json['receiverId'] ?? json['receiver_id']),
      roomId: _readString(json['roomId'] ?? json['room_id']),
      callType: _readString(
        json['callType'] ?? json['call_type'],
        fallback: 'voice',
      ),
      status: _readString(json['status'], fallback: 'ringing'),
      startedAt:
          _readDate(json['startedAt'] ?? json['started_at']) ?? DateTime.now(),
      acceptedAt: _readDate(json['acceptedAt'] ?? json['accepted_at']),
      endedAt: _readDate(json['endedAt'] ?? json['ended_at']),
      duration: _readInt(json['duration']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'callerId': callerId,
      'receiverId': receiverId,
      'roomId': roomId,
      'callType': callType,
      'status': status,
      'startedAt': startedAt.toIso8601String(),
      'acceptedAt': acceptedAt?.toIso8601String(),
      'endedAt': endedAt?.toIso8601String(),
      'duration': duration,
    };
  }

  String get formattedDuration {
    final minutes = duration ~/ 60;
    final seconds = duration % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  List<Object?> get props => [id, callerId, receiverId, status];
}

class CallWithParticipants {
  final Call call;
  final UserInfo caller;
  final UserInfo receiver;
  final List<UserInfo> participants;

  const CallWithParticipants({
    required this.call,
    required this.caller,
    required this.receiver,
    this.participants = const [],
  });

  factory CallWithParticipants.fromJson(Map<String, dynamic> json) {
    return CallWithParticipants(
      call: Call.fromJson(Map<String, dynamic>.from(json['call'] as Map)),
      caller:
          UserInfo.fromJson(Map<String, dynamic>.from(json['caller'] as Map)),
      receiver: UserInfo.fromJson(
        Map<String, dynamic>.from(json['receiver'] as Map),
      ),
      participants: (json['participants'] as List?)
              ?.whereType<Map>()
              .map((p) => UserInfo.fromJson(Map<String, dynamic>.from(p)))
              .toList() ??
          [],
    );
  }
}

class UserInfo {
  final int id;
  final String name;
  final String username;
  final String avatar;
  final bool verified;

  const UserInfo({
    required this.id,
    required this.name,
    required this.username,
    required this.avatar,
    this.verified = false,
  });

  factory UserInfo.fromJson(Map<String, dynamic> json) {
    return UserInfo(
      id: _readInt(json['id'] ?? json['userId'] ?? json['user_id']),
      name: _readString(json['name'], fallback: 'User'),
      username: _readString(json['username']),
      avatar: _readString(json['avatar'] ?? json['avatarUrl']),
      verified: _readBool(json['verified'] ?? json['isVerified']),
    );
  }
}

class CallHistory {
  final int id;
  final int userId;
  final int callId;
  final int otherUserId;
  final String callType;
  final String direction;
  final String status;
  final int duration;
  final DateTime startedAt;
  final DateTime endedAt;

  const CallHistory({
    required this.id,
    required this.userId,
    required this.callId,
    required this.otherUserId,
    required this.callType,
    required this.direction,
    required this.status,
    required this.duration,
    required this.startedAt,
    required this.endedAt,
  });

  factory CallHistory.fromJson(Map<String, dynamic> json) {
    return CallHistory(
      id: _readInt(json['id']),
      userId: _readInt(json['userId'] ?? json['user_id']),
      callId: _readInt(json['callId'] ?? json['call_id']),
      otherUserId: _readInt(json['otherUserId'] ?? json['other_user_id']),
      callType: _readString(
        json['callType'] ?? json['call_type'],
        fallback: 'voice',
      ),
      direction: _readString(json['direction']),
      status: _readString(json['status']),
      duration: _readInt(json['duration']),
      startedAt:
          _readDate(json['startedAt'] ?? json['started_at']) ?? DateTime.now(),
      endedAt: _readDate(json['endedAt'] ?? json['ended_at']) ?? DateTime.now(),
    );
  }

  String get formattedDuration {
    final minutes = duration ~/ 60;
    final seconds = duration % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
}

class IncomingCallNotification {
  final int callId;
  final UserInfo caller;
  final String callType;
  final String roomId;

  const IncomingCallNotification({
    required this.callId,
    required this.caller,
    required this.callType,
    required this.roomId,
  });

  factory IncomingCallNotification.fromJson(Map<String, dynamic> json) {
    return IncomingCallNotification(
      callId: _readInt(json['callId'] ?? json['call_id']),
      caller: UserInfo.fromJson(
        Map<String, dynamic>.from(json['caller'] as Map),
      ),
      callType: _readString(
        json['callType'] ?? json['call_type'],
        fallback: 'voice',
      ),
      roomId: _readString(json['roomId'] ?? json['room_id']),
    );
  }
}

int _readInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

String _readString(dynamic value, {String fallback = ''}) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? fallback : text;
}

bool _readBool(dynamic value) {
  if (value is bool) return value;
  final text = value?.toString().toLowerCase();
  return text == 'true' || text == '1';
}

DateTime? _readDate(dynamic value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : DateTime.tryParse(text)?.toLocal();
}
