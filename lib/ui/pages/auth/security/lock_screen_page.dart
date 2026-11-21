import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:local_auth/local_auth.dart';
import 'package:clique/app/configs/colors.dart';
import 'package:clique/bloc/auth/auth_bloc.dart';
import 'package:clique/bloc/settings/settings_bloc.dart';
import 'package:clique/bloc/user/user_bloc.dart';
import 'package:clique/core/services/security/app_lock_service.dart';
import 'package:clique/ui/pages/auth/auth_design.dart';

class LockScreenPage extends StatefulWidget {
  final int? userId;
  final bool verifyOnly;

  const LockScreenPage({
    super.key,
    this.userId,
    this.verifyOnly = false,
  });

  @override
  State<LockScreenPage> createState() => _LockScreenPageState();
}

class _LockScreenPageState extends State<LockScreenPage> {
  final LocalAuthentication _localAuth = LocalAuthentication();
  final AppLockService _appLockService = AppLockService.instance;

  bool _isBiometricAvailable = false;
  bool _isBiometricEnabled = false;
  bool _isPinEnabled = false;
  String _savedPin = '';
  bool _isVerifying = false;
  bool _isLoading = true;
  String? _error;
  bool _didAutoPrompt = false;
  bool _didInit = false;
  int? _resolvedUserId;
  int _timeoutSeconds = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didInit) return;
    _didInit = true;

    _resolvedUserId = widget.userId ?? _currentUserId();
    _checkBiometricSupport();
    _loadSettings();
  }

  @override
  void dispose() {
    if (_isVerifying) {
      unawaited(_localAuth.stopAuthentication());
    }
    super.dispose();
  }

  Future<void> _checkBiometricSupport() async {
    try {
      // Use enrolled biometrics as the criterion; more reliable than canCheckBiometrics alone
      final enrolled = await _localAuth.getAvailableBiometrics();
      final isDeviceSupported = await _localAuth.isDeviceSupported();
      if (!mounted) return;
      setState(() {
        _isBiometricAvailable = isDeviceSupported && enrolled.isNotEmpty;
      });
    } catch (e) {
      debugPrint('Biometric check error: $e');
    }
  }

  Future<void> _loadSettings() async {
    try {
      final settings = await _appLockService.load(userId: _resolvedUserId);
      final savedPin =
          await _appLockService.getPin(userId: _resolvedUserId) ?? '';

      if (!mounted) return;

      setState(() {
        _isBiometricEnabled = settings.biometricEnabled;
        _isPinEnabled = settings.pinEnabled;
        _savedPin = savedPin;
        _timeoutSeconds = settings.timeoutSeconds;
        _isLoading = false;
        _error = null;
      });

      if (!_didAutoPrompt) {
        _didAutoPrompt = true;
        await _maybeAutoUnlock();
      }

      unawaited(_refreshRemoteSettings());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load app lock settings: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _maybeAutoUnlock() async {
    if (_isVerifying) return;
    if (_isBiometricEnabled && _isBiometricAvailable) {
      await _verifyBiometric();
      return;
    }
    if (widget.verifyOnly && _isPinEnabled && _savedPin.isNotEmpty) {
      await _verifyPinForUnlock();
    }
  }

  Future<void> _verifyBiometric() async {
    if (_isVerifying || !_isBiometricAvailable) return;
    setState(() {
      _isVerifying = true;
      _error = null;
    });

    try {
      final isAuthenticated = await _localAuth.authenticate(
        localizedReason: 'Authenticate to unlock Clique',
        biometricOnly: true,
        persistAcrossBackgrounding: true, // Replaces the old stickyAuth
      );
      if (isAuthenticated && mounted) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Error: ${e.toString()}');
      }
    } finally {
      if (mounted) {
        setState(() => _isVerifying = false);
      }
    }
  }

  Future<void> _verifyPinForUnlock() async {
    final success = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (context) => ModernPinVerifySheet(savedPin: _savedPin),
    );
    if (success == true && mounted) {
      Navigator.pop(context, true);
    }
  }

  Future<void> _refreshRemoteSettings() async {
    try {
      final settings = await _appLockService.load(userId: _resolvedUserId);
      final savedPin =
          await _appLockService.getPin(userId: _resolvedUserId) ?? '';

      if (!mounted) return;

      setState(() {
        _isBiometricEnabled = settings.biometricEnabled;
        _isPinEnabled = settings.pinEnabled;
        _savedPin = savedPin;
        _timeoutSeconds = settings.timeoutSeconds;
      });
    } catch (e) {
      debugPrint('App lock remote refresh skipped: $e');
    }
  }

  Future<void> _enableBiometric() async {
    if (_isVerifying) return;
    if (!_isBiometricAvailable) {
      if (mounted) {
        setState(() => _error =
            'Set up Face ID, Touch ID, or fingerprint in device settings first.');
      }
      return;
    }
    setState(() {
      _isVerifying = true;
      _error = null;
    });

    try {
      final isAuthenticated = await _localAuth.authenticate(
        localizedReason: 'Authenticate to enable biometric lock',
        biometricOnly: true,
        persistAcrossBackgrounding: true, // Replaces the old stickyAuth
      );

      if (isAuthenticated) {
        await _appLockService.save(
          biometricEnabled: true,
          pinEnabled: _isPinEnabled,
          timeoutSeconds: _timeoutSeconds,
          pin: _isPinEnabled ? _savedPin : null,
          userId: _resolvedUserId,
        );
        if (mounted) {
          setState(() {
            _isBiometricEnabled = true;
          });
        }
        _reloadSettingsSilently();
        _showSuccessSheet('Biometric lock enabled successfully');
      } else if (mounted) {
        setState(() {
          _error = 'Authentication failed';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Biometric authentication is currently unavailable.';
        });
      }
      debugPrint('Biometric enable error: $e');
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _disableBiometric() async {
    await _persistLockState(
      biometricEnabled: false,
      pinEnabled: _isPinEnabled,
      pin: _isPinEnabled ? _savedPin : null,
    );
    _showSnackBar('Biometric lock disabled');
  }

  Future<void> _enablePin() async {
    if (_savedPin.isEmpty) {
      _showModernPinSetup();
    } else {
      _showModernPinVerify();
    }
  }

  void _showModernPinSetup() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const ModernPinSetupSheet(),
    ).then((pin) {
      if (pin != null && pin is String && pin.isNotEmpty) {
        _savePin(pin);
      }
    });
  }

  void _showModernPinVerify() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ModernPinVerifySheet(savedPin: _savedPin),
    ).then((success) {
      if (success == true) {
        _showModernPinSetup();
      }
    });
  }

  Future<void> _disablePin() async {
    await _appLockService.clearPin(userId: _resolvedUserId);
    await _persistLockState(
      biometricEnabled: _isBiometricEnabled,
      pinEnabled: false,
      pin: null,
    );
    _showSnackBar('PIN lock disabled');
  }

  Future<void> _savePin(String pin) async {
    await _persistLockState(
      biometricEnabled: _isBiometricEnabled,
      pinEnabled: true,
      pin: pin,
    );
    if (!mounted) return;
    setState(() {
      _savedPin = pin;
      _isPinEnabled = true;
    });
    _showSuccessSheet('PIN enabled successfully');
  }

  Future<void> _persistLockState({
    required bool biometricEnabled,
    required bool pinEnabled,
    String? pin,
  }) async {
    await _appLockService.save(
      biometricEnabled: biometricEnabled,
      pinEnabled: pinEnabled,
      timeoutSeconds: _timeoutSeconds,
      pin: pin,
      userId: _resolvedUserId,
    );
    if (!mounted) return;
    setState(() {
      _isBiometricEnabled = biometricEnabled;
      _isPinEnabled = pinEnabled;
      if (!pinEnabled) {
        _savedPin = '';
      }
    });
    _reloadSettingsSilently();
  }

  void _reloadSettingsSilently() {
    try {
      final userId = _resolvedUserId;
      context.read<SettingsBloc>().add(
            LoadSettings(
              userId: userId,
              silent: true,
            ),
          );
    } catch (_) {}
  }

  Future<void> _changeTimeout(int seconds) async {
    if (!_isBiometricEnabled && !_isPinEnabled) return;
    await _appLockService.save(
      biometricEnabled: _isBiometricEnabled,
      pinEnabled: _isPinEnabled,
      timeoutSeconds: seconds,
      pin: _isPinEnabled ? _savedPin : null,
      userId: _resolvedUserId,
    );
    if (!mounted) return;
    setState(() => _timeoutSeconds = seconds);
    _reloadSettingsSilently();
  }

  String _timeoutLabel(int seconds) {
    if (seconds == 0) return 'Only after app restart';
    if (seconds < 60) return 'After $seconds seconds inactive';
    final minutes = seconds ~/ 60;
    return 'After $minutes ${minutes == 1 ? 'minute' : 'minutes'} inactive';
  }

  Future<void> _showTimeoutPicker() async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final palette = AuthPalette.of(context);
        final isDarkMode = palette.isDark;
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Container(
              decoration: BoxDecoration(
                color: palette.surface.withOpacity(isDarkMode ? 0.6 : 0.75),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(28)),
                border: Border.all(
                  color: isDarkMode
                      ? Colors.white.withOpacity(0.1)
                      : Colors.white.withOpacity(0.6),
                  width: 0.9,
                ),
              ),
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 12, bottom: 8),
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: palette.muted.withOpacity(0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const ListTile(
                      title: Text('Require unlock'),
                      subtitle:
                          Text('Choose how long the app can stay inactive'),
                    ),
                    for (final seconds in const [0, 15, 60, 300, 900])
                      RadioListTile<int>(
                        value: seconds,
                        groupValue: _timeoutSeconds,
                        title: Text(_timeoutLabel(seconds)),
                        onChanged: (value) => Navigator.pop(context, value),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    if (selected != null) await _changeTimeout(selected);
  }

  void _showSuccessSheet(String message) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => SuccessSheet(message: message),
    );
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.check_circle_outline,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: AppColors.card,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  int? _currentUserId() {
    final authUser = context.read<AuthBloc>().state.user;
    final authUserId = _readCurrentUserIdFromMap(authUser);
    if (authUserId != null) return authUserId;

    final currentUser = context.read<UserBloc>().state.currentUser;
    return _readCurrentUserIdFromMap(currentUser);
  }

  int? _readCurrentUserIdFromMap(Map<String, dynamic>? user) {
    if (user == null) return null;
    final raw = user['id'];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse(raw?.toString() ?? '');
  }

  String _userBadgeLabel(int? userId) {
    final value = (userId ?? 0).toString().padLeft(4, '0');
    return value.length <= 4 ? value : value.substring(value.length - 4);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final badge = _userBadgeLabel(_resolvedUserId);
    final isDarkMode = palette.isDark;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background.withOpacity(0.85),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        toolbarHeight: 68,
        leadingWidth: 58,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12, top: 15, bottom: 15),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Material(
                color: isDarkMode
                    ? Colors.white.withOpacity(0.1)
                    : Colors.white.withOpacity(0.55),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.maybePop(context),
                  child: Icon(
                    Icons.chevron_left_rounded,
                    color: palette.text,
                    size: 23,
                  ),
                ),
              ),
            ),
          ),
        ),
        titleSpacing: 10,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'App lock',
              style: TextStyle(
                color: palette.text,
                fontSize: 20,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5,
              ),
            ),
            Text(
              'Biometrics, PIN and lock timeout',
              style: TextStyle(
                color: palette.muted,
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.only(top: 24, bottom: 24),
                child: CircularProgressIndicator(),
              ),

            // Header Illustration
            Container(
              margin: const EdgeInsets.only(bottom: 22),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: palette.secondary.withOpacity(
                        palette.isDark ? 0.18 : 0.11,
                      ),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Icon(
                      Icons.security_rounded,
                      color: palette.secondary,
                      size: 40,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'App lock',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: palette.text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _resolvedUserId == null
                        ? 'Choose your preferred lock method'
                        : 'Lock profile #$badge with your preferred method',
                    style: TextStyle(
                      fontSize: 14,
                      color: palette.muted,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),

            // Biometric Section
            if (_isBiometricAvailable)
              _GlassCard(
                margin: const EdgeInsets.only(bottom: 20),
                child: InkWell(
                  onTap: _isVerifying
                      ? null
                      : () {
                          if (!_isBiometricEnabled) {
                            _enableBiometric();
                          }
                        },
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: palette.primary.withOpacity(
                                  palette.isDark ? 0.16 : 0.1,
                                ),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                Icons.fingerprint,
                                color: palette.primary,
                                size: 25,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Biometric Lock',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: palette.text,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Use fingerprint or face recognition',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: palette.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              value: _isBiometricEnabled,
                              onChanged: _isVerifying
                                  ? null
                                  : (value) {
                                      if (value) {
                                        _enableBiometric();
                                      } else {
                                        _disableBiometric();
                                      }
                                    },
                              activeColor: AppColors.primary,
                              activeTrackColor:
                                  AppColors.primary.withOpacity(0.3),
                            ),
                          ],
                        ),
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.red.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.error_outline,
                                      color: AppColors.red, size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _error!,
                                      style: const TextStyle(
                                        color: AppColors.red,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),

            // PIN Section
            _GlassCard(
              margin: const EdgeInsets.only(bottom: 28),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: palette.secondary.withOpacity(
                              palette.isDark ? 0.16 : 0.1,
                            ),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            Icons.lock_outline,
                            color: palette.secondary,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(
                            'PIN Lock',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: palette.text,
                            ),
                          ),
                        ),
                        Switch(
                          value: _isPinEnabled,
                          onChanged: (value) {
                            if (value) {
                              _enablePin();
                            } else {
                              _disablePin();
                            }
                          },
                          activeColor: AppColors.primary,
                          activeTrackColor: AppColors.primary.withOpacity(0.3),
                        ),
                      ],
                    ),
                    if (_isPinEnabled)
                      Padding(
                        padding: const EdgeInsets.only(top: 20),
                        child: OutlinedButton.icon(
                          onPressed: () => _showModernPinSetup(),
                          icon: Icon(Icons.edit, color: AppColors.primary),
                          label: const Text('Change PIN'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: BorderSide(color: AppColors.primary),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            if (_isBiometricEnabled || _isPinEnabled)
              _GlassCard(
                margin: const EdgeInsets.only(bottom: 20),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  leading: Icon(Icons.timer_outlined, color: palette.text),
                  title: Text('Inactivity lock',
                      style: TextStyle(color: palette.text)),
                  subtitle: Text(
                    _timeoutLabel(_timeoutSeconds),
                    style: TextStyle(color: palette.muted),
                  ),
                  trailing:
                      Icon(Icons.chevron_right_rounded, color: palette.muted),
                  onTap: _showTimeoutPicker,
                ),
              ),

            // Info Card
            _GlassCard(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: palette.secondary.withOpacity(
                          palette.isDark ? 0.16 : 0.1,
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.info_outline,
                        color: palette.secondary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        'App lock protects a fresh app start. Inactivity options only count time after Clique is sent to the background.',
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          color: palette.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Reusable glass card container.
class _GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? margin;

  const _GlassCard({required this.child, this.margin});

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final isDarkMode = palette.isDark;

    return Container(
      margin: margin,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            decoration: BoxDecoration(
              color: palette.surface.withOpacity(isDarkMode ? 0.55 : 0.72),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDarkMode
                    ? Colors.white.withOpacity(0.08)
                    : Colors.white.withOpacity(0.55),
                width: 0.9,
              ),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withOpacity(isDarkMode ? 0.04 : 0.14),
                  Colors.transparent,
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(isDarkMode ? 0.24 : 0.05),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

// Success Sheet (glass treatment)
class SuccessSheet extends StatelessWidget {
  final String message;

  const SuccessSheet({
    super.key,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final isDarkMode = palette.isDark;

    Future.delayed(const Duration(seconds: 2), () {
      if (context.mounted) {
        Navigator.pop(context);
      }
    });

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          height: 400,
          decoration: BoxDecoration(
            color: palette.surface.withOpacity(isDarkMode ? 0.6 : 0.75),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border.all(
              color: isDarkMode
                  ? Colors.white.withOpacity(0.1)
                  : Colors.white.withOpacity(0.6),
              width: 0.9,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TweenAnimationBuilder(
                tween: Tween<double>(begin: 0, end: 1),
                duration: const Duration(milliseconds: 500),
                builder: (context, double value, child) {
                  return Transform.scale(
                    scale: value,
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppColors.green,
                            AppColors.green.withOpacity(0.7),
                          ],
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 48,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 32),
              Text(
                'Success!',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: isDarkMode ? Colors.white : Colors.black,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                message,
                style: TextStyle(
                  fontSize: 16,
                  color: isDarkMode ? Colors.grey[400] : Colors.grey[600],
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 48),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text(
                      'Done',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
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
}

// Modern PIN Setup Sheet (glass treatment)
class ModernPinSetupSheet extends StatefulWidget {
  const ModernPinSetupSheet({super.key});

  @override
  State<ModernPinSetupSheet> createState() => _ModernPinSetupSheetState();
}

class _ModernPinSetupSheetState extends State<ModernPinSetupSheet> {
  String _pin = '';
  String _confirmPin = '';
  bool _isSettingPin = true;
  bool _isLoading = false;

  void _addDigit(String digit) {
    if (_isSettingPin) {
      if (_pin.length < 4) {
        setState(() => _pin += digit);
        if (_pin.length == 4) _moveToConfirm();
      }
    } else {
      if (_confirmPin.length < 4) {
        setState(() => _confirmPin += digit);
        if (_confirmPin.length == 4) _verifyAndClose();
      }
    }
  }

  void _removeLastDigit() {
    setState(() {
      if (_isSettingPin) {
        if (_pin.isNotEmpty) _pin = _pin.substring(0, _pin.length - 1);
      } else {
        if (_confirmPin.isNotEmpty) {
          _confirmPin = _confirmPin.substring(0, _confirmPin.length - 1);
        }
      }
    });
  }

  void _moveToConfirm() {
    setState(() => _isSettingPin = false);
  }

  void _verifyAndClose() async {
    if (_pin == _confirmPin) {
      setState(() => _isLoading = true);
      await Future.delayed(const Duration(milliseconds: 500));
      if (mounted) Navigator.pop(context, _pin);
    } else {
      _showMismatchError();
    }
  }

  void _showMismatchError() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('PINs do not match. Please try again.'),
        backgroundColor: AppColors.card,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
    setState(() {
      _pin = '';
      _confirmPin = '';
      _isSettingPin = true;
    });
  }

  Widget _buildPinDots(String pin, int length) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(length, (index) {
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 8),
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: index < pin.length ? AppColors.secondary : Colors.grey,
          ),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final isDarkMode = palette.isDark;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          height: MediaQuery.of(context).size.height * 0.9,
          decoration: BoxDecoration(
            color: palette.surface.withOpacity(isDarkMode ? 0.6 : 0.75),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border.all(
              color: isDarkMode
                  ? Colors.white.withOpacity(0.1)
                  : Colors.white.withOpacity(0.6),
              width: 0.9,
            ),
          ),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.only(top: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    Text(
                      _isSettingPin ? 'Create PIN' : 'Confirm PIN',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: isDarkMode ? Colors.white : Colors.black,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _isSettingPin
                          ? 'Enter a 4-digit PIN to secure your app'
                          : 'Re-enter your PIN to confirm',
                      style: TextStyle(
                        fontSize: 14,
                        color: isDarkMode ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 32),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildStep(1, !_isSettingPin),
                        Container(
                          width: 40,
                          height: 1,
                          color: _isSettingPin
                              ? Colors.grey
                              : AppColors.primary.withOpacity(0.5),
                          margin: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        _buildStep(2, _isSettingPin),
                      ],
                    ),
                    const SizedBox(height: 48),
                    _buildPinDots(_isSettingPin ? _pin : _confirmPin, 4),
                    const SizedBox(height: 48),
                  ],
                ),
              ),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Expanded(
                        child: GridView.count(
                          crossAxisCount: 3,
                          childAspectRatio: 1.2,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          children: [
                            for (int i = 1; i <= 9; i++)
                              _buildNumpadButton(
                                  i.toString(), () => _addDigit(i.toString())),
                            _buildNumpadButton('delete', _removeLastDigit),
                            _buildNumpadButton('0', () => _addDigit('0')),
                            _buildNumpadButton(
                              'check',
                              () {
                                if ((_isSettingPin && _pin.length == 4) ||
                                    (!_isSettingPin &&
                                        _confirmPin.length == 4)) {
                                  if (_isSettingPin) {
                                    _moveToConfirm();
                                  } else {
                                    _verifyAndClose();
                                  }
                                }
                              },
                              isEnabled: (_isSettingPin && _pin.length == 4) ||
                                  (!_isSettingPin && _confirmPin.length == 4),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed:
                            _isLoading ? null : () => Navigator.pop(context),
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            fontSize: 16,
                            color: isDarkMode
                                ? Colors.grey[400]
                                : Colors.grey[600],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep(int step, bool isCompleted) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isCompleted ? AppColors.primary : Colors.transparent,
        border: Border.all(
          color: isCompleted ? AppColors.primary : Colors.grey.withOpacity(0.3),
          width: 2,
        ),
      ),
      child: Center(
        child: isCompleted
            ? const Icon(Icons.check, color: Colors.white, size: 18)
            : Text(
                step.toString(),
                style: TextStyle(
                  color: Colors.grey.withOpacity(0.5),
                  fontWeight: FontWeight.w600,
                ),
              ),
      ),
    );
  }

  Widget _buildNumpadButton(String label, VoidCallback onTap,
      {bool isEnabled = true}) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final isDelete = label == 'delete';
    final isCheck = label == 'check';

    return Padding(
      padding: const EdgeInsets.all(8),
      child: InkWell(
        onTap: isEnabled ? onTap : null,
        borderRadius: BorderRadius.circular(60),
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isEnabled
                ? (isDelete || isCheck
                    ? AppColors.primary.withOpacity(0.1)
                    : (isDarkMode ? AppColors.darkCard : Colors.grey[100]))
                : Colors.grey.withOpacity(0.1),
          ),
          child: Center(
            child: isDelete
                ? Icon(Icons.backspace_outlined,
                    color: isEnabled ? AppColors.primary : Colors.grey,
                    size: 28)
                : isCheck
                    ? Icon(Icons.check_circle,
                        color: isEnabled ? AppColors.primary : Colors.grey,
                        size: 32)
                    : Text(
                        label,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w500,
                          color: isEnabled
                              ? (isDarkMode ? Colors.white : Colors.black)
                              : Colors.grey,
                        ),
                      ),
          ),
        ),
      ),
    );
  }
}

// Modern PIN Verify Sheet (glass treatment)
class ModernPinVerifySheet extends StatefulWidget {
  final String savedPin;

  const ModernPinVerifySheet({
    super.key,
    required this.savedPin,
  });

  @override
  State<ModernPinVerifySheet> createState() => _ModernPinVerifySheetState();
}

class _ModernPinVerifySheetState extends State<ModernPinVerifySheet> {
  String _pin = '';
  bool _isLoading = false;
  String? _error;

  void _addDigit(String digit) {
    if (_pin.length < 4) {
      setState(() {
        _pin += digit;
        _error = null;
      });
      if (_pin.length == 4) _verifyPin();
    }
  }

  void _removeLastDigit() {
    setState(() {
      if (_pin.isNotEmpty) {
        _pin = _pin.substring(0, _pin.length - 1);
        _error = null;
      }
    });
  }

  Future<void> _verifyPin() async {
    if (_pin == widget.savedPin) {
      setState(() => _isLoading = true);
      await Future.delayed(const Duration(milliseconds: 500));
      if (mounted) Navigator.pop(context, true);
    } else {
      setState(() {
        _error = 'Incorrect PIN. Please try again.';
        _pin = '';
      });
    }
  }

  Widget _buildPinDots(String pin, int length) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(length, (index) {
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 8),
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: index < pin.length
                ? AppColors.primary
                : Colors.grey.withOpacity(0.3),
          ),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final isDarkMode = palette.isDark;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          height: MediaQuery.of(context).size.height * 0.70,
          decoration: BoxDecoration(
            color: palette.surface.withOpacity(isDarkMode ? 0.6 : 0.75),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border.all(
              color: isDarkMode
                  ? Colors.white.withOpacity(0.1)
                  : Colors.white.withOpacity(0.6),
              width: 0.9,
            ),
          ),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.only(top: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 32),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    Text(
                      'Enter PIN',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: isDarkMode ? Colors.white : Colors.black,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Enter your 4-digit PIN to continue',
                      style: TextStyle(
                        fontSize: 14,
                        color: isDarkMode ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 48),
                    _buildPinDots(_pin, 4),
                    const SizedBox(height: 16),
                    if (_error != null)
                      Container(
                        margin: const EdgeInsets.only(top: 16),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.red.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    const SizedBox(height: 48),
                  ],
                ),
              ),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Expanded(
                        child: GridView.count(
                          crossAxisCount: 3,
                          childAspectRatio: 1.2,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          children: [
                            for (int i = 1; i <= 9; i++)
                              _buildNumpadButton(
                                  i.toString(), () => _addDigit(i.toString())),
                            _buildNumpadButton('delete', _removeLastDigit),
                            _buildNumpadButton('0', () => _addDigit('0')),
                            _buildNumpadButton('check', () {},
                                isEnabled: false),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed:
                            _isLoading ? null : () => Navigator.pop(context),
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            fontSize: 16,
                            color: isDarkMode
                                ? Colors.grey[400]
                                : Colors.grey[600],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNumpadButton(String label, VoidCallback onTap,
      {bool isEnabled = true}) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final isDelete = label == 'delete';
    final isCheck = label == 'check';

    return Padding(
      padding: const EdgeInsets.all(8),
      child: InkWell(
        onTap: isEnabled ? onTap : null,
        borderRadius: BorderRadius.circular(60),
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isEnabled
                ? (isDelete || isCheck
                    ? AppColors.primary.withOpacity(0.1)
                    : (isDarkMode ? AppColors.darkCard : Colors.grey[100]))
                : Colors.grey.withOpacity(0.1),
          ),
          child: Center(
            child: isDelete
                ? Icon(Icons.backspace_outlined,
                    color: isEnabled ? AppColors.primary : Colors.grey,
                    size: 28)
                : isCheck
                    ? Icon(Icons.check_circle,
                        color: isEnabled ? AppColors.primary : Colors.grey,
                        size: 32)
                    : Text(
                        label,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w500,
                          color: isEnabled
                              ? (isDarkMode ? Colors.white : Colors.black)
                              : Colors.grey,
                        ),
                      ),
          ),
        ),
      ),
    );
  }
}
