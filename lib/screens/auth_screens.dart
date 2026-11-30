import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/app_theme.dart';
import '../models/app_models.dart';
import '../services/api/api_dtos.dart';
import '../services/api/api_exception.dart';
import '../services/api/auth_api_service.dart';
import '../widgets/app_widgets.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _BrandMark(size: 76),
              SizedBox(height: 18),
              Text(
                'Smart Vehicle',
                style: TextStyle(
                  color: AppColors.navy,
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
              SizedBox(height: 18),
              SizedBox(width: 120, child: LinearProgressIndicator()),
            ],
          ),
        ),
      );
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({
    super.key,
    required this.onLogin,
    required this.onRegister,
    this.message,
  });

  final VoidCallback onLogin;
  final VoidCallback onRegister;
  final String? message;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 24),
                    const Center(child: _BrandMark(size: 82)),
                    const SizedBox(height: 24),
                    const Text(
                      'Smart Vehicle',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.navy,
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'A safer way to reach vehicle owners',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted),
                    ),
                    const SizedBox(height: 30),
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.qr_code_2_rounded,
                              color: AppColors.blue, size: 30),
                          SizedBox(height: 12),
                          Text(
                            'A simple message can make the road safer.',
                            style: TextStyle(
                              color: AppColors.navy,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Contact a vehicle owner privately using the QR displayed on their vehicle.',
                            style:
                                TextStyle(color: AppColors.muted, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                    if (message != null) ...[
                      const SizedBox(height: 16),
                      InfoBanner(text: message!, warning: true),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: onLogin,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      child: const Text('Sign in'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: onRegister,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      child: const Text('Create an account'),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Sign in or create an account to access your workspace.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.authService,
    required this.onAuthenticated,
    required this.onRegister,
  });

  final AuthApiService authService;
  final ValueChanged<ApiUser> onAuthenticated;
  final VoidCallback onRegister;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _AuthLayout(
        title: 'Welcome back',
        subtitle: 'Sign in to continue to your account.',
        children: [
          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Email address',
                    prefixIcon: Icon(Icons.mail_outline),
                  ),
                  validator: _emailValidator,
                ),
                const SizedBox(height: 13),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  validator: (value) => (value == null || value.length < 8)
                      ? 'Enter a password with at least 8 characters'
                      : null,
                  onFieldSubmitted: (_) => _login(),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ForgotPasswordScreen(),
                      ),
                    ),
                    child: const Text('Forgot password?'),
                  ),
                ),
                const SizedBox(height: 6),
                FilledButton(
                  onPressed: _isLoading ? null : _login,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Continue'),
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _errorMessage!,
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: TextButton(
              onPressed: widget.onRegister,
              child: const Text('New here? Create an account'),
            ),
          ),
          const InfoBanner(
            text: 'Sign in with your account to continue to its dashboard.',
          ),
        ],
      );

  Future<void> _login() async {
    if (_isLoading || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final user = await widget.authService.login(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      if (mounted) widget.onAuthenticated(user);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = switch (error.statusCode) {
          401 => 'Email or password is incorrect.',
          _ => switch (error.code) {
              'NETWORK_ERROR' =>
                'Could not connect to the server. Check your connection and try again.',
              'REQUEST_TIMEOUT' =>
                'The server took too long to respond. Please try again.',
              _ => error.message,
            },
        };
      });
    } on PlatformException {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Could not securely save your session. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }
}

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({
    super.key,
    required this.authService,
    required this.onAuthenticated,
  });

  final AuthApiService authService;
  final ValueChanged<ApiUser> onAuthenticated;

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  AppRole _role = AppRole.owner;
  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _AuthLayout(
        title: 'Create your account',
        subtitle: 'Create an account to continue to your dashboard.',
        children: [
          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Full name',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (value) =>
                      (value == null || value.trim().length < 2)
                          ? 'Enter your full name'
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
                  validator: _emailValidator,
                ),
                if (_role == AppRole.owner) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Phone number (optional)',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                    validator: _phoneValidator,
                  ),
                ],
                const SizedBox(height: 12),
                DropdownButtonFormField<AppRole>(
                  initialValue: _role,
                  decoration: const InputDecoration(
                    labelText: 'Account role',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  items: AppRole.values
                      .where((role) => role != AppRole.admin)
                      .map(
                        (role) => DropdownMenuItem(
                          value: role,
                          child: Text(role.label),
                        ),
                      )
                      .toList(),
                  onChanged: (role) {
                    if (role != null) setState(() => _role = role);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  validator: (value) => (value == null || value.length < 10)
                      ? 'Use at least 10 characters'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _confirmController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Confirm password',
                    prefixIcon: Icon(Icons.lock_reset_outlined),
                  ),
                  validator: (value) => value != _passwordController.text
                      ? 'Passwords do not match'
                      : null,
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _isLoading ? null : _register,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Create account'),
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _errorMessage!,
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          const InfoBanner(
            text:
                'Your account is created by the API. Email delivery and OTP verification are not available.',
          ),
        ],
      );

  Future<void> _register() async {
    if (_isLoading || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final user = await widget.authService.register(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        password: _passwordController.text,
        role: _role,
        phone: _role == AppRole.owner && _phoneController.text.trim().isNotEmpty
            ? _phoneController.text.trim()
            : null,
      );
      if (mounted) widget.onAuthenticated(user);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = _registrationErrorMessage(error));
    } on PlatformException {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Could not securely save your session. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _registrationErrorMessage(ApiException error) {
    if (error.statusCode == 409) {
      return 'An account with this email already exists. Try signing in instead.';
    }
    if (error.code == 'NETWORK_ERROR') {
      return 'Could not connect to the server. Check your connection and try again.';
    }
    if (error.code == 'REQUEST_TIMEOUT') {
      return 'The server took too long to respond. Please try again.';
    }
    if (error.statusCode != null && error.statusCode! >= 500) {
      return 'Registration could not be completed right now. Please try again later.';
    }
    if (error.statusCode == 400 && error.details.isNotEmpty) {
      final details = error.details.whereType<String>().toSet().join('; ');
      if (details.isNotEmpty) {
        return 'Please check your details: $details.';
      }
    }
    return error.message;
  }
}

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _AuthLayout(
        title: 'Reset your password',
        subtitle: 'Enter the email address linked to your demo profile.',
        children: [
          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email address',
                    prefixIcon: Icon(Icons.mail_outline),
                  ),
                  validator: _emailValidator,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () {
                    if (!(_formKey.currentState?.validate() ?? false)) return;
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => OtpVerificationScreen(
                          email: _emailController.text.trim(),
                        ),
                      ),
                    );
                  },
                  child: const Text('Send verification code'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const InfoBanner(
            text:
                'No email is sent in this prototype. Password reset is unavailable until real code delivery and verification are connected.',
          ),
        ],
      );
}

class OtpVerificationScreen extends StatelessWidget {
  const OtpVerificationScreen({
    super.key,
    required this.email,
  });

  final String email;

  @override
  Widget build(BuildContext context) => _AuthLayout(
        title: 'Verification unavailable',
        subtitle: 'No verification code was sent to $email.',
        children: [
          const InfoBanner(
            text:
                'Email delivery and server-side verification are not configured. No code can verify an account or reset a password.',
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Go back'),
          ),
        ],
      );
}

class RoleSelectionScreen extends StatefulWidget {
  const RoleSelectionScreen({
    super.key,
    required this.onSelected,
    this.suggestedRole,
  });

  final ValueChanged<AppRole> onSelected;
  final AppRole? suggestedRole;

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> {
  late AppRole _selectedRole = widget.suggestedRole == AppRole.publicUser
      ? AppRole.publicUser
      : AppRole.owner;

  @override
  Widget build(BuildContext context) => _AuthLayout(
        title: 'Choose your role',
        subtitle: 'Choose the workspace that matches your account.',
        children: [
          ...[AppRole.owner, AppRole.publicUser].map(
            (role) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _RoleChoice(
                role: role,
                selected: role == _selectedRole,
                onTap: () => setState(() => _selectedRole = role),
              ),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () => widget.onSelected(_selectedRole),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            child: Text('Continue as ${_selectedRole.label}'),
          ),
          const SizedBox(height: 12),
          const InfoBanner(
            text:
                'Administrator access is only available to accounts provisioned by the administrator.',
            warning: true,
          ),
        ],
      );
}

class _AuthLayout extends StatelessWidget {
  const _AuthLayout({
    required this.title,
    required this.subtitle,
    required this.children,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(leading: const BackButton()),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: _BrandMark(size: 58)),
                    const SizedBox(height: 20),
                    Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.navy,
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(subtitle,
                        style: const TextStyle(color: AppColors.muted)),
                    const SizedBox(height: 22),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

class _RoleChoice extends StatelessWidget {
  const _RoleChoice({
    required this.role,
    required this.selected,
    required this.onTap,
  });

  final AppRole role;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, subtitle) = switch (role) {
      AppRole.owner => (
          Icons.directions_car_rounded,
          'Manage vehicles and receive messages',
        ),
      AppRole.publicUser => (
          Icons.qr_code_scanner_rounded,
          'Scan a vehicle QR and contact its owner',
        ),
      AppRole.admin => (
          Icons.admin_panel_settings_outlined,
          'Review users, vehicles, messages, and complaints',
        ),
    };
    return InkWell(
      borderRadius: BorderRadius.circular(15),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFEFF6FF) : Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: selected ? AppColors.blue : AppColors.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppColors.blue),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(role.label,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(
                    subtitle,
                    style:
                        const TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [AppColors.blue, Color(0xFF1D4ED8)],
          ),
          borderRadius: BorderRadius.circular(size * .31),
          boxShadow: [
            BoxShadow(
              color: AppColors.blue.withValues(alpha: .18),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Icon(
          Icons.directions_car_filled_rounded,
          color: Colors.white,
          size: size * .5,
        ),
      );
}

String? _emailValidator(String? value) {
  final email = value?.trim() ?? '';
  if (email.isEmpty || !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
    return 'Enter a valid email address';
  }
  return null;
}

String? _phoneValidator(String? value) {
  final phone = value?.trim() ?? '';
  if (phone.isEmpty) return null;
  return RegExp(r'^\+?[0-9][0-9 ()-]{5,28}$').hasMatch(phone)
      ? null
      : 'Enter a valid phone number';
}
