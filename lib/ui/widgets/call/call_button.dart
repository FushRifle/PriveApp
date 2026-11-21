import 'package:clique/core/models/calls.dart';
import 'package:clique/core/services/calls/permission_service.dart';
import 'package:clique/core/services/calls/call_observability_service.dart';
import 'package:clique/ui/pages/main/chat/call/outgoing_call_screen.dart';
import 'package:flutter/material.dart';
import 'package:stream_video_push_notification/stream_video_push_notification.dart';

class CallButton extends StatelessWidget {
  final UserInfo receiver;

  const CallButton({
    super.key,
    required this.receiver,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Start a call',
      icon: const Icon(Icons.call_outlined),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onSelected: (value) =>
          initiateCall(context, receiver: receiver, callType: value),
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: 'voice',
          child: Row(
            children: [
              Icon(Icons.call),
              SizedBox(width: 12),
              Text('Voice Call'),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'video',
          child: Row(
            children: [
              Icon(Icons.videocam),
              SizedBox(width: 12),
              Text('Video Call'),
            ],
          ),
        ),
      ],
    );
  }

  static Future<void> initiateCall(
    BuildContext context, {
    required UserInfo receiver,
    required String callType,
  }) async {
    final navigator = Navigator.of(context);

    final isVideo = callType == 'video';
    CallObservabilityService.instance.record(
      'call_permission',
      callType: callType,
    );
    try {
      await StreamVideoPushNotificationManager
          .ensureFullScreenIntentPermission();
    } catch (_) {
      // This is Android-only and is best-effort on devices that do not expose
      // the full-screen intent settings page.
    }
    final hasPermissions =
        await PermissionService.checkPermissions(video: isVideo);
    if (!context.mounted) return;

    if (!hasPermissions) {
      final granted =
          await PermissionService.requestPermissions(video: isVideo);
      if (!context.mounted) return;

      if (!granted) {
        CallObservabilityService.instance.record(
          'call_permission',
          outcome: 'denied',
          callType: callType,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Required call permission was not granted'),
          ),
        );
        return;
      }
    }

    CallObservabilityService.instance.record(
      'call_permission',
      outcome: 'success',
      callType: callType,
    );

    await navigator.push(
      MaterialPageRoute(
        builder: (_) => OutgoingCallScreen(
          receiver: receiver,
          callType: callType,
        ),
      ),
    );
  }
}
