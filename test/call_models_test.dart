import 'package:clique/core/models/calls.dart';
import 'package:clique/core/services/calls/call_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Call parsing', () {
    test('accepts snake case API payloads and string IDs', () {
      final response = CallResponse.fromJson({
        'data': {
          'room_id': 'room-42',
          'call': {
            'id': '42',
            'caller_id': '7',
            'receiver_id': 9,
            'room_id': 'room-42',
            'call_type': 'video',
            'status': 'ringing',
            'started_at': '2026-11-21T10:00:00Z',
          },
        },
      });

      expect(response.roomId, 'room-42');
      expect(response.call.id, 42);
      expect(response.call.callerId, 7);
      expect(response.call.receiverId, 9);
      expect(response.call.callType, 'video');
    });

    test('rejects a response without a Stream room ID', () {
      expect(
        () => CallResponse.fromJson({
          'call': {'id': 1},
        }),
        throwsFormatException,
      );
    });

    test('user parsing tolerates optional profile fields', () {
      final user = UserInfo.fromJson({
        'user_id': '12',
        'name': 'Ada',
        'isVerified': '1',
      });

      expect(user.id, 12);
      expect(user.name, 'Ada');
      expect(user.username, isEmpty);
      expect(user.verified, isTrue);
    });
  });
}
