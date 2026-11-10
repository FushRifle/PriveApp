import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:clique/app/configs/colors.dart';
import 'package:clique/app/configs/theme.dart';
import 'package:clique/bloc/chat/chat_bloc.dart';
import 'package:clique/core/models/chat_wallpaper.dart';
import 'package:clique/core/services/chat/chat_service.dart';

class ChatSettingsPage extends StatefulWidget {
  final String userName;
  final int conversationId;
  final int userId;

  const ChatSettingsPage({
    super.key,
    required this.userName,
    required this.conversationId,
    required this.userId,
  });

  @override
  State<ChatSettingsPage> createState() => _ChatSettingsPageState();
}

class _ChatSettingsPageState extends State<ChatSettingsPage> {
  late int _conversationId;
  bool _isMuted = false;
  bool _isPinned = false;
  String _wallpaper = 'default';
  String _chatColor = 'default';
  String _notificationSound = 'default';
  String _muteDuration = '8 hours';
  final ChatService _chatService = ChatService();

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  Color get _surface => AppColors.getCardColor(_isDark);
  Color get _border => AppColors.getCardBorderColor(_isDark);
  Color get _text => AppColors.getTextColor(_isDark);
  Color get _mutedText => AppColors.getTextSecondaryColor(_isDark);

  // Color options
  final List<ColorOption> _colorOptions = [
    ColorOption(id: 'default', name: 'Default', color: AppColors.primary),
    ColorOption(id: 'blue', name: 'Blue', color: AppColors.blue),
    ColorOption(id: 'green', name: 'Green', color: AppColors.green),
    ColorOption(id: 'purple', name: 'Purple', color: AppColors.purple),
    ColorOption(id: 'pink', name: 'Pink', color: AppColors.pink),
    ColorOption(id: 'orange', name: 'Orange', color: AppColors.orange),
    ColorOption(id: 'teal', name: 'Teal', color: AppColors.teal),
    ColorOption(id: 'indigo', name: 'Indigo', color: AppColors.indigo),
  ];

  @override
  void initState() {
    super.initState();
    _conversationId = widget.conversationId;
    if (_conversationId != 0) {
      _loadSettings();
    }
  }

  void _loadSettings() {
    context
        .read<ChatBloc>()
        .add(LoadChatSettings(conversationId: _conversationId));
  }

  void _updateSettings({bool showSnackbar = false}) {
    DateTime? muteUntil;
    if (_isMuted && _muteDuration != 'Always') {
      switch (_muteDuration) {
        case '1 hour':
          muteUntil = DateTime.now().add(const Duration(hours: 1));
          break;
        case '8 hours':
          muteUntil = DateTime.now().add(const Duration(hours: 8));
          break;
        case '24 hours':
          muteUntil = DateTime.now().add(const Duration(days: 1));
          break;
        case '7 days':
          muteUntil = DateTime.now().add(const Duration(days: 7));
          break;
      }
    }

    context.read<ChatBloc>().add(UpdateChatSettings(
          conversationId: _conversationId,
          isPinned: _isPinned,
          isMuted: _isMuted,
          muteUntil: _isMuted && _muteDuration != 'Always' ? muteUntil : null,
          wallpaper: _wallpaper,
          chatColor: _chatColor,
          notificationSound: _notificationSound,
        ));

    if (showSnackbar) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: const Text('Settings updated'),
            backgroundColor: AppColors.card,
            duration: const Duration(seconds: 1)),
      );
    }
  }

  void _clearChat() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Clear conversation?'),
        content: const Text(
          'This removes the message history from this conversation on this device. This cannot be undone.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              context
                  .read<ChatBloc>()
                  .add(ClearChat(conversationId: _conversationId));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Chat cleared',
                    style: TextStyle(color: AppColors.text),
                  ),
                  backgroundColor: AppColors.card,
                ),
              );
              Navigator.pop(context);
            },
            child: const Text('Clear', style: TextStyle(color: AppColors.red)),
          ),
        ],
      ),
    );
  }

  void _blockUser() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Block ${widget.userName}?'),
        content:
            const Text('They won\'t be able to message you or see your posts.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              context.read<ChatBloc>().add(BlockUser(userId: widget.userId));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'User blocked',
                    style: TextStyle(color: AppColors.text),
                  ),
                  backgroundColor: AppColors.card,
                ),
              );
              Navigator.pop(context);
            },
            child: const Text('Block', style: TextStyle(color: AppColors.red)),
          ),
        ],
      ),
    );
  }

  bool get _isBot => widget.userName.toLowerCase() == 'Clique';

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: AppColors.transparent,
        statusBarIconBrightness: _isDark ? Brightness.light : Brightness.dark,
      ),
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.chevron_left_rounded, color: _text, size: 22),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: false,
        titleSpacing: 4,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Chat settings',
              style: AppTheme.blackTextStyle.copyWith(
                color: _text,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
            Text(
              widget.userName,
              style: AppTheme.greyTextStyle.copyWith(
                color: _mutedText,
                fontSize: 11,
              ),
            ),
          ],
        ),
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.background.withOpacity(_isDark ? 0.62 : 0.74),
                border: Border(
                  bottom: BorderSide(
                    color: _isDark
                        ? Colors.white.withOpacity(0.08)
                        : Colors.black.withOpacity(0.04),
                    width: 0.8,
                  ),
                ),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withOpacity(_isDark ? 0.04 : 0.14),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      body: BlocConsumer<ChatBloc, ChatState>(
        listenWhen: (previous, current) =>
            previous.chatSettings != current.chatSettings,
        listener: (context, state) {
          final settings = state.chatSettings;
          if (settings != null &&
              (_isPinned != settings.isPinned ||
                  _isMuted != settings.isMuted ||
                  _wallpaper != settings.wallpaper ||
                  _chatColor != settings.chatColor ||
                  _notificationSound != settings.notificationSound)) {
            setState(() {
              _isPinned = settings.isPinned;
              _isMuted = settings.isMuted;
              _wallpaper = settings.wallpaper;
              _chatColor = settings.chatColor;
              _notificationSound = settings.notificationSound;
            });
          }
        },
        buildWhen: (previous, current) =>
            previous.settingsStatus != current.settingsStatus ||
            previous.chatSettings != current.chatSettings,
        builder: (context, state) {
          return SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionTitle('Chat Customization'),
                  const SizedBox(height: 8),
                  _buildSettingsCard([
                    _buildWallpaperTile(),
                    _buildDivider(),
                    _buildColorTile(),
                    if (!_isBot) ...[
                      _buildDivider(),
                      _buildSoundTile(),
                    ],
                  ]),
                  const SizedBox(height: 18),
                  _buildSectionTitle('Notifications'),
                  const SizedBox(height: 8),
                  _buildSettingsCard([
                    _buildMuteSwitch(),
                    if (_isMuted) ...[
                      _buildDivider(),
                      _buildMuteDurationTile(),
                    ],
                  ]),
                  const SizedBox(height: 18),
                  _buildSectionTitle('Chat Actions'),
                  const SizedBox(height: 8),
                  _buildSettingsCard([
                    _buildPinSwitch(),
                    _buildDivider(),
                    _buildArchiveTile(),
                    _buildDivider(),
                    _buildSearchTile(),
                  ]),
                  if (!_isBot) ...[
                    const SizedBox(height: 18),
                    _buildSectionTitle('Danger Zone'),
                    const SizedBox(height: 8),
                    _buildSettingsCard([
                      _buildClearChatTile(),
                      _buildDivider(),
                      _buildBlockTile(),
                    ]),
                  ],
                  const SizedBox(height: 32),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildWallpaperTile() {
    final currentWallpaper = ChatWallpapers.byId(_wallpaper);

    return ListTile(
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: AppColors.secondary.withOpacity(0.14),
          border: Border.all(color: _border),
          image: currentWallpaper.asset != null
              ? DecorationImage(
                  image: AssetImage(currentWallpaper.asset!), fit: BoxFit.cover)
              : null,
        ),
        child: currentWallpaper.asset == null
            ? const Icon(Icons.wallpaper_rounded,
                color: AppColors.secondary, size: 18)
            : null,
      ),
      title: Text('Wallpaper',
          style: AppTheme.blackTextStyle
              .copyWith(fontWeight: FontWeight.w600, fontSize: 13)),
      subtitle: Text(currentWallpaper.name,
          style: AppTheme.greyTextStyle.copyWith(fontSize: 12)),
      trailing: Icon(Icons.chevron_right, color: AppColors.primary, size: 20),
      onTap: () => _showWallpaperPicker(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      minTileHeight: 58,
    );
  }

  Widget _buildColorTile() {
    final currentColor = _colorOptions.firstWhere((c) => c.id == _chatColor,
        orElse: () => _colorOptions.first);

    return ListTile(
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: currentColor.color,
          border: Border.all(color: _border),
        ),
        child: _chatColor == 'default'
            ? const Icon(Icons.palette_outlined,
                color: AppColors.white, size: 18)
            : null,
      ),
      title: Text('Chat Color',
          style: AppTheme.blackTextStyle
              .copyWith(fontWeight: FontWeight.w600, fontSize: 13)),
      subtitle: Text(_capitalize(_chatColor),
          style: AppTheme.greyTextStyle.copyWith(fontSize: 12)),
      trailing: Icon(Icons.chevron_right, color: AppColors.primary, size: 20),
      onTap: () => _showColorPicker(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      minTileHeight: 58,
    );
  }

  Widget _buildSoundTile() {
    return ListTile(
      leading: _settingIcon(Icons.notifications_none_rounded),
      title: Text('Notification Sound',
          style: AppTheme.blackTextStyle
              .copyWith(fontWeight: FontWeight.w600, fontSize: 13)),
      subtitle: Text(_capitalize(_notificationSound),
          style: AppTheme.greyTextStyle.copyWith(fontSize: 12)),
      trailing: Icon(Icons.chevron_right, color: AppColors.primary, size: 20),
      onTap: () => _showSoundPicker(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      minTileHeight: 58,
    );
  }

  Widget _buildMuteSwitch() {
    return SwitchListTile(
      secondary: _settingIcon(Icons.notifications_off_outlined),
      title: Text('Mute Notifications',
          style: AppTheme.blackTextStyle
              .copyWith(fontWeight: FontWeight.w600, fontSize: 13)),
      subtitle: Text(_isMuted ? 'Muted for $_muteDuration' : 'Unmuted',
          style: AppTheme.greyTextStyle.copyWith(fontSize: 12)),
      value: _isMuted,
      onChanged: (value) {
        setState(() => _isMuted = value);
        _updateSettings();
      },
      activeColor: AppColors.primary,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
    );
  }

  Widget _buildMuteDurationTile() {
    return ListTile(
      leading: _settingIcon(Icons.timer_outlined),
      title: Text('Mute Duration',
          style: AppTheme.blackTextStyle
              .copyWith(fontWeight: FontWeight.w600, fontSize: 13)),
      subtitle: Text(_muteDuration,
          style: AppTheme.greyTextStyle.copyWith(fontSize: 12)),
      trailing: Icon(Icons.chevron_right, color: _mutedText, size: 20),
      onTap: () => _showMuteDurationPicker(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      minTileHeight: 58,
    );
  }

  Widget _buildPinSwitch() {
    return SwitchListTile(
      secondary: _settingIcon(Icons.push_pin_outlined),
      title: Text('Pin Chat',
          style: AppTheme.blackTextStyle
              .copyWith(fontWeight: FontWeight.w600, fontSize: 13)),
      subtitle: Text(_isPinned ? 'Pinned to top' : 'Not pinned',
          style: AppTheme.greyTextStyle.copyWith(fontSize: 12)),
      value: _isPinned,
      onChanged: (value) {
        setState(() => _isPinned = value);
        _updateSettings();
      },
      activeColor: AppColors.primary,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
    );
  }

  Widget _buildArchiveTile() {
    return ListTile(
      leading: _settingIcon(Icons.archive_outlined),
      title: Text('Archive Chat',
          style: AppTheme.blackTextStyle
              .copyWith(fontWeight: FontWeight.w600, fontSize: 13)),
      subtitle: Text('Move chat to archive',
          style: AppTheme.greyTextStyle.copyWith(fontSize: 12)),
      trailing: Icon(Icons.chevron_right, color: AppColors.primary, size: 20),
      onTap: () async {
        await _chatService.archiveConversation(widget.conversationId);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Chat archived',
              style: TextStyle(color: AppColors.text),
            ),
            backgroundColor: AppColors.card,
          ),
        );
        Navigator.pop(context);
      },
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      minTileHeight: 58,
    );
  }

  Widget _buildSearchTile() {
    return ListTile(
      leading: _settingIcon(Icons.manage_search_rounded),
      title: Text('Search in Conversation',
          style: AppTheme.blackTextStyle
              .copyWith(fontWeight: FontWeight.w600, fontSize: 13)),
      subtitle: Text('Find messages in this chat',
          style: AppTheme.greyTextStyle.copyWith(fontSize: 12)),
      trailing: Icon(Icons.chevron_right, color: AppColors.primary, size: 20),
      onTap: () {
        HapticFeedback.lightImpact();
        showSearch<MessageModel?>(
          context: context,
          delegate: _MessageSearchDelegate(
            context.read<ChatBloc>().state.messages,
          ),
        );
      },
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      minTileHeight: 58,
    );
  }

  Widget _buildClearChatTile() {
    return ListTile(
      leading: _settingIcon(Icons.delete_outline_rounded, color: AppColors.red),
      title: Text('Clear conversation',
          style: AppTheme.blackTextStyle.copyWith(
              fontWeight: FontWeight.w500,
              fontSize: 13,
              color: AppColors.text)),
      subtitle: Text('Remove this conversation history',
          style: AppTheme.greyTextStyle.copyWith(fontSize: 12)),
      onTap: _clearChat,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      minTileHeight: 58,
    );
  }

  Widget _buildBlockTile() {
    return ListTile(
      leading: _settingIcon(Icons.block_rounded, color: AppColors.red),
      title: Text('Block ${widget.userName}',
          style: AppTheme.blackTextStyle.copyWith(
              fontWeight: FontWeight.w500,
              fontSize: 13,
              color: AppColors.text)),
      subtitle: Text('Block this user',
          style: AppTheme.greyTextStyle.copyWith(fontSize: 12)),
      onTap: _blockUser,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      minTileHeight: 58,
    );
  }

  String _capitalize(String str) {
    if (str.isEmpty) return str;
    return str[0].toUpperCase() + str.substring(1);
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: AppTheme.blackTextStyle.copyWith(
          fontWeight: FontWeight.w600,
          fontSize: 12,
          color: _mutedText,
          letterSpacing: 0,
        ),
      ),
    );
  }

  Widget _buildSettingsCard(List<Widget> children) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          decoration: BoxDecoration(
            color: _surface.withOpacity(_isDark ? 0.55 : 0.72),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _isDark
                  ? Colors.white.withOpacity(0.1)
                  : Colors.white.withOpacity(0.55),
              width: 0.9,
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withOpacity(_isDark ? 0.04 : 0.14),
                Colors.transparent,
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(_isDark ? 0.24 : 0.06),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(children: children),
        ),
      ),
    );
  }

  Widget _buildDivider() => Divider(
      height: 1, indent: 58, color: AppColors.divider.withOpacity(0.55));

  Widget _settingIcon(IconData icon, {Color color = AppColors.secondary}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _isDark
                  ? Colors.white.withOpacity(0.08)
                  : Colors.white.withOpacity(0.45),
              width: 0.8,
            ),
          ),
          child: Icon(icon, color: color, size: 18),
        ),
      ),
    );
  }

  /// Reusable glass sheet wrapper.
  Widget _glassSheet({
    required Widget child,
    double radius = 24,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          decoration: BoxDecoration(
            color: _surface.withOpacity(_isDark ? 0.55 : 0.72),
            borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
            border: Border.all(
              color: _isDark
                  ? Colors.white.withOpacity(0.1)
                  : Colors.white.withOpacity(0.55),
              width: 0.9,
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withOpacity(_isDark ? 0.05 : 0.18),
                Colors.transparent,
              ],
            ),
          ),
          child: child,
        ),
      ),
    );
  }

  void _showWallpaperPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.35),
      builder: (context) => StatefulBuilder(
        builder: (context, setStateModal) => DefaultTabController(
          length: ChatWallpapers.categories.length,
          child: _glassSheet(
            radius: 20,
            child: SizedBox(
              height: MediaQuery.of(context).size.height * 0.8,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                            color: AppColors.greyColor.withOpacity(0.3),
                            borderRadius: BorderRadius.circular(2))),
                    Text('Choose Wallpaper',
                        style: AppTheme.blackTextStyle.copyWith(
                            fontWeight: FontWeight.bold, fontSize: 18)),
                    const SizedBox(height: 16),
                    TabBar(
                      isScrollable: true,
                      labelColor: AppColors.primary,
                      unselectedLabelColor: _mutedText,
                      indicatorColor: AppColors.primary,
                      tabs: ChatWallpapers.categories.keys
                          .map((category) => Tab(text: category))
                          .toList(),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: TabBarView(
                        children:
                            ChatWallpapers.categories.values.map((wallpapers) {
                          return GridView.builder(
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              childAspectRatio: 1.2,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                            ),
                            itemCount: wallpapers.length,
                            itemBuilder: (context, index) {
                              final wallpaper = wallpapers[index];
                              final isSelected = _wallpaper == wallpaper.id;
                              return _WallpaperOptionCard(
                                wallpaper: wallpaper,
                                isSelected: isSelected,
                                onTap: () async {
                                  final asset = wallpaper.asset;
                                  if (asset != null) {
                                    await precacheImage(
                                        AssetImage(asset), context);
                                    if (!mounted || !context.mounted) return;
                                  }
                                  setState(() => _wallpaper = wallpaper.id);
                                  _updateSettings(showSnackbar: true);
                                  Navigator.pop(context);
                                },
                              );
                            },
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showColorPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.35),
      builder: (context) => _glassSheet(
        radius: 20,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                      color: AppColors.greyColor.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(2))),
              Text('Choose Chat Color',
                  style: AppTheme.blackTextStyle
                      .copyWith(fontWeight: FontWeight.bold, fontSize: 18)),
              const SizedBox(height: 16),
              Wrap(
                spacing: 16,
                runSpacing: 16,
                children: _colorOptions
                    .map((color) => GestureDetector(
                          onTap: () {
                            setState(() => _chatColor = color.id);
                            _updateSettings(showSnackbar: true);
                            Navigator.pop(context);
                          },
                          child: Column(
                            children: [
                              Container(
                                width: 60,
                                height: 60,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: color.color,
                                  border: Border.all(
                                    color: _isDark
                                        ? Colors.white.withOpacity(0.15)
                                        : Colors.white.withOpacity(0.6),
                                    width: 1.2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black
                                          .withOpacity(_isDark ? 0.28 : 0.08),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: _chatColor == color.id
                                    ? const Center(
                                        child: Icon(Icons.check,
                                            color: AppColors.white, size: 30))
                                    : null,
                              ),
                              const SizedBox(height: 8),
                              Text(color.name,
                                  style: AppTheme.greyTextStyle
                                      .copyWith(fontSize: 12)),
                            ],
                          ),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  void _showSoundPicker() {
    final sounds = ['default', 'classic', 'gentle', 'pop', 'ping'];
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.35),
      builder: (context) => _glassSheet(
        radius: 20,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(top: 12),
                  decoration: BoxDecoration(
                      color: AppColors.greyColor.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 16),
              Text('Choose Notification Sound',
                  style: AppTheme.blackTextStyle
                      .copyWith(fontWeight: FontWeight.bold, fontSize: 18)),
              const SizedBox(height: 16),
              ...sounds.map((sound) => ListTile(
                    title: Text(_capitalize(sound),
                        style: AppTheme.blackTextStyle.copyWith(fontSize: 16)),
                    trailing: _notificationSound == sound
                        ? Icon(Icons.check_circle, color: _text)
                        : null,
                    onTap: () {
                      setState(() => _notificationSound = sound);
                      _updateSettings(showSnackbar: true);
                      Navigator.pop(context);
                    },
                  )),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  void _showMuteDurationPicker() {
    final durations = ['1 hour', '8 hours', '24 hours', '7 days', 'Always'];
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.35),
      builder: (context) => _glassSheet(
        radius: 20,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(top: 12),
                  decoration: BoxDecoration(
                      color: AppColors.greyColor.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 16),
              Text('Mute notifications',
                  style: AppTheme.blackTextStyle
                      .copyWith(fontWeight: FontWeight.bold, fontSize: 18)),
              const SizedBox(height: 16),
              ...durations.map((duration) => ListTile(
                    title: Text(duration,
                        style: AppTheme.blackTextStyle.copyWith(fontSize: 16)),
                    trailing: _muteDuration == duration
                        ? const Icon(Icons.check_circle,
                            color: AppColors.primary)
                        : null,
                    onTap: () {
                      setState(() => _muteDuration = duration);
                      _updateSettings();
                      Navigator.pop(context);
                    },
                  )),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _WallpaperOptionCard extends StatelessWidget {
  final ChatWallpaper wallpaper;
  final bool isSelected;
  final VoidCallback onTap;

  const _WallpaperOptionCard({
    required this.wallpaper,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppColors.primary : Colors.transparent,
            width: 3,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(isDark ? 0.24 : 0.1),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _preview(),
              if (wallpaper.isImage)
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppColors.transparent,
                        AppColors.black.withOpacity(0.12),
                        AppColors.black.withOpacity(0.48),
                      ],
                    ),
                  ),
                ),
              if (isSelected)
                Container(
                  color: AppColors.card.withOpacity(0.2),
                  child: const Center(
                    child: Icon(
                      Icons.check_circle,
                      color: AppColors.white,
                      size: 32,
                    ),
                  ),
                ),
              Positioned(
                bottom: 8,
                left: 8,
                right: 8,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.black.withOpacity(0.55),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.15),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        wallpaper.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _preview() {
    if (wallpaper.asset != null) {
      return Image.asset(
        wallpaper.asset!,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
      );
    }

    if (wallpaper.color != null) {
      return ColoredBox(color: wallpaper.color!);
    }

    return Container(
      color: AppColors.primary.withOpacity(0.08),
      child: const Center(
        child: Icon(
          Icons.wallpaper,
          size: 40,
          color: AppColors.primary,
        ),
      ),
    );
  }
}

class ColorOption {
  final String id;
  final String name;
  final Color color;

  ColorOption({required this.id, required this.name, required this.color});
}

class _MessageSearchDelegate extends SearchDelegate<MessageModel?> {
  final List<MessageModel> messages;

  _MessageSearchDelegate(this.messages);

  @override
  String get searchFieldLabel => 'Search messages';

  @override
  List<Widget> buildActions(BuildContext context) => [
        if (query.isNotEmpty)
          IconButton(
            icon: const Icon(Icons.clear_rounded),
            onPressed: () => query = '',
          ),
      ];

  @override
  Widget buildLeading(BuildContext context) => IconButton(
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: () => close(context, null),
      );

  @override
  Widget buildResults(BuildContext context) => _buildMatches(context);

  @override
  Widget buildSuggestions(BuildContext context) => _buildMatches(context);

  Widget _buildMatches(BuildContext context) {
    final needle = query.trim().toLowerCase();
    final matches = needle.isEmpty
        ? const <MessageModel>[]
        : messages
            .where((message) => message.message.toLowerCase().contains(needle))
            .toList();

    if (needle.isEmpty) {
      return const Center(child: Text('Type to find a message'));
    }
    if (matches.isEmpty) {
      return const Center(child: Text('No matching messages'));
    }
    return ListView.separated(
      itemCount: matches.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final message = matches[index];
        return ListTile(
          leading: Icon(message.isOwn ? Icons.north_east : Icons.south_west),
          title: Text(
            message.message,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(message.isOwn ? 'You' : 'Received'),
          onTap: () => close(context, message),
        );
      },
    );
  }
}
