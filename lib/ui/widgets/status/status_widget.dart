import 'dart:ui' show ImageFilter;

import 'package:clique/core/models/status_model.dart';
import 'package:flutter/material.dart';
import 'package:clique/app/configs/colors.dart';
import 'package:clique/app/configs/theme.dart';
import 'package:clique/ui/widgets/common/app_network_image.dart';

class StatusWidget extends StatelessWidget {
  final String name;
  final String avatar;
  final VoidCallback onTap;
  final bool isAddStatus;
  final int statusCount;
  final bool hasUnviewed;
  final bool compact;

  const StatusWidget({
    super.key,
    required this.name,
    required this.avatar,
    required this.onTap,
    this.isAddStatus = false,
    this.statusCount = 0,
    this.hasUnviewed = false,
    this.compact = false,
  });

  factory StatusWidget.fromStoryUser({
    required StoryUser user,
    required VoidCallback onTap,
    int statusCount = 0,
    bool hasUnviewed = false,
  }) {
    return StatusWidget(
      name: user.name,
      avatar: user.avatar,
      onTap: onTap,
      statusCount: statusCount,
      hasUnviewed: hasUnviewed,
      isAddStatus: false,
      compact: false,
    );
  }

  factory StatusWidget.addStatus({required VoidCallback onTap}) {
    return StatusWidget(
      name: 'Your Story',
      avatar: '',
      onTap: onTap,
      isAddStatus: true,
      statusCount: 0,
      hasUnviewed: false,
      compact: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasActiveStories = isAddStatus || statusCount > 0;
    final ringColor = !hasActiveStories ? AppColors.border : null;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final compactSurface =
        isDark ? const Color(0xFF121B25) : const Color(0xFFFCFDFE);
    final avatarSize = compact
        ? 50.0
        : (MediaQuery.sizeOf(context).width * 0.15).clamp(56.0, 64.0);

    final glassTint = compactSurface.withOpacity(isDark ? 0.6 : 0.72);
    final glassBorder =
        isDark ? Colors.white.withOpacity(0.10) : Colors.white.withOpacity(0.6);
    final badgeBackground =
        isDark ? Colors.white.withOpacity(0.10) : Colors.white.withOpacity(0.7);

    return Material(
      color: AppColors.transparent,
      child: SizedBox(
        width: avatarSize + (compact ? 8 : 10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    // 🧊 Glass ring container
                    Container(
                      width: avatarSize,
                      height: avatarSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: _getAvatarGradient(),
                        border: isAddStatus || !hasActiveStories
                            ? Border.all(
                                color: ringColor ?? AppColors.border,
                                width: 1.2,
                              )
                            : null,
                        boxShadow: hasActiveStories
                            ? [
                                BoxShadow(
                                  color: AppColors.storyRingPurple
                                      .withOpacity(isDark ? 0.25 : 0.18),
                                  blurRadius: 10,
                                  spreadRadius: -2,
                                  offset: const Offset(0, 3),
                                ),
                              ]
                            : [
                                BoxShadow(
                                  color: Colors.black
                                      .withOpacity(isDark ? 0.24 : 0.06),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: ClipOval(
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                            child: Container(
                              color: glassTint,
                              child: _buildAvatar(),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Glass count badge
                    if (!isAddStatus && statusCount > 1)
                      Positioned(
                        bottom: 0,
                        right: 1,
                        child: ClipOval(
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                            child: Container(
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                color: badgeBackground,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: glassBorder,
                                  width: 1,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  statusCount > 9 ? '9+' : '$statusCount',
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.white
                                        : AppColors.black87,
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    // Glass add badge
                    if (isAddStatus)
                      Positioned(
                        bottom: 0,
                        right: 1,
                        child: ClipOval(
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                            child: Container(
                              width: 21,
                              height: 21,
                              decoration: BoxDecoration(
                                color: AppColors.primary.withOpacity(
                                  isDark ? 0.85 : 0.9,
                                ),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: glassBorder,
                                  width: 1,
                                ),
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Colors.white.withOpacity(0.25),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                              child: const Icon(
                                Icons.add,
                                color: AppColors.white,
                                size: 13,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                SizedBox(height: compact ? 3 : 5),
                Text(
                  isAddStatus ? 'Your Story' : name,
                  style: AppTheme.blackTextStyle.copyWith(
                    fontSize: compact ? 9.5 : 10,
                    fontWeight: hasUnviewed ? FontWeight.w700 : FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Gradient? _getAvatarGradient() {
    if (isAddStatus) return null;
    if (statusCount <= 0) return null;

    if (hasUnviewed) {
      return const LinearGradient(
        colors: [
          AppColors.storyRingPurple,
          AppColors.storyRingRed,
          AppColors.storyRingOrange,
        ],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );
    }

    return LinearGradient(
      colors: [
        AppColors.grey.withOpacity(0.3),
        AppColors.grey.withOpacity(0.1),
      ],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );
  }

  Widget _buildAvatar() {
    final hasValidAvatar = avatar.isNotEmpty && avatar != 'null';

    if (!hasValidAvatar) {
      return Container(
        color: AppColors.backgroundColor,
        child: Center(
          child: Icon(
            isAddStatus ? Icons.add_a_photo : Icons.person,
            color: AppColors.textSecondary,
            size: 28,
          ),
        ),
      );
    }

    if (avatar.startsWith('http')) {
      return AppNetworkImage(
        imageUrl: avatar,
        fit: BoxFit.cover,
        preset: AppNetworkImagePreset.avatar,
        placeholder: (_) => Container(
          color: AppColors.backgroundColor,
        ),
        errorBuilder: (_) => Container(
          color: AppColors.backgroundColor,
          child: Icon(Icons.person, color: AppColors.textSecondary, size: 28),
        ),
      );
    }

    return ClipOval(
      child: Image.asset(
        avatar,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          color: AppColors.backgroundColor,
          child: Icon(Icons.person, color: AppColors.textSecondary, size: 28),
        ),
      ),
    );
  }
}
