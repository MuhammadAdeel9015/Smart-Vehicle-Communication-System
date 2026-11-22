import 'package:flutter/foundation.dart';

import '../models/app_models.dart';

class MockAppService extends ChangeNotifier {
  MockAppService._();

  static final MockAppService instance = MockAppService._();

  final List<Vehicle> _vehicles = [
    const Vehicle(
      id: '10025',
      make: 'Honda',
      model: 'Civic',
      year: 2022,
      color: 'White',
      plate: 'ABC-123',
    ),
    const Vehicle(
      id: '10026',
      make: 'Toyota',
      model: 'Corolla',
      year: 2020,
      color: 'Silver',
      plate: 'XYZ-786',
    ),
  ];

  final List<AppMessage> _messages = [
    AppMessage(
      id: 'MSG-1042',
      vehicleId: '10025',
      category: MessageCategory.parking,
      content: 'Your car is blocking the main gate. Could you move it?',
      createdAt: DateTime(2026, 11, 14, 10, 42),
      classification: MessageClassification.urgent,
      sentByPublic: false,
    ),
    AppMessage(
      id: 'MSG-1041',
      vehicleId: '10026',
      category: MessageCategory.lights,
      content: 'Your headlights are still on.',
      createdAt: DateTime(2026, 11, 13, 18, 30),
      classification: MessageClassification.normal,
      sentByPublic: false,
    ),
    AppMessage(
      id: 'MSG-1038',
      vehicleId: '10026',
      category: MessageCategory.other,
      content: 'Please check your parking position near the exit.',
      createdAt: DateTime(2026, 11, 12, 9),
      classification: MessageClassification.spam,
      sentByPublic: false,
    ),
    AppMessage(
      id: 'MSG-1031',
      vehicleId: '10026',
      category: MessageCategory.parking,
      content: 'I sent a parking request to the vehicle owner.',
      createdAt: DateTime(2026, 11, 10, 14),
      classification: MessageClassification.normal,
      sentByPublic: true,
    ),
  ];

  final Map<AppRole, List<AppNotification>> _notifications = {
    AppRole.owner: [
      const AppNotification(
        title: 'New message received',
        body: 'A public user contacted you about your Honda Civic.',
        timeLabel: '2 min ago',
      ),
      const AppNotification(
        title: 'Vehicle QR ready',
        body: 'Your Toyota Corolla QR is ready to preview.',
        timeLabel: 'Yesterday',
        isRead: true,
      ),
      const AppNotification(
        title: 'Privacy reminder',
        body: 'Live location sharing is off until you turn it on.',
        timeLabel: '2 days ago',
        isRead: true,
      ),
    ],
    AppRole.publicUser: [
      const AppNotification(
        title: 'Welcome to Smart Vehicle',
        body: 'Scan a vehicle QR to send an anonymous message.',
        timeLabel: 'Today',
        isRead: true,
      ),
    ],
    AppRole.admin: [
      const AppNotification(
        title: 'Concept review queue',
        body: 'Three sample reports are awaiting conceptual review.',
        timeLabel: 'Today',
      ),
    ],
  };

  final Map<AppRole, Map<String, String>> _profiles = {
    AppRole.owner: {'name': 'Ali Khan', 'email': 'ali.khan@example.com'},
    AppRole.publicUser: {
      'name': 'Ahmed Raza',
      'email': 'ahmed.raza@example.com',
    },
    AppRole.admin: {'name': 'Project Admin', 'email': 'admin@example.com'},
  };

  bool _locationSharingEnabled = false;
  int _nextVehicleNumber = 10027;
  int _nextMessageNumber = 1043;

  List<Vehicle> get vehicles => List.unmodifiable(_vehicles);
  List<AppMessage> get messages => List.unmodifiable(_messages);
  bool get locationSharingEnabled => _locationSharingEnabled;
  int get unreadMessageCount =>
      _messages.where((message) => !message.isRead).length;

  List<AppMessage> get receivedMessages =>
      _messages.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  List<AppMessage> get sentMessages =>
      _messages.where((message) => message.sentByPublic).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  List<AppNotification> notificationsFor(AppRole role) =>
      List.unmodifiable(_notifications[role] ?? const []);

  int unreadNotificationCountFor(AppRole role) => (_notifications[role] ?? [])
      .where((notification) => !notification.isRead)
      .length;

  Map<String, String> profileFor(AppRole role) =>
      Map.unmodifiable(_profiles[role]!);

  Vehicle? vehicleForQr(String rawValue) {
    final id = rawValue.trim().replaceFirst(RegExp(r'^SV-VEH-'), '');
    for (final vehicle in _vehicles) {
      if (vehicle.id == id || vehicle.plate.toLowerCase() == id.toLowerCase()) {
        return vehicle;
      }
    }
    return null;
  }

  Vehicle? vehicleById(String id) {
    for (final vehicle in _vehicles) {
      if (vehicle.id == id) return vehicle;
    }
    return null;
  }

  AppMessage? messageById(String id) {
    for (final message in _messages) {
      if (message.id == id) return message;
    }
    return null;
  }

  Vehicle addVehicle({
    required String make,
    required String model,
    required int year,
    required String color,
    required String plate,
  }) {
    final vehicle = Vehicle(
      id: '${_nextVehicleNumber++}',
      make: make.trim(),
      model: model.trim(),
      year: year,
      color: color.trim(),
      plate: plate.trim().toUpperCase(),
    );
    _vehicles.insert(0, vehicle);
    notifyListeners();
    return vehicle;
  }

  AppMessage sendMessage({
    required Vehicle vehicle,
    required MessageCategory category,
    required String content,
  }) {
    final message = AppMessage(
      id: 'MSG-${_nextMessageNumber++}',
      vehicleId: vehicle.id,
      category: category,
      content: content.trim(),
      createdAt: DateTime.now(),
      classification: MessageClassification.normal,
      sentByPublic: true,
    );
    _messages.insert(0, message);
    _notifications[AppRole.publicUser]!.insert(
      0,
      AppNotification(
        title: 'Message sent',
        body: 'Your message to ${vehicle.name} was saved in this demo.',
        timeLabel: 'Just now',
      ),
    );
    _notifications[AppRole.owner]!.insert(
      0,
      AppNotification(
        title: 'New anonymous message',
        body: 'A public user sent a message about ${vehicle.name}.',
        timeLabel: 'Just now',
      ),
    );
    notifyListeners();
    return message;
  }

  void markMessageRead(String id) {
    final index = _messages.indexWhere((message) => message.id == id);
    if (index == -1 || _messages[index].isRead) return;
    _messages[index] = _messages[index].copyWith(isRead: true);
    notifyListeners();
  }

  void setLocationSharing(bool enabled) {
    if (_locationSharingEnabled == enabled) return;
    _locationSharingEnabled = enabled;
    notifyListeners();
  }

  void updateProfile(AppRole role,
      {required String name, required String email}) {
    _profiles[role] = {'name': name.trim(), 'email': email.trim()};
    notifyListeners();
  }

  void markNotificationsRead(AppRole role) {
    final notifications = _notifications[role] ?? [];
    for (var index = 0; index < notifications.length; index++) {
      final notification = notifications[index];
      if (!notification.isRead) {
        notifications[index] = AppNotification(
          title: notification.title,
          body: notification.body,
          timeLabel: notification.timeLabel,
          isRead: true,
        );
      }
    }
    notifyListeners();
  }
}
