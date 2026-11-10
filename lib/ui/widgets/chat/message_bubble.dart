import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:clique/app/configs/colors.dart';
import 'package:clique/bloc/chat/chat_bloc.dart';
import 'package:clique/ui/widgets/chat/audio_message_bubble.dart';
import 'package:clique/ui/widgets/common/ui/image_viewer.dart';
import 'package:clique/ui/widgets/common/ui/video_viewer.dart';
import 'package:clique/ui/widgets/common/app_network_image.dart';

class MessageBubble extends StatelessWidget {
  final MessageModel message;
  final String userAvatar;
  final Color chatColor;
  final int index;
  final VoidCallback? onReply;
  final VoidCallback? onRetry;

  const MessageBubble({
    super.key,
    required this.message,
    required this.userAvatar,
    required this.chatColor,
    required this.index,
    this.onReply,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final isMe = message.isOwn;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isSoftFailed = message.isPending &&
        DateTime.now().difference(message.createdAt) >
            const Duration(seconds: 45);
    final otherBubbleColor = isDark ? AppColors.darkCard : AppColors.lightCard;
    final otherTextColor = isDark ? AppColors.darkText : AppColors.lightText;
    final ownBubbleColor =
        isSoftFailed ? chatColor.withOpacity(0.72) : chatColor.withOpacity(0.9);
    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(isMe ? 18 : 6),
      bottomRight: Radius.circular(isMe ? 6 : 18),
    );

    final bubbleGlassTint = isMe
        ? ownBubbleColor
        : otherBubbleColor.withOpacity(isDark ? 0.6 : 0.75);
    final bubbleBorderColor = isMe
        ? (isSoftFailed
            ? AppColors.white.withOpacity(0.3)
            : Colors.white.withOpacity(0.18))
        : (isDark
            ? Colors.white.withOpacity(0.1)
            : Colors.white.withOpacity(0.55));

    return RepaintBoundary(
      child: Padding(
        padding: EdgeInsets.only(
            bottom: 8, top: 4, left: isMe ? 42 : 2, right: isMe ? 2 : 42),
        child: Row(
          mainAxisAlignment:
              isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!isMe) ...[
              _Avatar(userAvatar: userAvatar),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onLongPress: () {
                  HapticFeedback.mediumImpact();
                  _showMessageOptions(context);
                },
                onHorizontalDragEnd: (details) {
                  final velocity = details.primaryVelocity ?? 0;
                  final shouldReply = isMe ? velocity < -180 : velocity > 180;
                  if (shouldReply) {
                    onReply?.call();
                  }
                },
                child: ClipRRect(
                  borderRadius: borderRadius,
                  child: BackdropFilter(
                    filter: ImageFilter.blur(
                      sigmaX: isMe ? 0 : 14,
                      sigmaY: isMe ? 0 : 14,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 9),
                      decoration: BoxDecoration(
                        color: bubbleGlassTint,
                        borderRadius: borderRadius,
                        border: Border.all(
                          color: bubbleBorderColor,
                          width: 0.9,
                        ),
                        gradient: isMe
                            ? LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Colors.white.withOpacity(0.18),
                                  Colors.transparent,
                                ],
                              )
                            : null,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (message.sourceType == 'story' ||
                              message.sourceType == 'status' ||
                              message.messageType == 'status_reply')
                            _buildStatusReplyPreview(isMe),
                          if (message.replyToId != null)
                            _buildReplyPreview(isMe),
                          _buildMessageContent(isMe, context, otherTextColor),
                          if (isSoftFailed && onRetry != null) ...[
                            const SizedBox(height: 6),
                            InkWell(
                              onTap: onRetry,
                              borderRadius: BorderRadius.circular(999),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.white.withOpacity(0.18),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: AppColors.white.withOpacity(0.25),
                                    width: 0.8,
                                  ),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.refresh_rounded,
                                      size: 12,
                                      color: AppColors.white,
                                    ),
                                    SizedBox(width: 4),
                                    Text(
                                      'Tap to retry',
                                      style: TextStyle(
                                        color: AppColors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 4),
                          _buildTimeAndStatus(isMe),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusReplyPreview(bool isMe) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isMe
            ? AppColors.white.withOpacity(0.16)
            : AppColors.primary.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isMe
              ? AppColors.white.withOpacity(0.24)
              : AppColors.primary.withOpacity(0.25),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.bolt_rounded,
            size: 14,
            color: isMe ? AppColors.white : AppColors.primary,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              message.sourcePreview?.trim().isNotEmpty == true
                  ? 'Replied to status: ${message.sourcePreview}'
                  : 'Replied to status',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isMe ? AppColors.white : AppColors.primary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReplyPreview(bool isMe) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: isMe
            ? AppColors.white.withOpacity(0.16)
            : AppColors.grey.shade100.withOpacity(0.75),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isMe
              ? AppColors.white.withOpacity(0.2)
              : Colors.white.withOpacity(0.4),
          width: 0.8,
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.reply,
              size: 12, color: isMe ? AppColors.white70 : AppColors.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Replying to ${message.replyToSender?.trim().isNotEmpty == true ? message.replyToSender : 'message'}',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: isMe ? AppColors.white70 : AppColors.primary,
                  ),
                ),
                Text(
                  message.replyToMessage ?? '',
                  style: TextStyle(
                    fontSize: 11,
                    color: isMe ? AppColors.white60 : AppColors.grey.shade600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageContent(
    bool isMe,
    BuildContext context,
    Color otherTextColor,
  ) {
    if (message.messageType == 'image' && message.mediaUrl != null) {
      return GestureDetector(
        onTap: () => _showImageViewer(context, message.mediaUrl!),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AppNetworkImage(
            imageUrl: message.mediaUrl!,
            height: 180,
            width: double.infinity,
            fit: BoxFit.cover,
            preset: AppNetworkImagePreset.thumbnail,
            placeholder: (_) => Container(
              height: 180,
              color: AppColors.grey.shade200,
            ),
            errorBuilder: (_) => Container(
              height: 180,
              color: AppColors.grey.shade200,
              child: const Center(
                  child: Icon(Icons.error_outline, color: AppColors.red)),
            ),
          ),
        ),
      );
    }

    if (message.messageType == 'video' && message.mediaUrl != null) {
      return GestureDetector(
        onTap: () => _showVideoPlayer(context, message.mediaUrl!),
        child: Stack(
          alignment: Alignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: AppNetworkImage(
                imageUrl: message.mediaUrl!,
                height: 180,
                width: double.infinity,
                fit: BoxFit.cover,
                preset: AppNetworkImagePreset.thumbnail,
                placeholder: (_) => Container(
                  height: 180,
                  color: AppColors.grey.shade200,
                ),
                errorBuilder: (_) => Container(
                  height: 180,
                  color: AppColors.grey.shade200,
                  child: const Center(
                      child: Icon(Icons.error_outline, color: AppColors.red)),
                ),
              ),
            ),
            ClipOval(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.black.withOpacity(0.45),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withOpacity(0.2),
                      width: 0.8,
                    ),
                  ),
                  child: const Icon(Icons.play_arrow,
                      color: AppColors.white, size: 40),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (message.messageType == 'audio' &&
        message.mediaUrl != null &&
        message.mediaUrl!.isNotEmpty) {
      return AudioMessageBubble(
        audioUrl: message.mediaUrl!,
        isMe: isMe,
        chatColor: chatColor,
      );
    }

    return Text(
      message.message,
      style: TextStyle(
        color: isMe ? AppColors.white : otherTextColor,
        fontSize: 14,
        height: 1.35,
      ),
      softWrap: true,
      textWidthBasis: TextWidthBasis.longestLine,
    );
  }

  Widget _buildTimeAndStatus(bool isMe) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _formatTime(message.createdAt),
          style: TextStyle(
            fontSize: 10,
            color: isMe
                ? AppColors.white.withOpacity(0.85)
                : AppColors.text.withOpacity(0.7),
          ),
        ),
        if (isMe) ...[
          const SizedBox(width: 4),
          _buildStatusIcon(),
        ],
      ],
    );
  }

  Widget _buildStatusIcon() {
    if (message.isPending) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Sending',
            style: TextStyle(
              fontSize: 10,
              color: AppColors.white.withOpacity(0.85),
            ),
          ),
          const SizedBox(width: 2),
          Icon(Icons.schedule,
              size: 12, color: AppColors.white.withOpacity(0.85)),
        ],
      );
    }

    if (message.isRead) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Read',
            style: TextStyle(
              fontSize: 10,
              color: AppColors.white.withOpacity(0.85),
            ),
          ),
          const SizedBox(width: 2),
          Icon(Icons.done_all,
              size: 12, color: AppColors.white.withOpacity(0.85)),
        ],
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.done, size: 12, color: AppColors.white.withOpacity(0.7)),
        const SizedBox(width: 2),
        Text(
          'Delivered',
          style: TextStyle(
            fontSize: 9,
            color: AppColors.white.withOpacity(0.7),
          ),
        ),
      ],
    );
  }

  void _showMessageOptions(BuildContext context) {
    final isMe = message.isOwn;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.35),
      isScrollControlled: true,
      builder: (context) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.card.withOpacity(isDark ? 0.55 : 0.72),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(20)),
              border: Border.all(
                color: isDark
                    ? Colors.white.withOpacity(0.1)
                    : Colors.white.withOpacity(0.55),
                width: 0.9,
              ),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withOpacity(isDark ? 0.05 : 0.18),
                  Colors.transparent,
                ],
              ),
            ),
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(top: 12),
                    decoration: BoxDecoration(
                      color: AppColors.greyColor.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (!isMe) ...[
                    _buildOptionTile(
                      icon: Icons.reply,
                      label: 'Reply',
                      color: AppColors.primary,
                      onTap: () {
                        Navigator.pop(context);
                        onReply?.call();
                      },
                    ),
                  ],
                  if (message.message.trim().isNotEmpty)
                    _buildOptionTile(
                      icon: Icons.copy,
                      label: 'Copy',
                      color: AppColors.primary,
                      onTap: () {
                        Navigator.pop(context);
                        _copyToClipboard(context);
                      },
                    ),
                  if (message.isPending && onRetry != null)
                    _buildOptionTile(
                      icon: Icons.refresh_rounded,
                      label: 'Retry send',
                      color: AppColors.primary,
                      onTap: () {
                        Navigator.pop(context);
                        onRetry?.call();
                      },
                    ),
                  if (isMe)
                    _buildOptionTile(
                      icon: Icons.delete_outline,
                      label: 'Delete',
                      color: AppColors.red,
                      onTap: () {
                        Navigator.pop(context);
                        _showDeleteDialog(context);
                      },
                    ),
                  if (!isMe)
                    _buildOptionTile(
                      icon: Icons.flag_outlined,
                      label: 'Report',
                      color: AppColors.red,
                      onTap: () {
                        Navigator.pop(context);
                        _showReportDialog(context);
                      },
                    ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOptionTile({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(label, style: TextStyle(color: color)),
      onTap: onTap,
    );
  }

  void _showDeleteDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Delete Message'),
        content: const Text('Are you sure you want to delete this message?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              context.read<ChatBloc>().add(
                    DeleteMessage(messageId: message.id),
                  );
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Message deleted',
                    style: TextStyle(color: AppColors.text),
                  ),
                  backgroundColor: AppColors.card,
                ),
              );
            },
            child: const Text('Delete', style: TextStyle(color: AppColors.red)),
          ),
        ],
      ),
    );
  }

  void _showReportDialog(BuildContext context) {
    String? selectedReason;
    final reasons = [
      'Spam',
      'Harassment',
      'Inappropriate content',
      'Fake information',
      'Other'
    ];

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Report Message'),
        content: StatefulBuilder(
          builder: (context, setState) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Why are you reporting this message?'),
              const SizedBox(height: 16),
              ...reasons.map((reason) => RadioListTile<String>(
                    title: Text(reason),
                    value: reason,
                    groupValue: selectedReason,
                    activeColor: AppColors.primary,
                    onChanged: (value) =>
                        setState(() => selectedReason = value),
                  )),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              if (selectedReason != null) {
                Navigator.pop(context);
                context.read<ChatBloc>().add(
                      ReportMessage(
                        messageId: message.id,
                        reason: selectedReason!,
                      ),
                    );
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Message reported',
                      style: TextStyle(color: AppColors.text),
                    ),
                    backgroundColor: AppColors.card,
                  ),
                );
              }
            },
            child: const Text('Report', style: TextStyle(color: AppColors.red)),
          ),
        ],
      ),
    );
  }

  void _copyToClipboard(BuildContext context) {
    Clipboard.setData(ClipboardData(text: message.message));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Copied to clipboard',
          style: TextStyle(color: AppColors.text),
        ),
        backgroundColor: AppColors.card,
      ),
    );
  }

  void _showImageViewer(BuildContext context, String url) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ImageViewer(
          imageUrl: url,
          caption: message.messageType == 'image' ? message.message : null,
        ),
      ),
    );
  }

  void _showVideoPlayer(BuildContext context, String url) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => VideoViewer(
          videoUrl: url,
          caption: message.messageType == 'video' ? message.message : null,
        ),
      ),
    );
  }

  String _formatTime(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return '${diff.inDays ~/ 7}w';
  }
}

class _Avatar extends StatelessWidget {
  final String userAvatar;

  const _Avatar({required this.userAvatar});

  @override
  Widget build(BuildContext context) {
    if (userAvatar.startsWith('http')) {
      return CircleAvatar(
        radius: 16,
        backgroundImage: appNetworkImageProvider(
          context,
          userAvatar,
          logicalWidth: 32,
        ),
      );
    }

    return CircleAvatar(
      radius: 16,
      backgroundColor: AppColors.primary.withOpacity(0.1),
      child: const Icon(Icons.person, size: 16, color: AppColors.primary),
    );
  }
}
