import '../../models/app_models.dart';
import 'api_exception.dart';

Map<String, dynamic> requireJsonMap(Object? value, String label) {
  if (value is Map<String, dynamic>) return value;
  throw ApiException(
    code: 'INVALID_RESPONSE',
    message: 'The API returned an invalid $label.',
  );
}

List<T> requireJsonList<T>(
  Object? value,
  String label,
  T Function(Object? item) parseItem,
) {
  if (value is! List<Object?>) {
    throw ApiException(
      code: 'INVALID_RESPONSE',
      message: 'The API returned an invalid $label list.',
    );
  }
  return value.map(parseItem).toList(growable: false);
}

String requireJsonString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is String) return value;
  throw ApiException(
    code: 'INVALID_RESPONSE',
    message: 'The API response is missing $key.',
  );
}

DateTime _requireDateTime(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String) {
    throw ApiException(
      code: 'INVALID_RESPONSE',
      message: 'The API response is missing $key.',
    );
  }
  try {
    return DateTime.parse(value);
  } on FormatException {
    throw ApiException(
      code: 'INVALID_RESPONSE',
      message: 'The API response contains an invalid $key.',
    );
  }
}

class ApiUser {
  const ApiUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.createdAt,
    this.phone,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String email;
  final String? phone;
  final AppRole role;
  final DateTime createdAt;
  final DateTime? updatedAt;

  factory ApiUser.fromJson(Object? value) {
    final json = requireJsonMap(value, 'user');
    final role = switch (requireJsonString(json, 'role')) {
      'owner' => AppRole.owner,
      'public' => AppRole.publicUser,
      'admin' => AppRole.admin,
      _ => throw const ApiException(
          code: 'INVALID_RESPONSE',
          message: 'The API returned an unsupported account role.',
        ),
    };
    final updatedAtValue = json['updatedAt'];
    final phone = json['phone'];
    if (phone != null && phone is! String) {
      throw const ApiException(
        code: 'INVALID_RESPONSE',
        message: 'The API returned an invalid phone number.',
      );
    }
    return ApiUser(
      id: requireJsonString(json, 'id'),
      name: requireJsonString(json, 'name'),
      email: requireJsonString(json, 'email'),
      phone: phone as String?,
      role: role,
      createdAt: _requireDateTime(json, 'createdAt'),
      updatedAt:
          updatedAtValue == null ? null : _requireDateTime(json, 'updatedAt'),
    );
  }
}

class ApiSession {
  const ApiSession({required this.accessToken, required this.user});

  final String accessToken;
  final ApiUser user;

  factory ApiSession.fromJson(Object? value) {
    final json = requireJsonMap(value, 'session');
    return ApiSession(
      accessToken: requireJsonString(json, 'token'),
      user: ApiUser.fromJson(json['user']),
    );
  }
}

class ApiVehicle {
  const ApiVehicle({
    required this.id,
    required this.make,
    required this.model,
    required this.year,
    required this.color,
    this.plate,
    this.ownerId,
    this.ownerPhone,
    this.createdAt,
  });

  final String id;
  final String make;
  final String model;
  final int year;
  final String color;
  final String? plate;
  final String? ownerId;
  final String? ownerPhone;
  final DateTime? createdAt;

  bool get hasPrivateRegistration => plate != null && plate!.isNotEmpty;

  ApiVehicle withoutPrivateFields() => ApiVehicle(
        id: id,
        make: make,
        model: model,
        year: year,
        color: color,
        ownerPhone: ownerPhone,
        createdAt: createdAt,
      );

  Vehicle toAppVehicle() => Vehicle(
        id: id,
        make: make,
        model: model,
        year: year,
        color: color,
        plate: plate ?? '',
      );

  factory ApiVehicle.fromJson(Object? value) {
    final json = requireJsonMap(value, 'vehicle');
    final year = json['year'];
    if (year is! int) {
      throw const ApiException(
        code: 'INVALID_RESPONSE',
        message: 'The API returned an invalid vehicle year.',
      );
    }
    final plate = json['plate'];
    final ownerId = json['ownerId'];
    final ownerPhone = json['ownerPhone'];
    if (plate != null && plate is! String ||
        ownerId != null && ownerId is! String ||
        ownerPhone != null && ownerPhone is! String) {
      throw const ApiException(
        code: 'INVALID_RESPONSE',
        message: 'The API returned invalid vehicle privacy fields.',
      );
    }
    return ApiVehicle(
      id: requireJsonString(json, 'id'),
      make: requireJsonString(json, 'make'),
      model: requireJsonString(json, 'model'),
      year: year,
      color: requireJsonString(json, 'color'),
      plate: plate as String?,
      ownerId: ownerId as String?,
      ownerPhone: ownerPhone as String?,
      createdAt: json['createdAt'] == null
          ? null
          : _requireDateTime(json, 'createdAt'),
    );
  }
}

class ApiQrToken {
  const ApiQrToken({required this.token});

  final String token;

  factory ApiQrToken.fromJson(Object? value) {
    final json = requireJsonMap(value, 'QR token');
    return ApiQrToken(
      token: requireJsonString(json, 'token'),
    );
  }
}

class ApiNotification {
  const ApiNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.isRead,
  });

  final String id;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool isRead;

  AppNotification toAppNotification() => AppNotification(
        title: title,
        body: body,
        timeLabel: _relativeTime(createdAt),
        isRead: isRead,
      );

  factory ApiNotification.fromJson(Object? value) {
    final json = requireJsonMap(value, 'notification');
    final isRead = json['isRead'];
    if (isRead is! bool) {
      throw const ApiException(
        code: 'INVALID_RESPONSE',
        message: 'The API returned an invalid notification state.',
      );
    }
    return ApiNotification(
      id: requireJsonString(json, 'id'),
      title: requireJsonString(json, 'title'),
      body: requireJsonString(json, 'body'),
      createdAt: _requireDateTime(json, 'createdAt'),
      isRead: isRead,
    );
  }
}

class ApiAdminDashboard {
  const ApiAdminDashboard({
    required this.users,
    required this.vehicles,
    required this.messages,
    required this.pendingComplaints,
  });

  final int users;
  final int vehicles;
  final int messages;
  final int pendingComplaints;

  factory ApiAdminDashboard.fromJson(Object? value) {
    final json = requireJsonMap(value, 'admin dashboard');
    int count(String key) {
      final value = json[key];
      if (value is! int || value < 0) {
        throw ApiException(
          code: 'INVALID_RESPONSE',
          message: 'The API returned an invalid $key count.',
        );
      }
      return value;
    }

    return ApiAdminDashboard(
      users: count('users'),
      vehicles: count('vehicles'),
      messages: count('messages'),
      pendingComplaints: count('pendingComplaints'),
    );
  }
}

enum ComplaintStatus { pending, reviewed, resolved, rejected }

extension ComplaintStatusLabel on ComplaintStatus {
  String get label => switch (this) {
        ComplaintStatus.pending => 'Pending',
        ComplaintStatus.reviewed => 'Reviewed',
        ComplaintStatus.resolved => 'Resolved',
        ComplaintStatus.rejected => 'Rejected',
      };
}

class ApiComplaint {
  const ApiComplaint({
    required this.id,
    required this.vehicleId,
    required this.category,
    required this.content,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String vehicleId;
  final MessageCategory category;
  final String content;
  final ComplaintStatus status;
  final DateTime createdAt;

  factory ApiComplaint.fromJson(Object? value) {
    final json = requireJsonMap(value, 'complaint');
    final category = switch (requireJsonString(json, 'category')) {
      'parking' => MessageCategory.parking,
      'safety' => MessageCategory.safety,
      'lights' => MessageCategory.lights,
      'damage' => MessageCategory.damage,
      'other' => MessageCategory.other,
      _ => throw const ApiException(
          code: 'INVALID_RESPONSE',
          message: 'The API returned an unsupported complaint category.',
        ),
    };
    final status = switch (requireJsonString(json, 'status')) {
      'pending' => ComplaintStatus.pending,
      'reviewed' => ComplaintStatus.reviewed,
      'resolved' => ComplaintStatus.resolved,
      'rejected' => ComplaintStatus.rejected,
      _ => throw const ApiException(
          code: 'INVALID_RESPONSE',
          message: 'The API returned an unsupported complaint status.',
        ),
    };
    return ApiComplaint(
      id: requireJsonString(json, 'id'),
      vehicleId: requireJsonString(json, 'vehicleId'),
      category: category,
      content: requireJsonString(json, 'content'),
      status: status,
      createdAt: _requireDateTime(json, 'createdAt'),
    );
  }
}

AppMessage appMessageFromApiJson(
  Object? value, {
  required bool sentByPublic,
}) {
  final json = requireJsonMap(value, 'message');
  final categoryName = requireJsonString(json, 'category');
  final category = switch (categoryName) {
    'parking' => MessageCategory.parking,
    'safety' => MessageCategory.safety,
    'lights' => MessageCategory.lights,
    'damage' => MessageCategory.damage,
    'other' => MessageCategory.other,
    _ => throw const ApiException(
        code: 'INVALID_RESPONSE',
        message: 'The API returned an unsupported message category.',
      ),
  };
  final senderRole = json['senderRole'];
  if (senderRole != null && senderRole != 'public' && senderRole != 'owner') {
    throw const ApiException(
      code: 'INVALID_RESPONSE',
      message: 'The API returned an unsupported message sender role.',
    );
  }
  var classification = MessageClassification.normal;
  double? classificationConfidence;
  String? classificationReason;
  final classificationValue = json['classification'];
  if (classificationValue != null) {
    final classificationJson = requireJsonMap(
      classificationValue,
      'message classification',
    );
    classification = switch (
        requireJsonString(classificationJson, 'category').toLowerCase()) {
      'urgent' => MessageClassification.urgent,
      'normal' => MessageClassification.normal,
      'spam' => MessageClassification.spam,
      _ => throw const ApiException(
          code: 'INVALID_RESPONSE',
          message: 'The API returned an unsupported message classification.',
        ),
    };
    final confidence = classificationJson['confidence'];
    if (confidence != null) {
      if (confidence is! num || confidence < 0 || confidence > 1) {
        throw const ApiException(
          code: 'INVALID_RESPONSE',
          message: 'The API returned an invalid classification confidence.',
        );
      }
      classificationConfidence = confidence.toDouble();
    }
    final reason = classificationJson['reason'];
    if (reason != null && reason is! String) {
      throw const ApiException(
        code: 'INVALID_RESPONSE',
        message: 'The API returned an invalid classification reason.',
      );
    }
    classificationReason = reason as String?;
  }
  final isRead = json['isRead'];
  if (isRead is! bool) {
    throw const ApiException(
      code: 'INVALID_RESPONSE',
      message: 'The API returned an invalid message state.',
    );
  }
  return AppMessage(
    id: requireJsonString(json, 'id'),
    vehicleId: requireJsonString(json, 'vehicleId'),
    category: category,
    content: requireJsonString(json, 'content'),
    createdAt: _requireDateTime(json, 'createdAt'),
    classification: classification,
    sentByPublic: senderRole == null ? sentByPublic : senderRole == 'public',
    isRead: isRead,
    classificationConfidence: classificationConfidence,
    classificationReason: classificationReason,
  );
}

String _relativeTime(DateTime value) {
  final elapsed = DateTime.now().difference(value.toLocal());
  if (elapsed.isNegative || elapsed.inMinutes < 1) return 'Just now';
  if (elapsed.inHours < 1) return '${elapsed.inMinutes} min ago';
  if (elapsed.inHours < 24) return '${elapsed.inHours} hr ago';
  if (elapsed.inDays == 1) return 'Yesterday';
  return '${value.toLocal().month}/${value.toLocal().day}/${value.toLocal().year}';
}
