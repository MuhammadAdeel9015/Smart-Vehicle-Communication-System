import 'package:flutter/material.dart';

enum AppRole { owner, publicUser, admin }

extension AppRoleLabel on AppRole {
  String get label => switch (this) {
        AppRole.owner => 'Vehicle Owner',
        AppRole.publicUser => 'General Public',
        AppRole.admin => 'Administrator',
      };
}

enum MessageCategory { parking, safety, lights, damage, other }

extension MessageCategoryLabel on MessageCategory {
  String get label => switch (this) {
        MessageCategory.parking => 'Parking issue',
        MessageCategory.safety => 'Safety concern',
        MessageCategory.lights => 'Lights left on',
        MessageCategory.damage => 'Vehicle damage',
        MessageCategory.other => 'Other',
      };

  IconData get icon => switch (this) {
        MessageCategory.parking => Icons.local_parking_rounded,
        MessageCategory.safety => Icons.shield_outlined,
        MessageCategory.lights => Icons.lightbulb_outline_rounded,
        MessageCategory.damage => Icons.car_crash_outlined,
        MessageCategory.other => Icons.chat_bubble_outline_rounded,
      };
}

enum MessageClassification { urgent, normal, spam }

extension MessageClassificationLabel on MessageClassification {
  String get label => switch (this) {
        MessageClassification.urgent => 'Urgent',
        MessageClassification.normal => 'Normal',
        MessageClassification.spam => 'Spam',
      };

  Color get color => switch (this) {
        MessageClassification.urgent => const Color(0xFFDC2626),
        MessageClassification.normal => const Color(0xFF2563EB),
        MessageClassification.spam => const Color(0xFFEA580C),
      };
}

class Vehicle {
  const Vehicle({
    required this.id,
    required this.make,
    required this.model,
    required this.year,
    required this.color,
    required this.plate,
  });

  final String id;
  final String make;
  final String model;
  final int year;
  final String color;
  final String plate;

  String get name => '$make $model';
  String get description =>
      plate.isEmpty ? '$year  •  $color' : '$year  •  $color  •  $plate';
  String get qrPayload => 'SV-VEH-$id';
}

class AppMessage {
  const AppMessage({
    required this.id,
    required this.vehicleId,
    required this.category,
    required this.content,
    required this.createdAt,
    required this.classification,
    required this.sentByPublic,
    this.isRead = false,
    this.classificationConfidence,
    this.classificationReason,
  });

  final String id;
  final String vehicleId;
  final MessageCategory category;
  final String content;
  final DateTime createdAt;
  final MessageClassification classification;
  final bool sentByPublic;
  final bool isRead;
  final double? classificationConfidence;
  final String? classificationReason;

  AppMessage copyWith({bool? isRead}) => AppMessage(
        id: id,
        vehicleId: vehicleId,
        category: category,
        content: content,
        createdAt: createdAt,
        classification: classification,
        sentByPublic: sentByPublic,
        isRead: isRead ?? this.isRead,
        classificationConfidence: classificationConfidence,
        classificationReason: classificationReason,
      );
}

class AppNotification {
  const AppNotification({
    required this.title,
    required this.body,
    required this.timeLabel,
    this.isRead = false,
  });

  final String title;
  final String body;
  final String timeLabel;
  final bool isRead;
}
