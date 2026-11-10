import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:audio_waveforms/audio_waveforms.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:clique/app/configs/colors.dart';
import 'package:clique/app/configs/theme.dart';

import 'package:clique/bloc/home/feed_bloc.dart';
import 'package:clique/core/models/feeds_models.dart';
import 'package:clique/core/clients/cloudinary_service.dart';
import 'package:clique/core/services/home/feed_service.dart';
import 'package:clique/core/services/user/user_service.dart';

import 'package:clique/ui/widgets/comments/comment_widgets.dart';
import 'package:clique/ui/widgets/common/token_suggestion_field.dart';
import 'package:clique/ui/widgets/common/app_network_image.dart';
import 'package:clique/ui/widgets/post/normal-post/repost_card.dart';

class PostDetailPage extends StatefulWidget {
  final int postId;
  final FeedPost? initialPost;

  const PostDetailPage({
    super.key,
    required this.postId,
    this.initialPost,
  });

  @override
  State<PostDetailPage> createState() => _PostDetailPageState();
}

class _PostDetailPageState extends State<PostDetailPage> {
  final TextEditingController _commentController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FeedService _feedService = FeedService();
  final CloudinaryService _cloudinaryService = CloudinaryService();
  final UserService _userService = UserService();
  final RecorderController _recorderController = RecorderController();
  StreamSubscription<Duration>? _recordingDurationSubscription;

  FeedPost? _post;
  List<Comment> _comments = [];
  Comment? _replyingToComment;

  bool _isLoadingPost = true;
  bool _isLoadingComments = false;
  bool _isSendingComment = false;
  bool _hasMoreComments = false;
  bool _canSendComment = false;
  bool _didRequestMore = false;
  bool _isRecordingVoice = false;
  bool _isStartingVoiceRecording = false;
  Duration _voiceDuration = Duration.zero;
  String? _voicePath;

  int _commentsPage = 1;
  int _currentUserId = 0;

  String? _commentsError;

  Timer? _commentsTimeoutTimer;
  Timer? _commentReloadTimer;

  @override
  void initState() {
    super.initState();

    _commentController.addListener(_onCommentChanged);
    _recordingDurationSubscription =
        _recorderController.onCurrentDuration.listen((duration) {
      if (!mounted) return;
      setState(() => _voiceDuration = duration);
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initialize();
    });
  }

  @override
  void dispose() {
    _commentsTimeoutTimer?.cancel();
    _commentReloadTimer?.cancel();
    _recordingDurationSubscription?.cancel();
    if (_isRecordingVoice) {
      _recorderController.stop();
    }
    _recorderController.dispose();

    _commentController
      ..removeListener(_onCommentChanged)
      ..dispose();

    _scrollController.dispose();

    super.dispose();
  }

  Future<void> _initialize() async {
    await _loadCurrentUser();
    _loadPostFromBloc();
    _loadComments(reset: true);
  }

  void _onCommentChanged() {
    final canSend = _commentController.text.trim().isNotEmpty;

    if (canSend == _canSendComment) return;

    setState(() {
      _canSendComment = canSend;
    });
  }

  Future<void> _startVoiceRecording() async {
    if (_isRecordingVoice || _isStartingVoiceRecording) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _isStartingVoiceRecording = true;
      _voiceDuration = Duration.zero;
    });

    try {
      final hasPermission = await _recorderController.checkPermission();
      if (!hasPermission) {
        throw Exception('Microphone permission is required');
      }

      final file = File(
        '${Directory.systemTemp.path}/Prive_comment_${DateTime.now().microsecondsSinceEpoch}.m4a',
      );

      _voicePath = file.path;
      await _recorderController.record(path: file.path);

      if (!mounted) return;

      setState(() {
        _isRecordingVoice = true;
        _isStartingVoiceRecording = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _isRecordingVoice = false;
        _isStartingVoiceRecording = false;
        _voicePath = null;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString()),
          backgroundColor: AppColors.card,
        ),
      );
    }
  }

  Future<void> _cancelVoiceRecording() async {
    final path = _voicePath;

    if (_isRecordingVoice) {
      await _recorderController.stop();
    }
    _recorderController.reset();

    if (path != null) {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    }

    if (!mounted) return;

    setState(() {
      _isRecordingVoice = false;
      _isStartingVoiceRecording = false;
      _voiceDuration = Duration.zero;
      _voicePath = null;
    });
  }

  Future<void> _finishVoiceRecording() async {
    if (!_isRecordingVoice) return;

    final fallbackPath = _voicePath;
    final recordedDuration = _voiceDuration;
    final path = await _recorderController.stop();
    _recorderController.reset();

    if (!mounted) return;

    setState(() {
      _isRecordingVoice = false;
      _isStartingVoiceRecording = false;
      _voiceDuration = Duration.zero;
      _voicePath = null;
      _isSendingComment = true;
    });

    final resolvedPath = path ?? fallbackPath;
    if (resolvedPath == null) {
      if (mounted) {
        setState(() => _isSendingComment = false);
      }
      return;
    }

    final file = File(resolvedPath);
    if (!await file.exists()) {
      if (mounted) {
        setState(() => _isSendingComment = false);
      }
      return;
    }

    if (recordedDuration < const Duration(seconds: 1)) {
      await file.delete();
      if (!mounted) return;
      setState(() => _isSendingComment = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Voice note is too short')),
      );
      return;
    }

    try {
      final audioUrl = await _cloudinaryService.uploadAudio(
        file,
        customFolder: 'prive_comments',
      );
      if (!mounted) return;

      context.read<FeedBloc>().add(
            CreatePostComment(
              postId: widget.postId,
              content: '',
              audioUrl: audioUrl,
              duration: recordedDuration.inSeconds,
              replyToCommentId: _replyingToComment?.id,
            ),
          );

      setState(() {
        _replyingToComment = null;
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to send voice note: $error'),
          backgroundColor: AppColors.card,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSendingComment = false);
      }
    }
  }

  Future<List<ComposerTokenSuggestion>> _suggestCommentTokens(
    ComposerTokenType type,
    String query,
  ) async {
    final normalizedQuery = query.trim().toLowerCase();

    try {
      if (type == ComposerTokenType.mention) {
        if (normalizedQuery.isEmpty) {
          return const [];
        }

        final users = await _userService.searchUsers(
          normalizedQuery,
          limit: 8,
        );

        return users
            .map((user) {
              final name = (user['name'] ?? user['displayName'] ?? 'User')
                  .toString()
                  .trim();
              final username =
                  (user['username'] ?? user['handle'] ?? '').toString().trim();
              final bioValue = user['bio']?.toString();
              final subtitle = bioValue != null ? bioValue.trim() : '';

              return ComposerTokenSuggestion(
                value:
                    username.isNotEmpty ? username : name.replaceAll(' ', '_'),
                label: username.isNotEmpty ? '@$username' : '@$name',
                subtitle: subtitle.isNotEmpty ? subtitle : null,
              );
            })
            .where((suggestion) => suggestion.value.isNotEmpty)
            .toList();
      }

      final hashtags = await _feedService.getTrendingHashtags(limit: 12);
      final seen = <String>{};
      final values = <String>[
        ...hashtags.map((item) => item['tag']?.toString().trim() ?? ''),
        'flutter',
        'technology',
        'design',
        'business',
        'community',
        'startup',
        'gaming',
        'music',
      ]
          .where((tag) => tag.isNotEmpty)
          .where((tag) => seen.add(tag.toLowerCase()))
          .toList();

      final filtered = normalizedQuery.isEmpty
          ? values
          : values.where((tag) => tag.toLowerCase().contains(normalizedQuery));

      return filtered
          .map(
            (tag) => ComposerTokenSuggestion(
              value: tag.startsWith('#') ? tag.substring(1) : tag,
              label: '#$tag',
              subtitle: 'Hashtag',
            ),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _loadCurrentUser() async {
    try {
      final user = await _userService.getCurrentUser();

      if (!mounted) return;

      setState(() {
        _currentUserId = _readInt(user['id']);
      });
    } catch (e) {
      debugPrint('Error loading user: $e');
    }
  }

  void _loadPostFromBloc() {
    if (widget.initialPost != null) {
      if (!mounted) return;

      setState(() {
        _post = widget.initialPost;
        _isLoadingPost = false;
      });
      return;
    }

    final posts = context.read<FeedBloc>().state.posts;

    FeedPost? found;

    for (final post in posts) {
      if (post.id == widget.postId) {
        found = post;
        break;
      }
    }

    if (!mounted) return;

    setState(() {
      _post = found;
      _isLoadingPost = false;
    });
  }

  void _loadComments({
    bool reset = false,
  }) {
    if (_isLoadingComments && !reset) return;

    _commentsTimeoutTimer?.cancel();

    if (reset) {
      _commentsPage = 1;
      _didRequestMore = false;
    }

    setState(() {
      _isLoadingComments = true;
      _commentsError = null;
    });

    _commentsTimeoutTimer = Timer(
      const Duration(seconds: 12),
      () {
        if (!mounted || !_isLoadingComments) return;

        setState(() {
          _isLoadingComments = false;
          _commentsError = 'Request timed out. Please try again.';
        });
      },
    );

    context.read<FeedBloc>().add(
          GetPostComments(
            postId: widget.postId,
            page: _commentsPage,
          ),
        );
  }

  void _loadMoreComments() {
    if (!_hasMoreComments || _isLoadingComments || _didRequestMore) return;

    _didRequestMore = true;
    _commentsPage += 1;
    _loadComments();
  }

  void _retryLoadComments() {
    _loadComments(reset: true);
  }

  void _addComment(String text) {
    final value = text.trim();

    if (value.isEmpty || _isSendingComment) return;

    HapticFeedback.lightImpact();

    setState(() {
      _isSendingComment = true;
    });

    _commentController.clear();

    context.read<FeedBloc>().add(
          CreatePostComment(
            postId: widget.postId,
            content: value,
            replyToCommentId: _replyingToComment?.id,
          ),
        );

    _commentReloadTimer?.cancel();

    _commentReloadTimer = Timer(
      const Duration(milliseconds: 550),
      () {
        if (!mounted) return;

        setState(() {
          _isSendingComment = false;
          _replyingToComment = null;
        });

        _loadComments(reset: true);
      },
    );
  }

  void _beginReply(Comment comment) {
    setState(() {
      _replyingToComment = comment;
    });
  }

  void _cancelReply() {
    if (!mounted) return;
    setState(() {
      _replyingToComment = null;
    });
  }

  bool get _isOwnPost {
    final post = _post;

    if (post == null || _currentUserId <= 0) return false;

    return _readPostUserId(post) == _currentUserId;
  }

  int _readPostUserId(FeedPost post) {
    final dynamic user = post.user;

    if (user is int) return user;

    try {
      final dynamic id = user.id;
      return _readInt(id);
    } catch (_) {
      return 0;
    }
  }

  int _readInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;

    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.of(context).viewInsets.bottom;

    return Scaffold(
      backgroundColor: AppColors.background,
      resizeToAvoidBottomInset: true,
      body: BlocListener<FeedBloc, FeedState>(
        listenWhen: (previous, current) {
          return previous.comments[widget.postId] !=
                  current.comments[widget.postId] ||
              previous.hasMoreComments[widget.postId] !=
                  current.hasMoreComments[widget.postId] ||
              previous.generalError != current.generalError ||
              previous.posts != current.posts;
        },
        listener: (context, state) {
          final postComments = state.comments[widget.postId];

          if (postComments != null) {
            _commentsTimeoutTimer?.cancel();

            setState(() {
              _comments = postComments;
              _hasMoreComments = state.hasMoreComments[widget.postId] ?? false;
              _isLoadingComments = false;
              _commentsError = null;
              _didRequestMore = false;
            });
          }

          if (state.generalError != null && state.generalError!.isNotEmpty) {
            _commentsTimeoutTimer?.cancel();

            setState(() {
              _isLoadingComments = false;
              _isSendingComment = false;
              _commentsError = state.generalError;
              _didRequestMore = false;
            });
          }

          final updatedPost = _findUpdatedPost(state.posts);

          if (updatedPost != null && mounted) {
            setState(() {
              _post = updatedPost;
              _isLoadingPost = false;
            });
          }
        },
        child: _buildBody(keyboardInset),
      ),
    );
  }

  FeedPost? _findUpdatedPost(List<FeedPost> posts) {
    for (final post in posts) {
      if (post.id == widget.postId) {
        return post;
      }
    }

    return null;
  }

  Widget _buildBody(double keyboardInset) {
    if (_isLoadingPost) {
      return const _LoadingScreen();
    }

    final post = _post;

    if (post == null) {
      return _PostNotFound(
        onBack: () => Navigator.pop(context),
      );
    }

    return Stack(
      children: [
        CustomScrollView(
          controller: _scrollController,
          physics: const BouncingScrollPhysics(),
          slivers: [
            _PostAppBar(
              onMore: _showPostOptions,
            ),
            SliverToBoxAdapter(
              child: _PostDetailSurface(
                post: post,
              ),
            ),
            _CommentsSection(
              comments: _comments,
              isLoading: _isLoadingComments,
              error: _commentsError,
              hasMore: _hasMoreComments,
              onRetry: _retryLoadComments,
              onLoadMore: _loadMoreComments,
              onLike: (comment) => context.read<FeedBloc>().add(
                    LikePostComment(
                      postId: widget.postId,
                      commentId: comment.id,
                    ),
                  ),
              onDislike: (comment) => context.read<FeedBloc>().add(
                    DislikePostComment(
                      postId: widget.postId,
                      commentId: comment.id,
                    ),
                  ),
              onReply: _beginReply,
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 130 + keyboardInset,
              ),
            ),
          ],
        ),
        _CommentComposer(
          avatar: post.user.avatar,
          controller: _commentController,
          replyingTo: _replyingToComment,
          onCancelReply: _cancelReply,
          canSend: _canSendComment && !_isSendingComment && !_isRecordingVoice,
          isSending: _isSendingComment,
          isRecordingVoice: _isRecordingVoice,
          isStartingVoiceRecording: _isStartingVoiceRecording,
          voiceDuration: _voiceDuration,
          onSend: () => _addComment(_commentController.text),
          onStartVoiceRecording: _startVoiceRecording,
          onCancelVoiceRecording: _cancelVoiceRecording,
          onFinishVoiceRecording: _finishVoiceRecording,
          suggestionsBuilder: _suggestCommentTokens,
        ),
      ],
    );
  }

  void _showPostOptions() {
    HapticFeedback.lightImpact();

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.transparent,
      barrierColor: Colors.black.withOpacity(0.35),
      builder: (_) {
        return _PostOptionsSheet(
          isOwnPost: _isOwnPost,
          onCopyLink: () {
            Navigator.pop(context);
            _showSnackBar('Link copied');
          },
          onShare: () {
            Navigator.pop(context);
            _showSnackBar('Share coming soon');
          },
          onReport: () {
            Navigator.pop(context);
            _showSnackBar('Report submitted');
          },
          onDelete: () {
            Navigator.pop(context);
            _confirmDelete();
          },
        );
      },
    );
  }

  void _confirmDelete() {
    showDialog(
      context: context,
      builder: (_) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text('Delete Post'),
          content: const Text(
            'Are you sure you want to delete this post? This action cannot be undone.',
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
              onPressed: () {
                Navigator.pop(context);
                _deletePost();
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
    final completer = Completer<void>();
    context.read<FeedBloc>().add(
          DeleteFeedPost(
            postId: widget.postId,
            completer: completer,
          ),
        );

    try {
      await completer.future;
      if (!mounted) return;
      _showSnackBar('Post deleted');
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      _showSnackBar('Could not delete post: $error');
    }
  }

  void _showSnackBar(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.card,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

class _PostAppBar extends StatelessWidget {
  final VoidCallback onMore;

  const _PostAppBar({
    required this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return SliverAppBar(
      floating: false,
      pinned: true,
      elevation: 0,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: AppColors.text,
      centerTitle: false,
      expandedHeight: 68,
      toolbarHeight: 68,
      titleSpacing: 4,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Post',
            style: AppTheme.blackTextStyle.copyWith(
              color: AppColors.text,
              fontSize: 20,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.5,
            ),
          ),
          Text(
            'Conversation and replies',
            style: AppTheme.greyTextStyle.copyWith(
              color: AppColors.textSecondary,
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
      leadingWidth: 58,
      leading: Padding(
        padding: const EdgeInsets.only(left: 12, top: 15, bottom: 15),
        child: _AppBarActionButton(
          icon: Icons.chevron_left_rounded,
          onTap: () => Navigator.pop(context),
        ),
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 12, top: 15, bottom: 15),
          child: _AppBarActionButton(
            icon: Icons.more_vert_rounded,
            onTap: onMore,
          ),
        ),
      ],
      flexibleSpace: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.background.withOpacity(isDarkMode ? 0.62 : 0.74),
              border: Border(
                bottom: BorderSide(
                  color: isDarkMode
                      ? Colors.white.withOpacity(0.08)
                      : Colors.black.withOpacity(0.04),
                  width: 0.8,
                ),
              ),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withOpacity(isDarkMode ? 0.04 : 0.14),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PostDetailSurface extends StatelessWidget {
  final FeedPost post;

  const _PostDetailSurface({
    required this.post,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 4, 0, 0),
      child: RepostCard(
        post: post,
        isDetailView: true,
      ),
    );
  }
}

class _AppBarActionButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _AppBarActionButton({
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: isDarkMode
                    ? Colors.white.withOpacity(0.10)
                    : Colors.white.withOpacity(0.55),
                border: Border.all(
                  color: isDarkMode
                      ? Colors.white.withOpacity(0.14)
                      : Colors.black.withOpacity(0.06),
                  width: 0.9,
                ),
              ),
              child: Icon(icon, color: AppColors.text, size: 20),
            ),
          ),
        ),
      ),
    );
  }
}

class _CommentsSection extends StatelessWidget {
  final List<Comment> comments;
  final bool isLoading;
  final String? error;
  final bool hasMore;
  final VoidCallback onRetry;
  final VoidCallback onLoadMore;
  final ValueChanged<Comment> onLike;
  final ValueChanged<Comment> onDislike;
  final ValueChanged<Comment> onReply;

  const _CommentsSection({
    required this.comments,
    required this.isLoading,
    required this.error,
    required this.hasMore,
    required this.onRetry,
    required this.onLoadMore,
    required this.onLike,
    required this.onDislike,
    required this.onReply,
  });

  @override
  Widget build(BuildContext context) {
    final threads = groupCommentsIntoThreads(comments);

    if (isLoading && comments.isEmpty) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(38),
          child: Center(
            child: CircularProgressIndicator(
              color: AppColors.primary,
              strokeWidth: 2.6,
            ),
          ),
        ),
      );
    }

    if (error != null && comments.isEmpty) {
      return SliverToBoxAdapter(
        child: _CommentsError(
          message: error!,
          onRetry: onRetry,
        ),
      );
    }

    if (comments.isEmpty) {
      return const SliverToBoxAdapter(
        child: _EmptyComments(),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            if (index == threads.length) {
              if (hasMore) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  onLoadMore();
                });

                return const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(
                    child: CircularProgressIndicator(
                      color: AppColors.secondary,
                      strokeWidth: 2,
                    ),
                  ),
                );
              }
              return const SizedBox(height: 8);
            }

            return RepaintBoundary(
              child: CommentThreadCard(
                thread: threads[index],
                isFirst: index == 0,
                isLast: index == threads.length - 1,
                onLike: onLike,
                onDislike: onDislike,
                onReply: onReply,
              ),
            );
          },
          childCount: threads.length + 1,
        ),
      ),
    );
  }
}

class _CommentComposer extends StatelessWidget {
  final String avatar;
  final TextEditingController controller;
  final Comment? replyingTo;
  final VoidCallback onCancelReply;
  final bool canSend;
  final bool isSending;
  final bool isRecordingVoice;
  final bool isStartingVoiceRecording;
  final Duration voiceDuration;
  final VoidCallback onSend;
  final VoidCallback onStartVoiceRecording;
  final VoidCallback onCancelVoiceRecording;
  final VoidCallback onFinishVoiceRecording;
  final ComposerTokenSuggestionsBuilder suggestionsBuilder;

  const _CommentComposer({
    required this.avatar,
    required this.controller,
    required this.replyingTo,
    required this.onCancelReply,
    required this.canSend,
    required this.isSending,
    required this.isRecordingVoice,
    required this.isStartingVoiceRecording,
    required this.voiceDuration,
    required this.onSend,
    required this.onStartVoiceRecording,
    required this.onCancelVoiceRecording,
    required this.onFinishVoiceRecording,
    required this.suggestionsBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.paddingOf(context).bottom;
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: EdgeInsets.fromLTRB(
              14,
              10,
              14,
              bottomPadding + 10,
            ),
            decoration: BoxDecoration(
              color: AppColors.card.withOpacity(isDarkMode ? 0.58 : 0.72),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              border: Border(
                top: BorderSide(
                  color: isDarkMode
                      ? Colors.white.withOpacity(0.08)
                      : Colors.white.withOpacity(0.55),
                  width: 0.9,
                ),
              ),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withOpacity(isDarkMode ? 0.04 : 0.16),
                  Colors.transparent,
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(isDarkMode ? 0.24 : 0.06),
                  blurRadius: 22,
                  offset: const Offset(0, -8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (replyingTo != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: AppColors.primary.withOpacity(0.14),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Replying to ${replyingTo!.userName}',
                            style: AppTheme.greyTextStyle.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: onCancelReply,
                          icon: const Icon(
                            Icons.close,
                            size: 18,
                            color: AppColors.primary,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                  ),
                if (isRecordingVoice)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.red.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: AppColors.red.withOpacity(0.16),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.mic,
                          size: 18,
                          color: AppColors.red,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Recording voice note ${_formatDuration(voiceDuration)}',
                            style: AppTheme.greyTextStyle.copyWith(
                              color: AppColors.red,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: onCancelVoiceRecording,
                          child: const Text('Cancel'),
                        ),
                      ],
                    ),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _Avatar(
                        avatar: avatar,
                        size: 34,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: AppColors.background.withOpacity(
                            isDarkMode ? 0.55 : 0.72,
                          ),
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(
                            color: isDarkMode
                                ? Colors.white.withOpacity(0.08)
                                : Colors.black.withOpacity(0.05),
                          ),
                        ),
                        child: TokenSuggestionField(
                          controller: controller,
                          enabled: !isSending,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) {
                            if (canSend) onSend();
                          },
                          style: const TextStyle(
                            fontSize: 15,
                            height: 1.3,
                          ),
                          decoration: InputDecoration(
                            hintText: replyingTo != null
                                ? 'Write a reply...'
                                : 'Reply to this thread...',
                            hintStyle: AppTheme.greyTextStyle.copyWith(
                              fontSize: 14,
                              color: AppColors.textHint,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 13,
                            ),
                          ),
                          suggestionsBuilder: suggestionsBuilder,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    GestureDetector(
                      onTap: isRecordingVoice
                          ? onFinishVoiceRecording
                          : (isStartingVoiceRecording
                              ? null
                              : onStartVoiceRecording),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: isRecordingVoice
                              ? AppColors.red
                              : AppColors.primary.withOpacity(0.12),
                          shape: BoxShape.circle,
                          boxShadow: !isRecordingVoice
                              ? [
                                  BoxShadow(
                                    color: AppColors.primary.withOpacity(0.2),
                                    blurRadius: 14,
                                    offset: const Offset(0, 6),
                                  ),
                                ]
                              : null,
                        ),
                        child: Center(
                          child: isStartingVoiceRecording
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    color: AppColors.primary,
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  isRecordingVoice
                                      ? Icons.stop_rounded
                                      : Icons.mic_rounded,
                                  size: 20,
                                  color: isRecordingVoice
                                      ? AppColors.secondary
                                      : AppColors.primary,
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    GestureDetector(
                      onTap: canSend ? onSend : null,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: canSend
                              ? AppColors.primary
                              : AppColors.textHint.withOpacity(0.18),
                          shape: BoxShape.circle,
                          boxShadow: canSend
                              ? [
                                  BoxShadow(
                                    color: AppColors.primary.withOpacity(0.28),
                                    blurRadius: 14,
                                    offset: const Offset(0, 6),
                                  ),
                                ]
                              : null,
                        ),
                        child: Center(
                          child: isSending
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    color: AppColors.secondary,
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  Icons.send_rounded,
                                  size: 20,
                                  color: canSend
                                      ? AppColors.white
                                      : AppColors.grey,
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
}

class _Avatar extends StatelessWidget {
  final String avatar;
  final double size;

  const _Avatar({
    required this.avatar,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    if (avatar.isEmpty) {
      return _fallback();
    }

    if (avatar.startsWith('http')) {
      return ClipOval(
        child: AppNetworkImage(
          imageUrl: avatar,
          width: size,
          height: size,
          fit: BoxFit.cover,
          preset: AppNetworkImagePreset.avatar,
          errorBuilder: (_) => _fallback(),
          placeholder: (_) => _fallback(),
        ),
      );
    }

    return ClipOval(
      child: Image.asset(
        avatar,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _fallback(),
      ),
    );
  }

  Widget _fallback() {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.primary.withOpacity(0.12),
      ),
      child: Icon(
        Icons.person,
        size: size * 0.58,
        color: AppColors.primary,
      ),
    );
  }
}

class _PostOptionsSheet extends StatelessWidget {
  final bool isOwnPost;
  final VoidCallback onCopyLink;
  final VoidCallback onShare;
  final VoidCallback onReport;
  final VoidCallback onDelete;

  const _PostOptionsSheet({
    required this.isOwnPost,
    required this.onCopyLink,
    required this.onShare,
    required this.onReport,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.card.withOpacity(isDarkMode ? 0.55 : 0.68),
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(30),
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
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.greyColor.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                _OptionTile(
                  icon: Icons.link,
                  title: 'Copy Link',
                  color: AppColors.black87,
                  onTap: onCopyLink,
                ),
                _OptionTile(
                  icon: Icons.share_outlined,
                  title: 'Share Post',
                  color: AppColors.black87,
                  onTap: onShare,
                ),
                if (isOwnPost) ...[
                  const Divider(height: 1),
                  _OptionTile(
                    icon: Icons.delete_outline,
                    title: 'Delete Post',
                    color: AppColors.redAccent,
                    onTap: onDelete,
                  ),
                ],
                const Divider(height: 1),
                _OptionTile(
                  icon: Icons.flag_outlined,
                  title: 'Report',
                  color: AppColors.redAccent,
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

class _OptionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color color;
  final VoidCallback onTap;

  const _OptionTile({
    required this.icon,
    required this.title,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(
        icon,
        color: color,
        size: 22,
      ),
      title: Text(
        title,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
      onTap: onTap,
    );
  }
}

class _CommentsError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _CommentsError({
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(
        horizontal: 20,
        vertical: 30,
      ),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppColors.card.withOpacity(isDarkMode ? 0.55 : 0.72),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDarkMode
              ? Colors.white.withOpacity(0.10)
              : Colors.white.withOpacity(0.55),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDarkMode ? 0.24 : 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.redAccent.withOpacity(0.1),
            ),
            child: const Icon(
              Icons.error_outline,
              size: 28,
              color: AppColors.redAccent,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            style: AppTheme.greyTextStyle.copyWith(
              color: AppColors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: onRetry,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(120, 46),
              backgroundColor: AppColors.primary,
            ),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _EmptyComments extends StatelessWidget {
  const _EmptyComments();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.transparent,
      ),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.secondary.withOpacity(0.1),
            ),
            child: Icon(
              Icons.chat_bubble_outline,
              size: 22,
              color: AppColors.secondary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No comments yet',
            style: AppTheme.blackTextStyle.copyWith(
              color: AppColors.text,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Be the first to comment',
            style: AppTheme.greyTextStyle.copyWith(
              fontSize: 11.5,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _PostNotFound extends StatelessWidget {
  final VoidCallback onBack;

  const _PostNotFound({
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline,
              size: 64,
              color: AppColors.grey,
            ),
            const SizedBox(height: 16),
            Text(
              'Post not found',
              style: AppTheme.greyTextStyle,
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: onBack,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
              ),
              child: const Text('Go Back'),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: const Stack(
        children: [
          Center(
            child: CircularProgressIndicator(
              color: AppColors.primary,
              strokeWidth: 2.6,
            ),
          ),
        ],
      ),
    );
  }
}
