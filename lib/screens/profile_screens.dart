import 'package:flutter/material.dart';

import '../constants/app_theme.dart';
import '../models/app_models.dart';
import '../services/api/api_dtos.dart';
import '../services/api/api_exception.dart';
import '../services/api/auth_api_service.dart';
import '../services/api/notification_api_service.dart';
import '../widgets/app_widgets.dart';

class NotificationsAction extends StatefulWidget {
  const NotificationsAction({
    super.key,
    required this.role,
    required this.api,
    required this.refreshVersion,
  });

  final AppRole role;
  final NotificationApiService api;
  final int refreshVersion;

  @override
  State<NotificationsAction> createState() => _NotificationsActionState();
}

class _NotificationsActionState extends State<NotificationsAction> {
  late Future<List<ApiNotification>> _notifications;

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  @override
  void didUpdateWidget(covariant NotificationsAction oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshVersion != widget.refreshVersion) {
      _loadNotifications();
    }
  }

  void _loadNotifications() {
    _notifications = widget.api.listNotifications();
  }

  Future<void> _openNotifications() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => NotificationsScreen(
          role: widget.role,
          api: widget.api,
        ),
      ),
    );
    if (mounted) setState(_loadNotifications);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<ApiNotification>>(
        future: _notifications,
        builder: (context, snapshot) {
          final unreadCount = snapshot.data
                  ?.where((notification) => !notification.isRead)
                  .length ??
              0;
          return IconButton(
            tooltip: 'Notifications',
            onPressed: _openNotifications,
            icon: Badge(
              isLabelVisible: unreadCount > 0,
              label: Text('$unreadCount'),
              child: const Icon(Icons.notifications_none_rounded),
            ),
          );
        },
      );
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.role,
    required this.api,
  });

  final AppRole role;
  final NotificationApiService api;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<List<ApiNotification>> _notifications;
  final Set<String> _markingReadIds = {};
  bool _isMarkingAllRead = false;

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  void _loadNotifications() {
    _notifications = widget.api.listNotifications();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Notifications'),
          actions: [
            IconButton(
              tooltip: 'Refresh notifications',
              onPressed:
                  _isMarkingAllRead ? null : () => setState(_loadNotifications),
              icon: const Icon(Icons.refresh_rounded),
            ),
            TextButton(
              onPressed: _isMarkingAllRead ? null : _markAllRead,
              child: _isMarkingAllRead
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Mark all read'),
            ),
          ],
        ),
        body: FutureBuilder<List<ApiNotification>>(
          future: _notifications,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const PageBody(
                children: [
                  Center(
                    child: Padding(
                      padding: EdgeInsets.all(28),
                      child: CircularProgressIndicator(),
                    ),
                  ),
                ],
              );
            }
            if (snapshot.hasError) {
              return PageBody(
                children: [
                  EmptyState(
                    title: 'Could not load notifications',
                    message: _errorMessage(snapshot.error!),
                    icon: Icons.error_outline_rounded,
                  ),
                  TextButton.icon(
                    onPressed: () => setState(_loadNotifications),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Try again'),
                  ),
                ],
              );
            }
            final notifications = snapshot.data ?? const <ApiNotification>[];
            final unreadCount = notifications
                .where((notification) => !notification.isRead)
                .length;
            if (notifications.isEmpty) {
              return const PageBody(
                children: [
                  EmptyState(
                    title: 'You are all caught up',
                    message: 'New notifications will appear here.',
                    icon: Icons.notifications_none_rounded,
                  ),
                ],
              );
            }
            return PageBody(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: Text('$unreadCount unread'),
                ),
                const SizedBox(height: 8),
                ...notifications.map(_notificationCard),
              ],
            );
          },
        ),
      );

  Widget _notificationCard(ApiNotification notification) => Card(
        child: ListTile(
          onTap:
              notification.isRead || _markingReadIds.contains(notification.id)
                  ? null
                  : () => _markRead(notification),
          leading: CircleAvatar(
            backgroundColor: notification.isRead
                ? const Color(0xFFF1F5F9)
                : const Color(0xFFEFF6FF),
            child: Icon(
              notification.isRead
                  ? Icons.notifications_none_rounded
                  : Icons.notifications_active_outlined,
              color: notification.isRead ? AppColors.muted : AppColors.blue,
            ),
          ),
          title: Text(
            notification.title,
            style: TextStyle(
              fontWeight:
                  notification.isRead ? FontWeight.w600 : FontWeight.w800,
            ),
          ),
          subtitle: Text(notification.body),
          trailing: _markingReadIds.contains(notification.id)
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  notification.toAppNotification().timeLabel,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 10,
                  ),
                ),
        ),
      );

  Future<void> _markRead(ApiNotification notification) async {
    if (notification.isRead || _markingReadIds.contains(notification.id)) {
      return;
    }
    setState(() => _markingReadIds.add(notification.id));
    try {
      await widget.api.markRead(notification.id);
      if (!mounted) return;
      setState(_loadNotifications);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Notification marked as read.')),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } finally {
      if (mounted) setState(() => _markingReadIds.remove(notification.id));
    }
  }

  Future<void> _markAllRead() async {
    if (_isMarkingAllRead) return;
    setState(() => _isMarkingAllRead = true);
    try {
      await widget.api.markAllRead();
      if (!mounted) return;
      setState(_loadNotifications);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('All notifications marked as read.')),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } finally {
      if (mounted) setState(() => _isMarkingAllRead = false);
    }
  }

  String _errorMessage(Object error) =>
      error is ApiException ? error.message : error.toString();
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.user,
    required this.role,
    required this.authApi,
    required this.notificationsApi,
    required this.onNotificationsChanged,
    required this.onUserUpdated,
    required this.onLogout,
  });

  final ApiUser user;
  final AppRole role;
  final AuthApiService authApi;
  final NotificationApiService notificationsApi;
  final VoidCallback onNotificationsChanged;
  final ValueChanged<ApiUser> onUserUpdated;
  final VoidCallback onLogout;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late ApiUser _user;

  @override
  void initState() {
    super.initState();
    _user = widget.user;
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user != widget.user) _user = widget.user;
  }

  @override
  Widget build(BuildContext context) => PageBody(
        children: [
          const SizedBox(height: 8),
          Center(
            child: Container(
              width: 82,
              height: 82,
              decoration: const BoxDecoration(
                color: Color(0xFFDBEAFE),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.person_rounded,
                color: AppColors.blue,
                size: 42,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _user.name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w900,
              color: AppColors.navy,
            ),
          ),
          Text(
            _user.email,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 4),
          Text(
            widget.role.label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.blue,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 22),
          ActionTile(
            icon: Icons.person_outline_rounded,
            title: 'Edit profile',
            subtitle: 'Update your name, email, and phone number',
            onTap: _editProfile,
          ),
          ActionTile(
            icon: Icons.notifications_none_rounded,
            title: 'Notifications',
            subtitle: 'View message and account alerts',
            onTap: () async {
              await Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => NotificationsScreen(
                    role: widget.role,
                    api: widget.notificationsApi,
                  ),
                ),
              );
              widget.onNotificationsChanged();
            },
          ),
          ActionTile(
            icon: Icons.settings_outlined,
            title: 'Settings',
            subtitle: 'Privacy, display, and app preferences',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SettingsScreen(),
              ),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: widget.onLogout,
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sign out'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              foregroundColor: AppColors.red,
            ),
          ),
        ],
      );

  Future<void> _editProfile() async {
    final updated = await Navigator.of(context).push<ApiUser>(
      MaterialPageRoute<ApiUser>(
        builder: (_) => EditProfileScreen(
          user: _user,
          api: widget.authApi,
        ),
      ),
    );
    if (!mounted || updated == null) return;
    setState(() => _user = updated);
    widget.onUserUpdated(updated);
  }
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    super.key,
    required this.user,
    required this.api,
  });

  final ApiUser user;
  final AuthApiService api;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _phoneController;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.user.name);
    _emailController = TextEditingController(text: widget.user.email);
    _phoneController = TextEditingController(text: widget.user.phone ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Edit profile')),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (value) => (value == null || value.trim().length < 2)
                    ? 'Enter a valid name'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email address',
                  prefixIcon: Icon(Icons.mail_outline),
                ),
                validator: (value) {
                  final email = value?.trim() ?? '';
                  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
                      ? null
                      : 'Enter a valid email address';
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone number (optional)',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                validator: (value) {
                  final phone = value?.trim() ?? '';
                  if (phone.isEmpty ||
                      RegExp(r'^\+?[0-9][0-9 ()-]{5,28}$').hasMatch(phone)) {
                    return null;
                  }
                  return 'Enter a valid phone number';
                },
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _isSaving ? null : _save,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save profile'),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                InfoBanner(text: _errorMessage!, warning: true),
              ],
            ],
          ),
        ),
      );

  Future<void> _save() async {
    if (_isSaving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });
    try {
      final updated = await widget.api.updateProfile(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        phone: _phoneController.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(updated);
    } on ApiException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _messageAlerts = true;
  bool _sound = false;
  bool _biometrics = false;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            const SectionTitle(title: 'Notifications'),
            Card(
              child: SwitchListTile(
                value: _messageAlerts,
                onChanged: (value) => setState(() => _messageAlerts = value),
                title: const Text('Message alerts'),
                subtitle: const Text('Local preference preview only'),
                secondary: const Icon(Icons.notifications_outlined),
              ),
            ),
            Card(
              child: SwitchListTile(
                value: _sound,
                onChanged: (value) => setState(() => _sound = value),
                title: const Text('Notification sound'),
                subtitle:
                    const Text('Push notification service is not connected'),
                secondary: const Icon(Icons.volume_up_outlined),
              ),
            ),
            const SizedBox(height: 14),
            const SectionTitle(title: 'Privacy'),
            ServiceBuilder(
              builder: (context, service) => Card(
                child: SwitchListTile(
                  value: service.locationSharingEnabled,
                  onChanged: service.setLocationSharing,
                  title: const Text('Live location sharing'),
                  subtitle: const Text('No GPS data is collected by this demo'),
                  secondary: const Icon(Icons.location_on_outlined),
                ),
              ),
            ),
            Card(
              child: SwitchListTile(
                value: _biometrics,
                onChanged: (value) => setState(() => _biometrics = value),
                title: const Text('Biometric unlock'),
                subtitle: const Text(
                    'Concept preference; authentication not connected'),
                secondary: const Icon(Icons.fingerprint_rounded),
              ),
            ),
            const SizedBox(height: 14),
            const InfoBanner(
              text:
                  'Settings are local UI preferences only. Authentication, push alerts, and GPS are not configured.',
            ),
          ],
        ),
      );
}
