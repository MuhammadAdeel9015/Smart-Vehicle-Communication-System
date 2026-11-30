import 'package:flutter/material.dart';

import '../constants/app_theme.dart';
import '../models/app_models.dart';
import '../services/api/admin_api_service.dart';
import '../services/api/api_dtos.dart';
import '../services/api/api_exception.dart';
import '../services/api/message_api_service.dart';
import '../services/api/vehicle_api_service.dart';
import '../widgets/app_widgets.dart';
import 'message_screens.dart';
import 'vehicle_screens.dart';

class OwnerHome extends StatefulWidget {
  const OwnerHome({
    super.key,
    required this.name,
    required this.vehiclesApi,
    required this.messagesApi,
    required this.onNavigate,
  });

  final String name;
  final VehicleApiService vehiclesApi;
  final MessageApiService messagesApi;
  final ValueChanged<int> onNavigate;

  @override
  State<OwnerHome> createState() => _OwnerHomeState();
}

class _OwnerHomeState extends State<OwnerHome> {
  late Future<(List<ApiVehicle>, List<AppMessage>)> _dashboard;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final vehicles = widget.vehiclesApi.listVehicles();
    final messages = widget.messagesApi.history(role: AppRole.owner);
    _dashboard = _loadDashboard(vehicles, messages);
  }

  Future<(List<ApiVehicle>, List<AppMessage>)> _loadDashboard(
    Future<List<ApiVehicle>> vehicles,
    Future<List<AppMessage>> messages,
  ) async =>
      (await vehicles, await messages);

  @override
  Widget build(BuildContext context) => PageBody(
        children: [
          Greeting(
            name: _firstName(widget.name),
            subtitle: 'Here is what is happening with your vehicles.',
          ),
          const SizedBox(height: 18),
          FutureBuilder<(List<ApiVehicle>, List<AppMessage>)>(
            future: _dashboard,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              if (snapshot.hasError) {
                return Column(
                  children: [
                    EmptyState(
                      title: 'Could not load your overview',
                      message: _errorMessage(snapshot.error!),
                      icon: Icons.error_outline_rounded,
                    ),
                    TextButton.icon(
                      onPressed: () => setState(_load),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Try again'),
                    ),
                  ],
                );
              }
              final vehicles = snapshot.data!.$1;
              final messages = snapshot.data!.$2;
              final unread =
                  messages.where((message) => !message.isRead).length;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: StatCard(
                          label: 'My vehicles',
                          value: vehicles.length.toString().padLeft(2, '0'),
                          icon: Icons.directions_car_filled_rounded,
                          color: AppColors.blue,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: StatCard(
                          label: 'Unread messages',
                          value: unread.toString().padLeft(2, '0'),
                          icon: Icons.mark_unread_chat_alt_rounded,
                          color: AppColors.green,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const SectionTitle(title: 'Quick actions'),
                  const SizedBox(height: 10),
                  ActionTile(
                    icon: Icons.add_rounded,
                    title: 'Register a vehicle',
                    subtitle: 'Add a vehicle and issue its secure QR code',
                    onTap: _addVehicle,
                  ),
                  ActionTile(
                    icon: Icons.chat_bubble_outline_rounded,
                    title: 'View received messages',
                    subtitle: 'Read anonymous vehicle contacts',
                    onTap: () => widget.onNavigate(2),
                  ),
                  const SizedBox(height: 18),
                  SectionTitle(
                    title: 'Recent messages',
                    trailing: 'View all',
                    onTap: () => widget.onNavigate(2),
                  ),
                  const SizedBox(height: 8),
                  if (messages.isEmpty)
                    const EmptyState(
                      title: 'No messages yet',
                      message: 'New messages will appear here.',
                    )
                  else
                    ...messages.take(2).map(
                          (message) => _DashboardMessageTile(
                            message: message,
                            ownerView: true,
                            onTap: () => _openMessage(message, true),
                          ),
                        ),
                  const SizedBox(height: 12),
                  const LocationSharingCard(),
                  const SizedBox(height: 8),
                  const InfoBanner(
                    text:
                        'Location sharing is a local preference only; no GPS data is collected.',
                    warning: true,
                  ),
                ],
              );
            },
          ),
        ],
      );

  Future<void> _addVehicle() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AddVehicleScreen(api: widget.vehiclesApi),
      ),
    );
    if (mounted && saved == true) setState(_load);
  }

  Future<void> _openMessage(AppMessage message, bool ownerView) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MessageDetailsScreen(
          api: widget.messagesApi,
          message: message,
          ownerView: ownerView,
        ),
      ),
    );
    if (mounted) setState(_load);
  }
}

class PublicHome extends StatefulWidget {
  const PublicHome({
    super.key,
    required this.name,
    required this.messagesApi,
    required this.onNavigate,
  });

  final String name;
  final MessageApiService messagesApi;
  final ValueChanged<int> onNavigate;

  @override
  State<PublicHome> createState() => _PublicHomeState();
}

class _PublicHomeState extends State<PublicHome> {
  late Future<List<AppMessage>> _messages;

  @override
  void initState() {
    super.initState();
    _loadMessages();
  }

  void _loadMessages() {
    _messages = widget.messagesApi.history(role: AppRole.publicUser);
  }

  @override
  Widget build(BuildContext context) => PageBody(
        children: [
          Greeting(
            name: _firstName(widget.name),
            subtitle:
                'Need to reach a vehicle owner? You are in the right place.',
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1D4ED8), AppColors.blue],
              ),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.qr_code_scanner_rounded,
                  color: Colors.white,
                  size: 34,
                ),
                const SizedBox(height: 18),
                const Text(
                  'Scan vehicle QR code',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 7),
                const Text(
                  'Send a private message to a vehicle owner without sharing your contact details.',
                  style: TextStyle(color: Color(0xFFE0EAFF), height: 1.4),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: () => widget.onNavigate(1),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF1D4ED8),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  icon: const Icon(Icons.center_focus_strong_rounded),
                  label: const Text(
                    'Open QR scanner',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const SectionTitle(title: 'How it works'),
          const SizedBox(height: 10),
          const _StepTile(
            number: '01',
            title: 'Scan the QR code',
            subtitle: 'Find the code displayed on the vehicle.',
          ),
          const _StepTile(
            number: '02',
            title: 'Write your message',
            subtitle: 'Choose a category and explain the issue.',
          ),
          const _StepTile(
            number: '03',
            title: 'Owner receives it',
            subtitle:
                'Your message is delivered without exposing your identity.',
          ),
          const SizedBox(height: 16),
          SectionTitle(
            title: 'Recently sent',
            trailing: 'History',
            onTap: () => widget.onNavigate(2),
          ),
          const SizedBox(height: 8),
          FutureBuilder<List<AppMessage>>(
            future: _messages,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              if (snapshot.hasError) {
                return Column(
                  children: [
                    EmptyState(
                      title: 'Could not load sent messages',
                      message: _errorMessage(snapshot.error!),
                      icon: Icons.error_outline_rounded,
                    ),
                    TextButton.icon(
                      onPressed: () => setState(_loadMessages),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Try again'),
                    ),
                  ],
                );
              }
              final messages = snapshot.data ?? const <AppMessage>[];
              if (messages.isEmpty) {
                return const EmptyState(
                  title: 'No activity yet',
                  message: 'Your sent messages will show up here.',
                );
              }
              return Column(
                children: messages
                    .take(2)
                    .map(
                      (message) => _DashboardMessageTile(
                        message: message,
                        ownerView: false,
                        onTap: () => _openMessage(message),
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ],
      );

  Future<void> _openMessage(AppMessage message) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MessageDetailsScreen(
          api: widget.messagesApi,
          message: message,
        ),
      ),
    );
    if (mounted) setState(_loadMessages);
  }
}

class AdminHome extends StatefulWidget {
  const AdminHome({
    super.key,
    required this.api,
    required this.onNavigate,
    required this.onOpenVehicles,
    required this.onOpenMessages,
    required this.onOpenReports,
  });

  final AdminApiService api;
  final ValueChanged<int> onNavigate;
  final VoidCallback onOpenVehicles;
  final VoidCallback onOpenMessages;
  final VoidCallback onOpenReports;

  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  late Future<ApiAdminDashboard> _summary;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => _summary = widget.api.dashboard();

  @override
  void didUpdateWidget(covariant AdminHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.api != widget.api) _load();
  }

  @override
  Widget build(BuildContext context) => PageBody(
        children: [
          const Greeting(
            name: 'Admin overview',
            subtitle: 'Live account and service metrics.',
          ),
          const SizedBox(height: 16),
          FutureBuilder<ApiAdminDashboard>(
            future: _summary,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              if (snapshot.hasError) {
                return _adminError(
                  title: 'Could not load admin overview',
                  error: snapshot.error!,
                  onRetry: () => setState(_load),
                );
              }
              final summary = snapshot.data!;
              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: StatCard(
                          label: 'Registered users',
                          value: summary.users.toString(),
                          icon: Icons.people_alt_outlined,
                          color: AppColors.blue,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StatCard(
                          label: 'Vehicles',
                          value: summary.vehicles.toString(),
                          icon: Icons.directions_car_outlined,
                          color: AppColors.green,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: StatCard(
                          label: 'Messages',
                          value: summary.messages.toString(),
                          icon: Icons.mark_chat_unread_outlined,
                          color: AppColors.orange,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StatCard(
                          label: 'Pending complaints',
                          value: summary.pendingComplaints.toString(),
                          icon: Icons.report_gmailerrorred_outlined,
                          color: AppColors.red,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const SectionTitle(title: 'Administration'),
                  ActionTile(
                    icon: Icons.people_alt_outlined,
                    title: 'Users',
                    subtitle: 'Review registered accounts and roles',
                    onTap: () => widget.onNavigate(1),
                  ),
                  ActionTile(
                    icon: Icons.directions_car_outlined,
                    title: 'Vehicles',
                    subtitle: 'Review registered vehicles',
                    onTap: widget.onOpenVehicles,
                  ),
                  ActionTile(
                    icon: Icons.mark_chat_unread_outlined,
                    title: 'Messages',
                    subtitle: 'Review messages without sender identity',
                    onTap: widget.onOpenMessages,
                  ),
                  ActionTile(
                    icon: Icons.flag_outlined,
                    title: 'Complaints',
                    subtitle: 'Review and update complaint status',
                    onTap: widget.onOpenReports,
                  ),
                ],
              );
            },
          ),
        ],
      );
}

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key, required this.api});

  final AdminApiService api;

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  late Future<List<ApiUser>> _users;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => _users = widget.api.listUsers();

  @override
  Widget build(BuildContext context) => PageBody(
        children: [
          const Greeting(
            name: 'Users',
            subtitle: 'Accounts returned by the admin API.',
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<ApiUser>>(
            future: _users,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              if (snapshot.hasError) {
                return _adminError(
                  title: 'Could not load users',
                  error: snapshot.error!,
                  onRetry: () => setState(_load),
                );
              }
              final users = snapshot.data ?? const <ApiUser>[];
              if (users.isEmpty) {
                return const EmptyState(
                  title: 'No accounts yet',
                  message: 'Registered accounts will appear here.',
                );
              }
              return Column(
                children: users
                    .map(
                      (user) => Card(
                        child: ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.person_outline),
                          ),
                          title: Text(
                            user.name,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: Text('${user.email}\n${user.role.label}'),
                          isThreeLine: true,
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ],
      );
}

class AdminVehiclesScreen extends StatefulWidget {
  const AdminVehiclesScreen({super.key, required this.api});

  final AdminApiService api;

  @override
  State<AdminVehiclesScreen> createState() => _AdminVehiclesScreenState();
}

class _AdminVehiclesScreenState extends State<AdminVehiclesScreen> {
  late Future<List<ApiVehicle>> _vehicles;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => _vehicles = widget.api.listVehicles();

  @override
  Widget build(BuildContext context) => PageBody(
        children: [
          const Greeting(
            name: 'Vehicles',
            subtitle: 'Registered vehicle records.',
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<ApiVehicle>>(
            future: _vehicles,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              if (snapshot.hasError) {
                return _adminError(
                  title: 'Could not load vehicles',
                  error: snapshot.error!,
                  onRetry: () => setState(_load),
                );
              }
              final vehicles = snapshot.data ?? const <ApiVehicle>[];
              if (vehicles.isEmpty) {
                return const EmptyState(
                  title: 'No vehicles yet',
                  message: 'Registered vehicles will appear here.',
                );
              }
              return Column(
                children: vehicles.map(
                  (apiVehicle) {
                    final vehicle = apiVehicle.toAppVehicle();
                    return Card(
                      child: ListTile(
                        leading: const Icon(
                          Icons.directions_car_outlined,
                          color: AppColors.blue,
                        ),
                        title: Text(vehicle.name),
                        subtitle: Text(
                          '${vehicle.description}\nVehicle ID: ${apiVehicle.id}',
                        ),
                        isThreeLine: true,
                      ),
                    );
                  },
                ).toList(),
              );
            },
          ),
        ],
      );
}

class AdminMessagesScreen extends StatefulWidget {
  const AdminMessagesScreen({super.key, required this.api});

  final AdminApiService api;

  @override
  State<AdminMessagesScreen> createState() => _AdminMessagesScreenState();
}

class _AdminMessagesScreenState extends State<AdminMessagesScreen> {
  late Future<List<AppMessage>> _messages;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => _messages = widget.api.listMessages();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Messages')),
        body: PageBody(
          children: [
            const Greeting(
              name: 'Messages',
              subtitle: 'Message content is shown without sender identity.',
            ),
            const SizedBox(height: 12),
            FutureBuilder<List<AppMessage>>(
              future: _messages,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(28),
                      child: CircularProgressIndicator(),
                    ),
                  );
                }
                if (snapshot.hasError) {
                  return _adminError(
                    title: 'Could not load messages',
                    error: snapshot.error!,
                    onRetry: () => setState(_load),
                  );
                }
                final messages = snapshot.data ?? const <AppMessage>[];
                if (messages.isEmpty) {
                  return const EmptyState(
                    title: 'No messages yet',
                    message: 'Messages will appear here when submitted.',
                  );
                }
                return Column(
                  children: messages
                      .map(
                        (message) => Card(
                          child: ListTile(
                            leading: const Icon(Icons.message_outlined),
                            title: Text(
                              '${message.category.label} • ${message.isRead ? 'Read' : 'Unread'}',
                            ),
                            subtitle: Text(
                              '${message.content}\nVehicle ID: ${message.vehicleId}',
                            ),
                            isThreeLine: true,
                          ),
                        ),
                      )
                      .toList(),
                );
              },
            ),
          ],
        ),
      );
}

class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({super.key, required this.api});

  final AdminApiService api;

  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<AdminReportsScreen> {
  late Future<List<ApiComplaint>> _complaints;
  final Set<String> _updatingComplaintIds = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => _complaints = widget.api.listComplaints();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Complaints')),
        body: PageBody(
          children: [
            const Greeting(
              name: 'Complaints',
              subtitle: 'Review reports and update their status.',
            ),
            const SizedBox(height: 12),
            FutureBuilder<List<ApiComplaint>>(
              future: _complaints,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(28),
                      child: CircularProgressIndicator(),
                    ),
                  );
                }
                if (snapshot.hasError) {
                  return _adminError(
                    title: 'Could not load complaints',
                    error: snapshot.error!,
                    onRetry: () => setState(_load),
                  );
                }
                final complaints = snapshot.data ?? const <ApiComplaint>[];
                if (complaints.isEmpty) {
                  return const EmptyState(
                    title: 'No complaints yet',
                    message: 'Submitted complaints will appear here.',
                  );
                }
                return Column(
                  children: complaints
                      .map(
                        (complaint) => _ComplaintCard(
                          complaint: complaint,
                          isUpdating:
                              _updatingComplaintIds.contains(complaint.id),
                          onStatusChanged: (status) =>
                              _updateStatus(complaint, status),
                        ),
                      )
                      .toList(),
                );
              },
            ),
          ],
        ),
      );

  Future<void> _updateStatus(
    ApiComplaint complaint,
    ComplaintStatus status,
  ) async {
    if (_updatingComplaintIds.contains(complaint.id)) return;
    setState(() => _updatingComplaintIds.add(complaint.id));
    try {
      await widget.api.updateComplaint(complaint.id, status);
      if (!mounted) return;
      setState(_load);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Complaint marked ${status.label.toLowerCase()}.'),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } finally {
      if (mounted) {
        setState(() => _updatingComplaintIds.remove(complaint.id));
      }
    }
  }
}

class _ComplaintCard extends StatelessWidget {
  const _ComplaintCard({
    required this.complaint,
    required this.isUpdating,
    required this.onStatusChanged,
  });

  final ApiComplaint complaint;
  final bool isUpdating;
  final ValueChanged<ComplaintStatus> onStatusChanged;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      complaint.category.label,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  Text(
                    _dateLabel(complaint.createdAt),
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(complaint.content),
              const SizedBox(height: 4),
              Text(
                'Vehicle ID: ${complaint.vehicleId}',
                style: const TextStyle(color: AppColors.muted, fontSize: 11),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Text('Status:'),
                  const SizedBox(width: 8),
                  if (isUpdating)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    DropdownButton<ComplaintStatus>(
                      value: complaint.status,
                      items: ComplaintStatus.values
                          .map(
                            (status) => DropdownMenuItem(
                              value: status,
                              child: Text(status.label),
                            ),
                          )
                          .toList(),
                      onChanged: (status) {
                        if (status != null && status != complaint.status) {
                          onStatusChanged(status);
                        }
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      );
}

Widget _adminError({
  required String title,
  required Object error,
  required VoidCallback onRetry,
}) =>
    Column(
      children: [
        EmptyState(
          title: title,
          message: _errorMessage(error),
          icon: Icons.error_outline_rounded,
        ),
        TextButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Try again'),
        ),
      ],
    );

class _DashboardMessageTile extends StatelessWidget {
  const _DashboardMessageTile({
    required this.message,
    required this.ownerView,
    required this.onTap,
  });

  final AppMessage message;
  final bool ownerView;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          onTap: onTap,
          leading: const CircleAvatar(
            child: Icon(Icons.message_outlined),
          ),
          title: Text(
            ownerView
                ? message.sentByPublic
                    ? 'Anonymous sender'
                    : 'Your reply'
                : message.sentByPublic
                    ? 'Sent message'
                    : 'Vehicle owner reply',
          ),
          subtitle: Text(
            '${message.classification.label} • ${message.category.label} • ${message.content}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Icon(
            message.isRead
                ? Icons.check_circle_outline_rounded
                : Icons.mark_chat_unread_outlined,
          ),
        ),
      );
}

class LocationSharingCard extends StatelessWidget {
  const LocationSharingCard({super.key});

  @override
  Widget build(BuildContext context) => ServiceBuilder(
        builder: (context, service) => Card(
          child: SwitchListTile(
            value: service.locationSharingEnabled,
            onChanged: service.setLocationSharing,
            secondary: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(
                Icons.location_on_outlined,
                color: AppColors.blue,
              ),
            ),
            title: const Text(
              'Live location sharing',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              service.locationSharingEnabled
                  ? 'Enabled in local demo settings only'
                  : 'Off • no GPS location is collected',
              style: const TextStyle(fontSize: 11),
            ),
          ),
        ),
      );
}

class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.number,
    required this.title,
    required this.subtitle,
  });

  final String number;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Text(
                number,
                style: const TextStyle(
                  color: AppColors.blue,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(
                    subtitle,
                    style:
                        const TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

String _firstName(String name) {
  final trimmed = name.trim();
  return trimmed.isEmpty ? 'User' : trimmed.split(RegExp(r'\s+')).first;
}

String _errorMessage(Object error) =>
    error is ApiException ? error.message : error.toString();

String _dateLabel(DateTime value) {
  final local = value.toLocal();
  return '${local.month}/${local.day}/${local.year}';
}
