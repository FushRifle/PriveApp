import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:clique/bloc/auth/auth_bloc.dart';
import 'package:clique/bloc/home/feed_bloc.dart';
import 'package:clique/app/configs/colors.dart';
import 'package:clique/core/models/feeds_models.dart';
import 'package:clique/core/services/home/feed_service.dart';
import 'package:clique/ui/widgets/post/anonymous/anonymous_post_card.dart';
import 'package:clique/ui/pages/main/home/edit_post_page.dart';
import 'package:clique/ui/pages/main/home/post_detail_page.dart';
import 'package:clique/ui/pages/main/home/repost_page.dart';

import 'package:clique/ui/widgets/post/poll/poll_post_card.dart';
import 'package:clique/ui/widgets/post/question/question_post_card.dart';
import 'package:clique/ui/widgets/home/custom_bottom_sheet.dart';
import 'package:clique/ui/widgets/post/normal-post/post_actions.dart';
import 'package:clique/ui/widgets/post/normal-post/post_footer.dart';
import 'package:clique/ui/widgets/post/normal-post/post_header.dart';
import 'package:clique/ui/widgets/post/normal-post/post_media.dart';
import 'package:clique/ui/widgets/post/normal-post/post_reaction_picker.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:visibility_detector/visibility_detector.dart';

class CardPost extends StatefulWidget {
  final FeedPost post;
  final bool isDetailView;
  final bool showOuterDividers;

  const CardPost({
    super.key,
    required this.post,
    this.isDetailView = false,
    this.showOuterDividers = true,
  });

  @override
  State<CardPost> createState() => _CardPostState();
}

class _CardPostState extends State<CardPost> {
  final FeedService _feedService = FeedService();
  final GlobalKey _likeActionKey = GlobalKey();
  late bool _isLiked;
  late bool _isSaved;
  late bool _isReposted;
  late int _likeCount;
  late int _commentCount;
  late int _shareCount;
  late int _repostCount;
  late int _viewCount;
  IconData? _selectedReactionIcon;
  Color? _selectedReactionColor;
  String? _selectedReactionLabel;
  bool _isOwnPost = false;
  Timer? _viewSyncTimer;
  DateTime? _lastViewSyncAt;
  double _visibleFraction = 0;
  bool _isViewRequestInFlight = false;
  bool _isMediaVisible = false;

  bool get _hasMedia => widget.post.attachments.isNotEmpty;
  bool get _showsVideo {
    final attachments = widget.post.attachments;
    final hasImage = attachments.any(
      (attachment) => attachment.type.toLowerCase() == 'image',
    );
    return !hasImage &&
        attachments.any(
          (attachment) => attachment.type.toLowerCase() == 'video',
        );
  }

  bool get _canEditPost =>
      _isOwnPost &&
      DateTime.now().difference(widget.post.createdAt) <=
          const Duration(hours: 2);

  @override
  void initState() {
    super.initState();

    _syncPostState();
    _syncOwnership();
  }

  @override
  void didUpdateWidget(covariant CardPost oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.post.id != widget.post.id ||
        oldWidget.post.likes != widget.post.likes ||
        oldWidget.post.comments != widget.post.comments ||
        oldWidget.post.shares != widget.post.shares ||
        oldWidget.post.reposts != widget.post.reposts ||
        oldWidget.post.views != widget.post.views ||
        oldWidget.post.isLiked != widget.post.isLiked ||
        oldWidget.post.reaction != widget.post.reaction ||
        oldWidget.post.isSaved != widget.post.isSaved ||
        oldWidget.post.isReposted != widget.post.isReposted) {
      _syncPostState();
    }

    if (oldWidget.post.id != widget.post.id) {
      _viewSyncTimer?.cancel();
      _visibleFraction = 0;
      _lastViewSyncAt = null;
      _isMediaVisible = false;
      _syncOwnership();
    }
  }

  @override
  void dispose() {
    _viewSyncTimer?.cancel();
    super.dispose();
  }

  void _syncPostState() {
    _isLiked = widget.post.isLiked;
    _isSaved = widget.post.isSaved;
    _isReposted = widget.post.isReposted;
    _likeCount = widget.post.likes;
    _commentCount = widget.post.comments;
    _shareCount = widget.post.shares;
    _repostCount = widget.post.reposts;
    _viewCount = widget.post.views;
    if (_isLiked) {
      final reaction = _reactionForLabel(widget.post.reaction);
      _selectedReactionIcon = reaction.icon;
      _selectedReactionColor = reaction.color;
      _selectedReactionLabel = reaction.label;
    } else {
      _selectedReactionIcon = null;
      _selectedReactionColor = null;
      _selectedReactionLabel = null;
    }
  }

  void _syncOwnership() {
    final currentUserId = _readInt(
      context.read<AuthBloc>().state.user?['id'],
    );
    _isOwnPost = currentUserId > 0 && widget.post.user.id == currentUserId;
  }

  int _readInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  void _openDetail() {
    if (widget.isDetailView) return;

    unawaited(_recordView());

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: context.read<FeedBloc>(),
          child: PostDetailPage(
            postId: widget.post.id,
          ),
        ),
      ),
    );
  }

  Future<void> _recordView() async {
    if (_isViewRequestInFlight) return;
    _isViewRequestInFlight = true;
    try {
      final views = await _feedService.recordPostView(widget.post.id);
      _lastViewSyncAt = DateTime.now();
      if (mounted && views >= 0 && views != _viewCount) {
        setState(() => _viewCount = views);
      }
    } catch (_) {
    } finally {
      _isViewRequestInFlight = false;
    }
  }

  void _onVisibilityChanged(VisibilityInfo info) {
    _visibleFraction = info.visibleFraction;
    // Video setup is one of the most expensive operations in a feed. Waiting
    // until the card is meaningfully visible avoids controller churn during a
    // fast fling while still preparing the preview before the user interacts.
    final mediaVisible = _showsVideo && info.visibleFraction >= 0.45;
    if (_isMediaVisible != mediaVisible && mounted) {
      setState(() => _isMediaVisible = mediaVisible);
    }

    if (_visibleFraction < 0.55) {
      _viewSyncTimer?.cancel();
      _viewSyncTimer = null;
      return;
    }

    if (_viewSyncTimer != null) return;
    final lastSync = _lastViewSyncAt;
    final delay = lastSync == null ||
            DateTime.now().difference(lastSync) >= const Duration(seconds: 30)
        ? const Duration(milliseconds: 700)
        : const Duration(seconds: 30) - DateTime.now().difference(lastSync);
    _viewSyncTimer = Timer(delay, _syncVisibleView);
  }

  Future<void> _syncVisibleView() async {
    _viewSyncTimer = null;
    if (!mounted || _visibleFraction < 0.55) return;
    await _recordView();
    if (!mounted || _visibleFraction < 0.55) return;
    _viewSyncTimer = Timer(
      const Duration(seconds: 30),
      _syncVisibleView,
    );
  }

  void _toggleLike() {
    if (!mounted) return;

    HapticFeedback.lightImpact();

    final wasLiked = _isLiked;

    setState(() {
      _isLiked = !wasLiked;
      _likeCount += wasLiked ? -1 : 1;

      if (_likeCount < 0) {
        _likeCount = 0;
      }

      if (_isLiked) {
        _selectedReactionIcon = Icons.favorite_rounded;
        _selectedReactionColor = AppColors.redAccent;
        _selectedReactionLabel = 'Love';
      } else {
        _selectedReactionIcon = null;
        _selectedReactionColor = null;
        _selectedReactionLabel = null;
      }
    });

    if (wasLiked) {
      context.read<FeedBloc>().add(
            UnlikeFeedPost(postId: widget.post.id),
          );
    } else {
      context.read<FeedBloc>().add(
            LikeFeedPost(postId: widget.post.id, reaction: 'Love'),
          );
    }
  }

  void _showReactionSheet() {
    final box = _likeActionKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      showPostReactionPicker(
        context,
        onSelected: _applyReaction,
      );
      return;
    }

    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) {
      showPostReactionPicker(
        context,
        onSelected: _applyReaction,
      );
      return;
    }

    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final bottomRight =
        box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay);
    final anchor = Rect.fromLTRB(
      topLeft.dx,
      topLeft.dy,
      bottomRight.dx,
      bottomRight.dy,
    );

    showPostReactionPicker(
      context,
      onSelected: _applyReaction,
      anchorRect: anchor,
    );
  }

  void _applyReaction(PostReaction reaction) {
    final wasLiked = _isLiked;

    setState(() {
      _isLiked = true;
      _selectedReactionIcon = reaction.icon;
      _selectedReactionColor = reaction.color;
      _selectedReactionLabel = reaction.label;
      if (!wasLiked) {
        _likeCount += 1;
      }
    });

    context.read<FeedBloc>().add(
          LikeFeedPost(
            postId: widget.post.id,
            reaction: reaction.label,
          ),
        );

    _showComingSoon('Reacted ${reaction.label}');
  }

  PostReaction _reactionForLabel(String? label) {
    final normalized = label?.trim().toLowerCase();
    return postReactions.firstWhere(
      (reaction) => reaction.label.toLowerCase() == normalized,
      orElse: () => postReactions[1],
    );
  }

  void _openComments() {
    HapticFeedback.lightImpact();

    if (widget.isDetailView) return;

    customBottomSheetComments(
      context,
      postId: widget.post.id,
    );
  }

  void _showPostOptions() {
    HapticFeedback.lightImpact();
    final editWindowRemaining = widget.post.createdAt
        .add(const Duration(hours: 2))
        .difference(DateTime.now());

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.transparent,
      barrierColor: Colors.black.withOpacity(0.35),
      builder: (_) {
        return _PostOptionsSheet(
          canEdit: _canEditPost,
          canDelete: _isOwnPost,
          editWindowRemaining: editWindowRemaining,
          onEdit: () {
            Navigator.pop(context);
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => BlocProvider.value(
                  value: context.read<FeedBloc>(),
                  child: EditPostPage(
                    postId: widget.post.id,
                    ownerId: widget.post.user.id,
                    initialContent: widget.post.content,
                    createdAt: widget.post.createdAt,
                  ),
                ),
              ),
            );
          },
          onDelete: () {
            Navigator.pop(context);
            if (_isOwnPost) {
              _confirmDelete();
            }
          },
          onRepost: () {
            Navigator.pop(context);
            _repost();
          },
          onShare: () {
            Navigator.pop(context);
            _share();
          },
          onReport: () {
            Navigator.pop(context);
            _showComingSoon('Report submitted');
          },
        );
      },
    );
  }

  void _toggleSave() {
    HapticFeedback.lightImpact();

    final wasSaved = _isSaved;

    setState(() {
      _isSaved = !wasSaved;
    });

    if (wasSaved) {
      context.read<FeedBloc>().add(UnsaveFeedPost(postId: widget.post.id));
      _showComingSoon('Removed from saved posts');
    } else {
      context.read<FeedBloc>().add(SaveFeedPost(postId: widget.post.id));
      _showComingSoon('Post saved');
    }
  }

  void _share() {
    HapticFeedback.lightImpact();

    setState(() {
      _shareCount += 1;
    });

    context.read<FeedBloc>().add(ShareFeedPost(postId: widget.post.id));
    _showComingSoon('Share recorded');
  }

  void _repost() {
    if (_isReposted) {
      _showComingSoon('Already reposted');
      return;
    }

    HapticFeedback.lightImpact();
    _showRepostSheet();
  }

  void _showRepostSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.transparent,
      barrierColor: Colors.black.withOpacity(0.35),
      isScrollControlled: true,
      builder: (context) {
        return _GlassSheetContainer(
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.repeat_rounded),
                    title: Text(
                      'Repost',
                      style: TextStyle(color: AppColors.text),
                    ),
                    subtitle: Text(
                      'Share this post instantly',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      _performRepost(
                        postType: widget.post.postType,
                        isAnonymous: widget.post.isAnonymous,
                        anonymousCategory: widget.post.anonymousCategory,
                        pollOptions: widget.post.pollOptions.isNotEmpty
                            ? widget.post.pollOptions
                            : null,
                        pollExpirationHours: widget.post.pollExpirationHours,
                      );
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.edit_note_rounded),
                    title: Text(
                      'Repost with caption',
                      style: TextStyle(color: AppColors.text),
                    ),
                    subtitle: Text(
                      'Add your own text before reposting',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      _openRepostPage();
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _openRepostPage() {
    Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: context.read<FeedBloc>(),
          child: RepostPage(post: widget.post),
        ),
      ),
    );
  }

  void _performRepost({
    String content = '',
    String postType = 'standard',
    bool isAnonymous = false,
    String? anonymousCategory,
    List<String>? pollOptions,
    int? pollExpirationHours,
  }) {
    setState(() {
      _isReposted = true;
      _repostCount += 1;
    });

    context.read<FeedBloc>().add(
          RepostFeedPost(
            postId: widget.post.id,
            content: content,
            postType: postType,
            isAnonymous: isAnonymous,
            anonymousCategory: anonymousCategory,
            pollOptions: pollOptions,
            pollExpirationHours: pollExpirationHours,
          ),
        );
    _showComingSoon(
      content.isEmpty ? 'Reposted' : 'Reposted with caption',
    );
  }

  void _confirmDelete() {
    showDialog(
      context: context,
      builder: (_) {
        return AlertDialog(
          backgroundColor: AppColors.cardColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Delete Post',
            style: TextStyle(color: AppColors.text),
          ),
          content: Text(
            'Are you sure you want to delete this post? This action cannot be undone.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                'Cancel',
                style: TextStyle(
                  color: AppColors.greyColor,
                ),
              ),
            ),
            TextButton(
              onPressed: () async {
                Navigator.pop(context);
                await _deletePost();
              },
              child: Text(
                'Delete',
                style: TextStyle(
                  color: AppColors.redColor,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _deletePost() async {
    final messenger = ScaffoldMessenger.of(context);
    final completer = Completer<void>();
    context.read<FeedBloc>().add(
          DeleteFeedPost(
            postId: widget.post.id,
            completer: completer,
          ),
        );

    try {
      await completer.future;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Post deleted')));
    } catch (error) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Could not delete post: $error')),
        );
    }
  }

  void _showComingSoon(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 1),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final glassTint = AppColors.card.withOpacity(isDarkMode ? 0.62 : 0.72);
    final glassBorder = isDarkMode
        ? Colors.white.withOpacity(0.10)
        : Colors.white.withOpacity(0.55);

    return VisibilityDetector(
      key: ValueKey('post_visibility_${widget.post.id}'),
      onVisibilityChanged: _onVisibilityChanged,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _openDetail,
        child: Container(
          margin: widget.isDetailView
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius:
                widget.isDetailView ? null : BorderRadius.circular(22),
            boxShadow: widget.isDetailView
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withOpacity(isDarkMode ? 0.28 : 0.08),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
          ),
          clipBehavior: Clip.antiAlias,
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: widget.isDetailView ? 0 : 14,
              sigmaY: widget.isDetailView ? 0 : 14,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: widget.isDetailView ? AppColors.card : glassTint,
                borderRadius:
                    widget.isDetailView ? null : BorderRadius.circular(22),
                border: widget.isDetailView
                    ? (widget.showOuterDividers
                        ? Border(
                            top: BorderSide(
                              color: AppColors.border.withOpacity(0.42),
                            ),
                            bottom: BorderSide(
                              color: AppColors.border.withOpacity(0.42),
                            ),
                          )
                        : null)
                    : Border.all(color: glassBorder, width: 0.9),
                gradient: widget.isDetailView
                    ? null
                    : LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.white.withOpacity(isDarkMode ? 0.05 : 0.16),
                          Colors.transparent,
                        ],
                      ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PostHeader(
                    post: widget.post,
                    isOwnProfile: _isOwnPost,
                    onMoreTap: widget.isDetailView ? null : _showPostOptions,
                  ),
                  if (widget.post.isPoll)
                    PollPostBody(
                      post: widget.post,
                      isDetailView: widget.isDetailView,
                    )
                  else if (widget.post.isQuestion)
                    QuestionPostBody(
                      post: widget.post,
                      isDetailView: widget.isDetailView,
                    )
                  else if (widget.post.isAnonymousPost)
                    AnonymousPostBody(
                      post: widget.post,
                      isDetailView: widget.isDetailView,
                    )
                  else if (widget.post.content.trim().isNotEmpty)
                    PostFooter(
                      post: widget.post,
                      isTextOnly: !_hasMedia,
                      maxLines:
                          widget.isDetailView ? null : (_hasMedia ? 4 : 5),
                    ),
                  if (_hasMedia)
                    PostMedia(
                      post: widget.post,
                      isDetailView: widget.isDetailView,
                      isActive: widget.isDetailView || _isMediaVisible,
                    ),
                  PostActions(
                    isLiked: _isLiked,
                    likeCount: _likeCount,
                    commentCount: _commentCount,
                    shareCount: _shareCount,
                    viewCount: _viewCount,
                    repostCount: _repostCount,
                    isSaved: _isSaved,
                    isReposted: _isReposted,
                    onLike: _toggleLike,
                    onLikeLongPress: _showReactionSheet,
                    likeActionKey: _likeActionKey,
                    onComment: _openComments,
                    onSave: _toggleSave,
                    onShare: _share,
                    onRepost: _repost,
                    selectedReactionIcon: _selectedReactionIcon,
                    selectedReactionColor: _selectedReactionColor,
                    selectedReactionLabel: _selectedReactionLabel,
                    showLikeAction: !widget.post.isPoll,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Frosted-glass container used by the repost bottom sheet.
class _GlassSheetContainer extends StatelessWidget {
  final Widget child;
  const _GlassSheetContainer({required this.child});

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.cardColor.withOpacity(isDarkMode ? 0.55 : 0.68),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(
              color: isDarkMode
                  ? Colors.white.withOpacity(0.10)
                  : Colors.white.withOpacity(0.65),
              width: 0.9,
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withOpacity(isDarkMode ? 0.05 : 0.18),
                Colors.transparent,
              ],
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _PostOptionsSheet extends StatelessWidget {
  final bool canEdit;
  final bool canDelete;
  final Duration editWindowRemaining;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onRepost;
  final VoidCallback onShare;
  final VoidCallback onReport;

  const _PostOptionsSheet({
    required this.canEdit,
    required this.canDelete,
    required this.editWindowRemaining,
    required this.onEdit,
    required this.onDelete,
    required this.onRepost,
    required this.onShare,
    required this.onReport,
  });

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.cardColor.withOpacity(isDarkMode ? 0.55 : 0.68),
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(32),
            ),
            border: Border.all(
              color: isDarkMode
                  ? Colors.white.withOpacity(0.10)
                  : Colors.white.withOpacity(0.65),
              width: 0.9,
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withOpacity(isDarkMode ? 0.05 : 0.18),
                Colors.transparent,
              ],
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 14),
                  width: 46,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.greyColor.withOpacity(0.24),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                if (canEdit)
                  Column(
                    children: [
                      _PostOptionTile(
                        icon: Icons.edit_outlined,
                        title: 'Edit Post',
                        onTap: onEdit,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
                        child: Row(
                          children: [
                            Icon(
                              Icons.timer_outlined,
                              size: 14,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Edit expires in ${_formatEditWindow(editWindowRemaining)}',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                if (canDelete) ...[
                  _PostOptionTile(
                    icon: Icons.delete_outline,
                    title: 'Delete Post',
                    color: AppColors.redColor,
                    onTap: onDelete,
                  ),
                  Divider(height: 1, color: AppColors.divider),
                ],
                _PostOptionTile(
                  icon: Icons.repeat_rounded,
                  title: 'Repost',
                  onTap: onRepost,
                ),
                _PostOptionTile(
                  icon: Icons.share_outlined,
                  title: 'Share',
                  onTap: onShare,
                ),
                Divider(height: 1, color: AppColors.divider),
                _PostOptionTile(
                  icon: Icons.flag_outlined,
                  title: 'Report Post',
                  color: AppColors.redColor,
                  onTap: onReport,
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _formatEditWindow(Duration duration) {
  if (duration <= Duration.zero) return '0m';

  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);

  if (hours > 0 && minutes > 0) {
    return '$hours h $minutes m';
  }

  if (hours > 0) {
    return '$hours h';
  }

  return '$minutes m';
}

class _PostOptionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color? color;
  final VoidCallback onTap;

  const _PostOptionTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveColor = color ?? AppColors.text;

    return ListTile(
      leading: Icon(
        icon,
        color: effectiveColor,
      ),
      title: Text(
        title,
        style: TextStyle(
          color: effectiveColor,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
    );
  }
}
