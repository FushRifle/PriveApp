import 'dart:ui' show ImageFilter;

import 'package:clique/app/configs/colors.dart';
import 'package:clique/app/configs/theme.dart';
import 'package:clique/bloc/auth/auth_bloc.dart';
import 'package:clique/bloc/chat/chat_bloc.dart';
import 'package:clique/core/services/chat/chat_service.dart';
import 'package:clique/ui/pages/main/chat/chat_page.dart';
import 'package:clique/ui/widgets/common/app_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class ArchivedChatPage extends StatefulWidget {
  const ArchivedChatPage({super.key});

  @override
  State<ArchivedChatPage> createState() => _ArchivedChatPageState();
}

class _ArchivedChatPageState extends State<ArchivedChatPage> {
  final ChatService _chatService = ChatService();
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final conversations = _archivedConversations();
    final filtered = conversations.where((conversation) {
      final query = _query.trim().toLowerCase();
      if (query.isEmpty) return true;
      return conversation.name.toLowerCase().contains(query) ||
          conversation.username.toLowerCase().contains(query) ||
          conversation.lastMessage.toLowerCase().contains(query);
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.backgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_rounded, size: 22),
        ),
        titleSpacing: 4,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Archived chats',
              style: AppTheme.blackTextStyle.copyWith(
                color: AppColors.text,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              '${conversations.length} conversations',
              style: AppTheme.greyTextStyle.copyWith(fontSize: 11),
            ),
          ],
        ),
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              decoration: BoxDecoration(
                color:
                    AppColors.backgroundColor.withOpacity(isDark ? 0.62 : 0.74),
                border: Border(
                  bottom: BorderSide(
                    color: isDark
                        ? Colors.white.withOpacity(0.08)
                        : Colors.black.withOpacity(0.04),
                    width: 0.8,
                  ),
                ),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withOpacity(isDark ? 0.04 : 0.14),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                child: TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value),
                  decoration: InputDecoration(
                    hintText: 'Search archived chats',
                    prefixIcon:
                        const Icon(Icons.manage_search_rounded, size: 20),
                    filled: true,
                    fillColor:
                        AppColors.cardColor.withOpacity(isDark ? 0.55 : 0.72),
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: isDark
                            ? Colors.white.withOpacity(0.08)
                            : Colors.white.withOpacity(0.5),
                        width: 0.9,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: isDark
                            ? Colors.white.withOpacity(0.08)
                            : Colors.white.withOpacity(0.5),
                        width: 0.9,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: AppColors.primary.withOpacity(0.4),
                        width: 0.9,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? _emptyState()
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 24),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      return _ArchivedChatTile(
                        conversation: filtered[index],
                        onOpen: () => _openChat(filtered[index]),
                        onUnarchive: () => _unarchive(filtered[index]),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  List<ConversationModel> _archivedConversations() {
    final ownerId = _readCurrentUserId();
    final archivedIds =
        _chatService.readArchivedConversationIds(cacheOwnerId: ownerId);
    final byId = <int, ConversationModel>{};

    for (final conv in context.read<ChatBloc>().state.conversations) {
      if (archivedIds.contains(conv.id)) byId[conv.id] = conv;
    }

    for (final raw in _chatService.readCachedConversations(
      cacheOwnerId: ownerId,
    )) {
      try {
        final model = ConversationModel.fromJson(raw);
        if (archivedIds.contains(model.id)) byId[model.id] = model;
      } catch (_) {}
    }

    final conversations = byId.values.toList();
    conversations.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return conversations;
  }

  Future<void> _unarchive(ConversationModel conversation) async {
    await _chatService.unarchiveConversation(
      conversation.id,
      cacheOwnerId: _readCurrentUserId(),
    );
    if (!mounted) return;
    HapticFeedback.lightImpact();
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${conversation.name} moved to inbox'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _openChat(ConversationModel conversation) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: context.read<ChatBloc>(),
          child: ChatPage(
            conversationId: conversation.id,
            userName: conversation.name,
            userAvatar: conversation.avatar,
            userId: conversation.userId,
          ),
        ),
      ),
    );
  }

  Widget _emptyState() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 320),
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: AppColors.cardColor.withOpacity(isDark ? 0.55 : 0.72),
                borderRadius: BorderRadius.circular(20),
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
                    Colors.white.withOpacity(isDark ? 0.04 : 0.14),
                    Colors.transparent,
                  ],
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.archive_outlined,
                    size: 56,
                    color: AppColors.primary.withOpacity(0.45),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No archived chats',
                    style: AppTheme.blackTextStyle.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Archived conversations will appear here.',
                    textAlign: TextAlign.center,
                    style: AppTheme.greyTextStyle,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  int? _readCurrentUserId() {
    final user = context.read<AuthBloc>().state.user;
    final rawId = user?['id'];
    if (rawId is int) return rawId;
    if (rawId is num) return rawId.toInt();
    return int.tryParse(rawId?.toString() ?? '');
  }
}

class _ArchivedChatTile extends StatelessWidget {
  final ConversationModel conversation;
  final VoidCallback onOpen;
  final VoidCallback onUnarchive;

  const _ArchivedChatTile({
    required this.conversation,
    required this.onOpen,
    required this.onUnarchive,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.cardColor.withOpacity(isDark ? 0.55 : 0.72),
            borderRadius: BorderRadius.circular(14),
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
                Colors.white.withOpacity(isDark ? 0.03 : 0.12),
                Colors.transparent,
              ],
            ),
          ),
          child: ListTile(
            onTap: onOpen,
            contentPadding: const EdgeInsets.fromLTRB(16, 5, 8, 5),
            minTileHeight: 66,
            leading: _avatar(isDark),
            title: Text(
              conversation.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.blackTextStyle.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Text(
              conversation.lastMessage.isEmpty
                  ? 'No messages yet'
                  : conversation.lastMessage,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.greyTextStyle.copyWith(fontSize: 11),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (conversation.unreadCount > 0)
                  ClipOval(
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                      child: Container(
                        constraints:
                            const BoxConstraints(minWidth: 22, minHeight: 22),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withOpacity(0.9),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withOpacity(0.25),
                            width: 0.8,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            conversation.unreadCount > 99
                                ? '99+'
                                : conversation.unreadCount.toString(),
                            style: const TextStyle(
                              color: AppColors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: 'Unarchive',
                  onPressed: onUnarchive,
                  icon: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: AppColors.secondary.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withOpacity(0.08)
                                : Colors.white.withOpacity(0.5),
                            width: 0.8,
                          ),
                        ),
                        child: const Icon(
                          Icons.unarchive_outlined,
                          color: AppColors.secondary,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _avatar(bool isDark) {
    final fallback =
        conversation.name.isNotEmpty ? conversation.name[0].toUpperCase() : 'U';
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.24 : 0.06),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
        border: Border.all(
          color: isDark
              ? Colors.white.withOpacity(0.12)
              : Colors.white.withOpacity(0.55),
          width: 1.2,
        ),
      ),
      child: ClipOval(
        child: SizedBox(
          width: 48,
          height: 48,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
            child: Container(
              color: isDark
                  ? Colors.white.withOpacity(0.05)
                  : Colors.white.withOpacity(0.4),
              child: conversation.avatar.startsWith('http')
                  ? AppNetworkImage(
                      imageUrl: conversation.avatar,
                      fit: BoxFit.cover,
                      preset: AppNetworkImagePreset.avatar,
                      errorBuilder: (_) => _fallback(fallback),
                    )
                  : _fallback(fallback),
            ),
          ),
        ),
      ),
    );
  }

  Widget _fallback(String fallback) {
    return ColoredBox(
      color: AppColors.primary.withOpacity(0.12),
      child: Center(
        child: Text(
          fallback,
          style: const TextStyle(
            color: AppColors.primary,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
