import 'dart:async';

import 'package:clique/core/services/calls/call_observability_service.dart';
import 'package:clique/core/services/calls/call_service.dart';
import 'package:clique/core/services/calls/stream_call_service.dart';
import 'package:clique/ui/widgets/call/clique_call_content.dart';
import 'package:flutter/material.dart';
import 'package:stream_video_flutter/stream_video_flutter.dart' as stream;

class ActiveCallScreen extends StatefulWidget {
  final CallResponse? callResponse;
  final stream.Call? acceptedStreamCall;
  final bool isCaller;

  const ActiveCallScreen({
    super.key,
    required this.callResponse,
    this.acceptedStreamCall,
    required this.isCaller,
  }) : assert(callResponse != null || acceptedStreamCall != null);

  const ActiveCallScreen.fromNativeAcceptance({
    super.key,
    required stream.Call call,
  })  : callResponse = null,
        acceptedStreamCall = call,
        isCaller = false;

  @override
  State<ActiveCallScreen> createState() => _ActiveCallScreenState();
}

class _ActiveCallScreenState extends State<ActiveCallScreen> {
  final CallService _callService = CallService();
  stream.Call? _call;
  CallResponse? _backendCall;
  String _status = 'Joining call...';

  @override
  void initState() {
    super.initState();
    _backendCall = widget.callResponse;
    unawaited(_bootstrapCall());
  }

  Future<void> _bootstrapCall() async {
    try {
      final nativeCall = widget.acceptedStreamCall;
      if (nativeCall != null) {
        _backendCall = await _callService.syncAcceptedStreamCall(
          roomId: nativeCall.id,
        );
      }
      final backendCall = _backendCall;
      if (backendCall == null) {
        throw StateError('Call details are unavailable');
      }

      final call = nativeCall ??
          await StreamCallService.instance.prepareIncomingCall(
            callId: backendCall.roomId,
            isVideo: backendCall.call.callType == 'video',
          );
      if (!mounted) return;
      setState(() => _call = call);
      CallObservabilityService.instance.record(
        'accepted_call_open',
        outcome: 'success',
        callType: backendCall.call.callType,
        roomId: backendCall.roomId,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _status = 'Unable to join this call');
      CallObservabilityService.instance.record(
        'accepted_call_open',
        outcome: 'failure',
        roomId: widget.acceptedStreamCall?.id,
        error: error,
      );
    }
  }

  Future<void> _handleDisconnected(
    stream.CallDisconnectedProperties properties,
  ) async {
    await _finishBackendCall();
    if (mounted && Navigator.canPop(context)) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final call = _call;
    final isVideo = _backendCall?.call.callType == 'video';
    if (call != null) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: stream.StreamCallContainer(
            call: call,
            callConnectOptions: stream.CallConnectOptions(
              microphone: stream.TrackOption.enabled(),
              camera: isVideo
                  ? stream.TrackOption.enabled()
                  : stream.TrackOption.disabled(),
              speakerDefaultOn: isVideo,
            ),
            onCallDisconnected: _handleDisconnected,
            callContentWidgetBuilder: (context, activeCall) =>
                CliqueCallContent(
              call: activeCall,
              isVideo: isVideo,
              onLeave: () => unawaited(_endActiveCall()),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Center(
          child: Text(
            _status,
            style: const TextStyle(color: Colors.white70),
          ),
        ),
      ),
    );
  }

  Future<void> _endActiveCall() async {
    try {
      await _call?.leave();
    } catch (_) {}
    await _finishBackendCall();
    if (mounted && Navigator.canPop(context)) Navigator.pop(context);
  }

  Future<void> _finishBackendCall() async {
    final backendCall = _backendCall;
    if (backendCall == null) return;
    try {
      await _callService.endCall(callId: backendCall.call.id);
      CallObservabilityService.instance.record(
        'backend_call_end',
        outcome: 'success',
        callType: backendCall.call.callType,
        roomId: backendCall.roomId,
      );
    } catch (error) {
      CallObservabilityService.instance.record(
        'backend_call_end',
        outcome: 'failure',
        callType: backendCall.call.callType,
        roomId: backendCall.roomId,
        error: error,
      );
    }
  }
}
