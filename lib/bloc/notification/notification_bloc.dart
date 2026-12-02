import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:clique/core/services/notification/notification_service.dart';

part 'notification_event.dart';
part 'notification_state.dart';

class NotificationBloc extends Bloc<NotificationEvent, NotificationState> {
  final NotificationService _notificationService = NotificationService();
  static const int _pageSize = 20;
  int _listGeneration = 0;
  bool _unreadOnly = false;

  NotificationBloc() : super(const NotificationState()) {
    on<LoadNotifications>(_onLoadNotifications);
    on<RefreshNotifications>(_onRefreshNotifications);
    on<LoadMoreNotifications>(_onLoadMoreNotifications);
    on<MarkNotificationAsRead>(_onMarkNotificationAsRead);
    on<MarkAllNotificationsAsRead>(_onMarkAllNotificationsAsRead);
    on<DeleteNotification>(_onDeleteNotification);
    on<DeleteAllNotifications>(_onDeleteAllNotifications);
    on<LoadNotificationPreferences>(_onLoadNotificationPreferences);
    on<UpdateNotificationPreferences>(_onUpdateNotificationPreferences);
    on<TogglePushNotifications>(_onTogglePushNotifications);
    on<ToggleEmailNotifications>(_onToggleEmailNotifications);
    on<ToggleLikeNotifications>(_onToggleLikeNotifications);
    on<ToggleCommentNotifications>(_onToggleCommentNotifications);
    on<ToggleFollowNotifications>(_onToggleFollowNotifications);
    on<ToggleMessageNotifications>(_onToggleMessageNotifications);
    on<FilterNotifications>(_onFilterNotifications);
    on<ClearNotificationFilter>(_onClearNotificationFilter);
    on<ClearUnreadCount>(_onClearUnreadCount);
    on<NewNotificationReceived>(_onNewNotificationReceived);
    on<ClearNotificationError>(_onClearNotificationError);
    on<ResetNotificationState>(_onResetNotificationState);
  }

  Future<void> _onLoadNotifications(
    LoadNotifications event,
    Emitter<NotificationState> emit,
  ) =>
      _fetchPage(emit,
          page: event.page, unreadOnly: event.unreadOnly, useCache: true);

  Future<void> _onRefreshNotifications(
    RefreshNotifications event,
    Emitter<NotificationState> emit,
  ) =>
      _fetchPage(emit, page: 1, unreadOnly: event.unreadOnly);

  Future<void> _fetchPage(
    Emitter<NotificationState> emit, {
    required int page,
    required bool unreadOnly,
    bool useCache = false,
  }) async {
    if (state.isRefreshing) return;
    final generation = ++_listGeneration;
    _unreadOnly = unreadOnly;

    if (useCache && page == 1 && !unreadOnly && state.notifications.isEmpty) {
      final cache = _notificationService.getCachedNotifications();
      if (cache != null) {
        emit(state.copyWith(
          notifications: _parseNotifications(cache['notifications']),
          hasMore: _hasMore(cache, page),
          totalUnreadCount: _readInt(cache['unreadCount']),
        ));
      }
    }
    final hasContent = state.notifications.isNotEmpty;
    emit(state.copyWith(
      status: hasContent
          ? NotificationStatus.refreshing
          : NotificationStatus.loading,
      isLoading: !hasContent,
      isRefreshing: true,
      isLoadingMore: false,
      clearError: true,
    ));

    try {
      final result = await _notificationService.getNotifications(
        page: page,
        pageSize: _pageSize,
        unreadOnly: unreadOnly,
      );
      if (generation != _listGeneration || emit.isDone) return;

      emit(state.copyWith(
        notifications: _parseNotifications(result['notifications']),
        hasMore: _hasMore(result, page),
        currentPage: page,
        totalUnreadCount: _readInt(result['unreadCount']),
        status: NotificationStatus.success,
        isLoading: false,
        isRefreshing: false,
        clearError: true,
      ));
    } catch (_) {
      if (generation != _listGeneration || emit.isDone) return;
      emit(state.copyWith(
        status: NotificationStatus.error,
        isLoading: false,
        isRefreshing: false,
        error: 'Couldn’t load notifications. Pull down to try again.',
      ));
    }
  }

  bool _hasMore(Map<String, dynamic> result, int page) =>
      page * _pageSize < _readInt(result['total']);

  Future<void> _onLoadMoreNotifications(
    LoadMoreNotifications event,
    Emitter<NotificationState> emit,
  ) async {
    if (!state.hasMore ||
        state.isLoading ||
        state.isLoadingMore ||
        state.isRefreshing) {
      return;
    }
    final generation = _listGeneration;

    emit(state.copyWith(
      status: NotificationStatus.loadingMore,
      isLoadingMore: true,
      clearError: true,
    ));

    try {
      final nextPage = state.currentPage + 1;
      final result = await _notificationService.getNotifications(
        page: nextPage,
        pageSize: _pageSize,
        unreadOnly: _unreadOnly,
      );

      if (generation != _listGeneration || emit.isDone) return;
      final newNotifications = _parseNotifications(result['notifications']);

      final updatedNotifications = _dedupeNotifications([
        ...state.notifications,
        ...newNotifications,
      ]);

      emit(state.copyWith(
        notifications: updatedNotifications,
        hasMore: _hasMore(result, nextPage),
        totalUnreadCount: _readInt(result['unreadCount']),
        currentPage: nextPage,
        status: NotificationStatus.success,
        isLoadingMore: false,
      ));
    } catch (_) {
      if (generation != _listGeneration || emit.isDone) return;
      emit(state.copyWith(
        status: NotificationStatus.error,
        isLoadingMore: false,
        error: 'Couldn’t load more notifications.',
      ));
    }
  }

  Future<void> _onMarkNotificationAsRead(
    MarkNotificationAsRead event,
    Emitter<NotificationState> emit,
  ) async {
    final originalNotifications = state.notifications;
    final originalUnreadCount = state.totalUnreadCount;
    NotificationItem? target;
    for (final notification in state.notifications) {
      if (notification.id == event.notificationId) {
        target = notification;
        break;
      }
    }

    if (target == null || target.isRead) return;

    // Optimistic update
    final updatedNotifications = state.notifications.map((n) {
      if (n.id == event.notificationId && !n.isRead) {
        return n.copyWith(isRead: true);
      }
      return n;
    }).toList();

    final newUnreadCount =
        state.totalUnreadCount > 0 ? state.totalUnreadCount - 1 : 0;

    emit(state.copyWith(
      notifications: updatedNotifications,
      totalUnreadCount: newUnreadCount,
    ));

    try {
      await _notificationService.markAsRead(event.notificationId);
    } catch (e) {
      emit(state.copyWith(
        notifications: originalNotifications,
        totalUnreadCount: originalUnreadCount,
        error: e.toString(),
      ));
    }
  }

  Future<void> _onMarkAllNotificationsAsRead(
    MarkAllNotificationsAsRead event,
    Emitter<NotificationState> emit,
  ) async {
    final originalNotifications = state.notifications;
    final originalUnreadCount = state.totalUnreadCount;

    // Optimistic update - mark all as read
    final updatedNotifications = state.notifications.map((n) {
      return n.copyWith(isRead: true);
    }).toList();

    emit(state.copyWith(
      notifications: updatedNotifications,
      totalUnreadCount: 0,
    ));

    try {
      await _notificationService.markAllAsRead();
    } catch (e) {
      // Refresh to restore correct state
      add(RefreshNotifications());
      emit(state.copyWith(
        notifications: originalNotifications,
        totalUnreadCount: originalUnreadCount,
        error: e.toString(),
      ));
    }
  }

  Future<void> _onDeleteNotification(
    DeleteNotification event,
    Emitter<NotificationState> emit,
  ) async {
    final originalNotifications = state.notifications;
    final originalUnreadCount = state.totalUnreadCount;

    // Optimistic update - remove notification
    final updatedNotifications =
        state.notifications.where((n) => n.id != event.notificationId).toList();

    final removedUnread = originalNotifications
        .any((n) => n.id == event.notificationId && !n.isRead);
    final newUnreadCount = removedUnread && originalUnreadCount > 0
        ? originalUnreadCount - 1
        : originalUnreadCount;

    emit(state.copyWith(
      notifications: updatedNotifications,
      totalUnreadCount: newUnreadCount,
      isDeleting: true,
    ));

    try {
      await _notificationService.deleteNotification(event.notificationId);
      emit(state.copyWith(isDeleting: false));
    } catch (e) {
      // Refresh to restore correct state
      add(RefreshNotifications());
      emit(state.copyWith(
        notifications: originalNotifications,
        totalUnreadCount: originalUnreadCount,
        isDeleting: false,
        error: e.toString(),
      ));
    }
  }

  Future<void> _onDeleteAllNotifications(
    DeleteAllNotifications event,
    Emitter<NotificationState> emit,
  ) async {
    emit(state.copyWith(
      isDeleting: true,
    ));

    try {
      await _notificationService.deleteAllNotifications();
      emit(state.copyWith(
        notifications: [],
        totalUnreadCount: 0,
        hasMore: false,
        isDeleting: false,
      ));
    } catch (e) {
      emit(state.copyWith(
        isDeleting: false,
        error: e.toString(),
      ));
    }
  }

  Future<void> _onLoadNotificationPreferences(
    LoadNotificationPreferences event,
    Emitter<NotificationState> emit,
  ) async {
    emit(state.copyWith(
      preferencesStatus: NotificationStatus.loading,
      clearError: true,
    ));

    try {
      final prefs = await _notificationService.getPreferences();
      emit(state.copyWith(
        preferences: NotificationPreferences.fromJson(prefs),
        preferencesStatus: NotificationStatus.success,
        clearError: true,
      ));
    } catch (e) {
      emit(state.copyWith(
        preferencesStatus: NotificationStatus.error,
        error: e.toString(),
      ));
    }
  }

  Future<void> _onUpdateNotificationPreferences(
    UpdateNotificationPreferences event,
    Emitter<NotificationState> emit,
  ) async {
    final previousPreferences = state.preferences;

    try {
      if (previousPreferences != null) {
        emit(state.copyWith(
          preferences: NotificationPreferences.fromJson(event.preferences),
          clearError: true,
        ));
      }

      final result =
          await _notificationService.updatePreferences(event.preferences);
      emit(state.copyWith(
        preferences: NotificationPreferences.fromJson(result),
        clearError: true,
      ));
    } catch (e) {
      emit(state.copyWith(
        preferences: previousPreferences,
        error: e.toString(),
      ));
    }
  }

  // Convenience toggle methods
  Future<void> _onTogglePushNotifications(
    TogglePushNotifications event,
    Emitter<NotificationState> emit,
  ) async {
    if (state.preferences == null) return;
    final updatedPrefs =
        state.preferences!.copyWith(pushEnabled: event.enabled);
    add(UpdateNotificationPreferences(preferences: updatedPrefs.toJson()));
  }

  Future<void> _onToggleEmailNotifications(
    ToggleEmailNotifications event,
    Emitter<NotificationState> emit,
  ) async {
    if (state.preferences == null) return;
    final updatedPrefs =
        state.preferences!.copyWith(emailEnabled: event.enabled);
    add(UpdateNotificationPreferences(preferences: updatedPrefs.toJson()));
  }

  Future<void> _onToggleLikeNotifications(
    ToggleLikeNotifications event,
    Emitter<NotificationState> emit,
  ) async {
    if (state.preferences == null) return;
    final updatedPrefs =
        state.preferences!.copyWith(likeNotifications: event.enabled);
    add(UpdateNotificationPreferences(preferences: updatedPrefs.toJson()));
  }

  Future<void> _onToggleCommentNotifications(
    ToggleCommentNotifications event,
    Emitter<NotificationState> emit,
  ) async {
    if (state.preferences == null) return;
    final updatedPrefs =
        state.preferences!.copyWith(commentNotifications: event.enabled);
    add(UpdateNotificationPreferences(preferences: updatedPrefs.toJson()));
  }

  Future<void> _onToggleFollowNotifications(
    ToggleFollowNotifications event,
    Emitter<NotificationState> emit,
  ) async {
    if (state.preferences == null) return;
    final updatedPrefs =
        state.preferences!.copyWith(followNotifications: event.enabled);
    add(UpdateNotificationPreferences(preferences: updatedPrefs.toJson()));
  }

  Future<void> _onToggleMessageNotifications(
    ToggleMessageNotifications event,
    Emitter<NotificationState> emit,
  ) async {
    if (state.preferences == null) return;
    final updatedPrefs =
        state.preferences!.copyWith(messageNotifications: event.enabled);
    add(UpdateNotificationPreferences(preferences: updatedPrefs.toJson()));
  }

  void _onFilterNotifications(
    FilterNotifications event,
    Emitter<NotificationState> emit,
  ) {
    emit(state.copyWith(
      filterType: event.type,
      filterFromDate: event.fromDate,
      filterToDate: event.toDate,
    ));
    add(RefreshNotifications());
  }

  void _onClearNotificationFilter(
    ClearNotificationFilter event,
    Emitter<NotificationState> emit,
  ) {
    emit(state.copyWith(
      clearFilterType: true,
      clearFilterFromDate: true,
      clearFilterToDate: true,
    ));
    add(RefreshNotifications());
  }

  void _onClearUnreadCount(
    ClearUnreadCount event,
    Emitter<NotificationState> emit,
  ) {
    emit(state.copyWith(totalUnreadCount: 0));
  }

  void _onNewNotificationReceived(
    NewNotificationReceived event,
    Emitter<NotificationState> emit,
  ) {
    final newNotification = NotificationItem.fromJson(event.notification);

    // Add to beginning of list if not already present
    final exists = state.notifications.any((n) => n.id == newNotification.id);
    if (!exists) {
      final updatedNotifications = _dedupeNotifications(
        [newNotification, ...state.notifications],
      );
      final newUnreadCount =
          state.totalUnreadCount + (newNotification.isRead ? 0 : 1);

      emit(state.copyWith(
        notifications: updatedNotifications,
        totalUnreadCount: newUnreadCount,
      ));
    }
  }

  void _onClearNotificationError(
    ClearNotificationError event,
    Emitter<NotificationState> emit,
  ) {
    emit(state.copyWith(clearError: true));
  }

  void _onResetNotificationState(
    ResetNotificationState event,
    Emitter<NotificationState> emit,
  ) {
    _listGeneration++;
    emit(const NotificationState());
  }

  List<NotificationItem> _dedupeNotifications(
    List<NotificationItem> notifications,
  ) {
    final seen = <int>{};
    final deduped = <NotificationItem>[];

    for (final notification in notifications) {
      if (seen.add(notification.id)) {
        deduped.add(notification);
      }
    }

    return deduped;
  }

  List<NotificationItem> _parseNotifications(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => NotificationItem.fromJson(
              Map<String, dynamic>.from(item),
            ))
        .where((item) => item.id > 0)
        .toList();
  }

  int _readInt(dynamic value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;
}
