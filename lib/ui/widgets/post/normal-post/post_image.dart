import 'package:clique/app/configs/colors.dart';
import 'package:clique/core/models/feeds_models.dart';
import 'package:clique/ui/widgets/common/ui/image_viewer.dart';
import 'package:clique/ui/widgets/common/app_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class PostImage extends StatelessWidget {
  final FeedPost post;
  final Attachment attachment;

  const PostImage({
    super.key,
    required this.post,
    required this.attachment,
  });

  @override
  Widget build(BuildContext context) {
    final imageUrl = attachment.url;

    if (imageUrl.trim().isEmpty) {
      return ColoredBox(
        color: AppColors.black,
        child: Center(
          child: Icon(
            Icons.broken_image_outlined,
            size: 42,
            color: AppColors.textHint,
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();

        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) {
              return ImageViewer(
                imageUrl: imageUrl,
                caption: post.content.trim().isNotEmpty ? post.content : null,
              );
            },
          ),
        );
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: AppColors.black),
          AppNetworkImage(
            imageUrl: imageUrl,
            fit: BoxFit.contain,
            preset: AppNetworkImagePreset.card,
            placeholder: (_) => const ColoredBox(
              color: AppColors.black,
              child: Center(
                child: Icon(
                  Icons.image_outlined,
                  size: 34,
                  color: AppColors.white24,
                ),
              ),
            ),
            errorBuilder: (_) {
              return ColoredBox(
                color: AppColors.black,
                child: Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    size: 42,
                    color: AppColors.textHint,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
