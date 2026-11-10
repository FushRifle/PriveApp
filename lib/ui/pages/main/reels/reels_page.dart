import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:clique/app/configs/colors.dart';
import 'package:clique/core/router/named_routes.dart';
import 'package:clique/bloc/reels/reel_bloc.dart';
import 'package:clique/bloc/user/user_bloc.dart';
import 'package:clique/ui/widgets/reels/reel_item.dart';

class ReelsPage extends StatefulWidget {
  final VoidCallback? onBack;
  final bool isVisible;

  const ReelsPage({
    super.key,
    this.onBack,
    this.isVisible = true,
  });

  @override
  State<ReelsPage> createState() => _ReelsPageState();
}

class _ReelsPageState extends State<ReelsPage> with WidgetsBindingObserver {
  late PageController _pageController;
  late final ReelBloc _reelBloc;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pageController = PageController();
    _reelBloc = ReelBloc()..add(const LoadReels());
    _loadCurrentUser();
  }

  void _loadCurrentUser() {
    context.read<UserBloc>().add(LoadCurrentUser());
  }

  @override
  void didUpdateWidget(covariant ReelsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isVisible && widget.isVisible) {
      _reelBloc.add(RefreshReels());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.isVisible) {
      _reelBloc.add(RefreshReels());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    _reelBloc.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: AppColors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
    );

    return BlocProvider.value(
      value: _reelBloc,
      child: BlocConsumer<ReelBloc, ReelState>(
        listener: (context, state) {
          if (state.error != null) {
            _showGlassSnack(context, state.error!);
            context.read<ReelBloc>().add(ClearReelError());
          }
        },
        builder: (context, state) {
          final reels = state.reels;
          final isLoading = state.isLoading;
          final isLoadingMore = state.isLoadingMore;
          final hasMore = state.hasMore;
          final isRefreshing = state.isRefreshing;
          final showInitialLoader = reels.isEmpty && isLoading;

          return BlocBuilder<UserBloc, UserState>(
            builder: (context, userState) {
              final currentUserId = userState.currentUser?['id'] ?? 0;

              return PopScope(
                canPop: false,
                onPopInvokedWithResult: (didPop, result) {
                  if (didPop) return;
                  _handleBack();
                },
                child: Scaffold(
                  backgroundColor: AppColors.backgroundColor,
                  body: Stack(
                    children: [
                      showInitialLoader
                          ? const _GlassLoader(
                              label: 'Loading reels',
                            )
                          : PageView.builder(
                              controller: _pageController,
                              scrollDirection: Axis.vertical,
                              itemCount: reels.length + 1,
                              onPageChanged: (index) {
                                setState(() {
                                  _currentIndex = index;
                                });
                                if (index >= reels.length - 2 &&
                                    hasMore &&
                                    !isLoadingMore &&
                                    !isRefreshing) {
                                  context.read<ReelBloc>().add(LoadMoreReels());
                                }
                              },
                              itemBuilder: (context, index) {
                                if (index == reels.length) {
                                  if (hasMore) {
                                    return const _GlassLoader(
                                      label: 'Loading more reels',
                                    );
                                  } else if (reels.isEmpty) {
                                    return const _GlassMessage(
                                      icon: Icons.video_library_outlined,
                                      title: 'No reels available',
                                      subtitle:
                                          'Check back soon for fresh content',
                                    );
                                  } else {
                                    return const _GlassMessage(
                                      icon: Icons.check_circle_outline_rounded,
                                      title: "You're all caught up",
                                      subtitle: 'No more reels to watch',
                                    );
                                  }
                                }

                                return RefreshIndicator(
                                  onRefresh: () async {
                                    context
                                        .read<ReelBloc>()
                                        .add(RefreshReels());
                                    await Future.delayed(
                                        const Duration(milliseconds: 500));
                                  },
                                  color: AppColors.secondary,
                                  child: ReelItem(
                                    reel: reels[index],
                                    isActive: widget.isVisible &&
                                        index == _currentIndex,
                                    shouldPreload: widget.isVisible &&
                                        (index == _currentIndex ||
                                            index == _currentIndex + 1),
                                    onNextReel: () {
                                      if (index < reels.length - 1) {
                                        _pageController.nextPage(
                                          duration:
                                              const Duration(milliseconds: 300),
                                          curve: Curves.easeInOut,
                                        );
                                      }
                                    },
                                    index: index,
                                    currentUserId: currentUserId,
                                  ),
                                );
                              },
                            ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  void _handleBack() {
    if (widget.onBack != null) {
      widget.onBack!();
      return;
    }

    if (Navigator.canPop(context)) {
      Navigator.pop(context);
      return;
    }

    Navigator.pushReplacementNamed(context, NamedRoutes.homeScreen);
  }

  /// Glass-styled snackbar for reel errors.
  void _showGlassSnack(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.white.withOpacity(0.2),
                  width: 0.9,
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      message,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        padding: EdgeInsets.zero,
      ),
    );
  }
}

/// Glass loader shown during initial load and pagination.
class _GlassLoader extends StatelessWidget {
  final String label;

  const _GlassLoader({required this.label});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.1),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withOpacity(0.18),
                width: 0.9,
              ),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withOpacity(0.1),
                  Colors.transparent,
                ],
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  label,
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.85),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Glass empty / caught-up message card.
class _GlassMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _GlassMessage({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 320),
              padding: const EdgeInsets.all(26),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.1),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Colors.white.withOpacity(0.18),
                  width: 0.9,
                ),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withOpacity(0.1),
                    Colors.transparent,
                  ],
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    color: Colors.white.withOpacity(0.7),
                    size: 42,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.75),
                      fontSize: 13,
                      height: 1.35,
                    ),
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
