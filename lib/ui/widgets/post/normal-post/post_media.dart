import 'package:clique/core/models/feeds_models.dart';
import 'package:clique/app/configs/colors.dart';
import 'package:clique/ui/widgets/post/normal-post/post_document.dart';
import 'package:clique/ui/widgets/post/normal-post/post_image.dart';
import 'package:clique/ui/widgets/post/normal-post/post_video.dart';
import 'package:flutter/material.dart';

class PostMedia extends StatelessWidget {
  final FeedPost post;
  final bool isDetailView;
  final bool isActive;

  const PostMedia({
    super.key,
    required this.post,
    this.isDetailView = false,
    this.isActive = true,
  });

  @override
  Widget build(BuildContext context) {
    final imageAttachments = post.attachments
        .where((attachment) => attachment.type.toLowerCase() == 'image')
        .take(4)
        .toList();
    final attachment = _primaryAttachment(post.attachments);

    if (attachment == null) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.zero,
        child: ColoredBox(
          color: AppColors.black,
          child: imageAttachments.length > 1
              ? AspectRatio(
                  aspectRatio: isDetailView ? 0.92 : 1,
                  child: _ImageCollage(
                    post: post,
                    attachments: imageAttachments,
                  ),
                )
              : _SinglePostMedia(
                  post: post,
                  attachment: attachment,
                  isActive: isActive,
                ),
        ),
      ),
    );
  }

  Attachment? _primaryAttachment(List<Attachment> attachments) {
    if (attachments.isEmpty) return null;

    for (final attachment in attachments) {
      final type = attachment.type.toLowerCase();

      if (type == 'image') return attachment;
    }

    for (final attachment in attachments) {
      final type = attachment.type.toLowerCase();

      if (type == 'video') return attachment;
    }

    return attachments.first;
  }
}

class _SinglePostMedia extends StatelessWidget {
  final FeedPost post;
  final Attachment attachment;
  final bool isActive;

  const _SinglePostMedia({
    required this.post,
    required this.attachment,
    required this.isActive,
  });

  @override
  Widget build(BuildContext context) {
    final width = attachment.width;
    final height = attachment.height;
    final ratio = width != null && height != null && width > 0 && height > 0
        ? width / height
        : 4 / 5;
    final type = attachment.type.toLowerCase();
    final viewportRatio = ratio.clamp(4 / 5, 16 / 9).toDouble();

    return AspectRatio(
      // Preserve comfortable source ratios, but bound very tall and panoramic
      // media so one post never consumes the entire feed viewport.
      aspectRatio: viewportRatio,
      child: switch (type) {
        'image' => PostImage(post: post, attachment: attachment),
        'video' => PostVideo(
            post: post,
            attachment: attachment,
            isActive: isActive,
          ),
        'document' ||
        'file' ||
        'pdf' =>
          PostDocument(post: post, attachment: attachment),
        _ => PostDocument(post: post, attachment: attachment),
      },
    );
  }
}

class _ImageCollage extends StatelessWidget {
  final FeedPost post;
  final List<Attachment> attachments;

  const _ImageCollage({
    required this.post,
    required this.attachments,
  });

  @override
  Widget build(BuildContext context) {
    if (attachments.length == 2) {
      return Row(
        children: [
          Expanded(child: _tile(attachments[0])),
          const SizedBox(width: 2),
          Expanded(child: _tile(attachments[1])),
        ],
      );
    }

    if (attachments.length == 3) {
      return Row(
        children: [
          Expanded(
            flex: 6,
            child: _tile(attachments[0]),
          ),
          const SizedBox(width: 2),
          Expanded(
            flex: 5,
            child: Column(
              children: [
                Expanded(child: _tile(attachments[1])),
                const SizedBox(height: 2),
                Expanded(child: _tile(attachments[2])),
              ],
            ),
          ),
        ],
      );
    }

    return GridView.builder(
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: attachments.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 2,
        mainAxisSpacing: 2,
      ),
      itemBuilder: (context, index) {
        return _tile(attachments[index]);
      },
    );
  }

  Widget _tile(Attachment attachment) {
    return PostImage(
      post: post,
      attachment: attachment,
    );
  }
}
