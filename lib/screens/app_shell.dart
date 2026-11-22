import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/app_theme.dart';
import '../models/app_models.dart';
import '../services/api/api_services.dart';
import '../services/api/api_dtos.dart';
import '../services/api/api_exception.dart';
import '../services/api/auth_api_service.dart';
import 'auth_screens.dart';
import 'dashboard_screens.dart';
import 'message_screens.dart';
import 'profile_screens.dart';
import 'scanner_screen.dart';
import 'vehicle_screens.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, this.authService, this.apiServices});

  final AuthApiService? authService;
  final ApiServices? apiServices;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  AppRole? _role;
  ApiUser? _currentUser;
  int _tab = 0;
  bool _showSplash = true;
  bool _sessionRestored = false;
  bool _ownsApiServices = false;
  String? _sessionNotice;
  Timer? _splashTimer;
  ApiServices? _apiServices;
  int _notificationsRefreshVersion = 0;

  @override
  void initState() {
    super.initState();
    _apiServices = widget.apiServices;
    _ownsApiServices = widget.apiServices == null;
    _splashTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _showSplash = false);
    });
    unawaited(_restoreSession());
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    if (_ownsApiServices) _apiServices?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_showSplash || !_sessionRestored) return const SplashScreen();
    if (_role == null) {
      return WelcomeScreen(
        onLogin: _openLogin,
        onRegister: _openRegistration,
        message: _sessionNotice,
      );
    }

    final role = _role!;
    final user = _currentUser!;
    final services = _ensureApiServices();
    final pages = switch (role) {
      AppRole.owner => [
          OwnerHome(
            name: user.name,
            vehiclesApi: services.vehicles,
            messagesApi: services.messages,
            onNavigate: _navigateToTab,
          ),
          VehiclesScreen(
            api: services.vehicles,
          ),
          MessagesScreen(
            ownerMode: true,
            api: services.messages,
          ),
          ProfileScreen(
            user: user,
            role: role,
            authApi: widget.authService ?? services.auth,
            notificationsApi: services.notifications,
            onNotificationsChanged: _refreshNotificationsBadge,
            onUserUpdated: _setCurrentUser,
            onLogout: _confirmLogout,
          ),
        ],
      AppRole.publicUser => [
          PublicHome(
            name: user.name,
            messagesApi: services.messages,
            onNavigate: _navigateToTab,
          ),
          ScanScreen(
            api: services.qr,
            messageApi: services.messages,
          ),
          MessagesScreen(
            ownerMode: false,
            api: services.messages,
          ),
          ProfileScreen(
            user: user,
            role: role,
            authApi: widget.authService ?? services.auth,
            notificationsApi: services.notifications,
            onNotificationsChanged: _refreshNotificationsBadge,
            onUserUpdated: _setCurrentUser,
            onLogout: _confirmLogout,
          ),
        ],
      AppRole.admin => [
          AdminHome(
            api: services.admin,
            onNavigate: _navigateToTab,
            onOpenVehicles: () => _navigateToTab(2),
            onOpenMessages: () => _push(AdminMessagesScreen(api: services.admin)),
            onOpenReports: () => _push(AdminReportsScreen(api: services.admin)),
          ),
          AdminUsersScreen(api: services.admin),
          AdminVehiclesScreen(api: services.admin),
          ProfileScreen(
            user: user,
            role: role,
            authApi: widget.authService ?? services.auth,
            notificationsApi: services.notifications,
            onNotificationsChanged: _refreshNotificationsBadge,
            onUserUpdated: _setCurrentUser,
            onLogout: _confirmLogout,
          ),
        ],
    };
    final labels = switch (role) {
      AppRole.owner => ['Home', 'Vehicles', 'Messages', 'Profile'],
      AppRole.publicUser => ['Home', 'Scan QR', 'History', 'Profile'],
      AppRole.admin => ['Overview', 'Users', 'Vehicles', 'Profile'],
    };
    final icons = switch (role) {
      AppRole.owner => [
          Icons.home_rounded,
          Icons.directions_car_rounded,
          Icons.chat_bubble_outline_rounded,
          Icons.person_outline_rounded,
        ],
      AppRole.publicUser => [
          Icons.home_rounded,
          Icons.qr_code_scanner_rounded,
          Icons.history_rounded,
          Icons.person_outline_rounded,
        ],
      AppRole.admin => [
          Icons.dashboard_rounded,
          Icons.people_alt_outlined,
          Icons.directions_car_outlined,
          Icons.person_outline_rounded,
        ],
    };

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFFDBEAFE),
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(
                Icons.directions_car_filled_rounded,
                color: AppColors.blue,
                size: 21,
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Smart Vehicle',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                Text(
                  role == AppRole.admin
                      ? 'ADMIN WORKSPACE'
                      : '${role.label.toUpperCase()} WORKSPACE',
                  style: const TextStyle(
                    fontSize: 9,
                    letterSpacing: 1.1,
                    color: AppColors.muted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          NotificationsAction(
            role: role,
            api: services.notifications,
            refreshVersion: _notificationsRefreshVersion,
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _navigateToTab,
        destinations: List.generate(
          labels.length,
          (index) => NavigationDestination(
            icon: Icon(icons[index]),
            label: labels[index],
          ),
        ),
      ),
    );
  }

  void _openLogin() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LoginScreen(
          authService: widget.authService ?? _ensureApiServices().auth,
          onAuthenticated: _authenticate,
          onRegister: _openRegistration,
        ),
      ),
    );
  }

  void _openRegistration() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RegistrationScreen(
          authService: widget.authService ?? _ensureApiServices().auth,
          onAuthenticated: _authenticate,
        ),
      ),
    );
  }

  Future<void> _restoreSession() async {
    try {
      final auth = widget.authService ?? _ensureApiServices().auth;
      if (!await auth.hasSession()) {
        if (mounted) setState(() => _sessionRestored = true);
        return;
      }
      final user = await auth.currentUser();
      if (!mounted) return;
      setState(() {
        _currentUser = user;
        _role = user.role;
        _sessionRestored = true;
        _sessionNotice = null;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _sessionRestored = true;
        _sessionNotice = error.statusCode == 401
            ? 'Your session expired. Please sign in again.'
            : error.code == 'NETWORK_ERROR'
                ? 'Could not verify your saved session. Check your connection and sign in again.'
                : error.message;
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _sessionRestored = true;
        _sessionNotice =
            'Could not access secure session storage: ${error.message ?? error.code}';
      });
    }
  }

  ApiServices _ensureApiServices() {
    return _apiServices ??= ApiServices(
      onSessionExpired: _handleExpiredSession,
    );
  }

  void _authenticate(ApiUser user) {
    setState(() {
      _currentUser = user;
      _role = user.role;
      _tab = 0;
      _sessionNotice = null;
    });
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _setCurrentUser(ApiUser user) {
    setState(() => _currentUser = user);
  }

  void _handleExpiredSession() {
    if (!mounted) return;
    setState(() {
      _currentUser = null;
      _role = null;
      _tab = 0;
      _sessionRestored = true;
      _sessionNotice = 'Your session expired. Please sign in again.';
    });
  }

  void _navigateToTab(int index) => setState(() => _tab = index);

  void _refreshNotificationsBadge() {
    setState(() => _notificationsRefreshVersion++);
  }

  void _push(Widget screen) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  Future<void> _confirmLogout() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('You will return to the welcome screen.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (shouldLogout != true || !mounted) return;
    try {
      await (widget.authService ?? _ensureApiServices().auth).signOut();
    } on PlatformException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not clear the secure session: ${error.message ?? error.code}',
          ),
        ),
      );
      return;
    }
    if (!mounted) return;
    setState(() {
      _currentUser = null;
      _role = null;
      _tab = 0;
      _sessionNotice = null;
    });
  }
}
