import 'package:flutter_test/flutter_test.dart';
import 'package:smart_vehicle_app/config/api_config.dart';
import 'package:smart_vehicle_app/models/app_models.dart';
import 'package:smart_vehicle_app/services/api/api_exception.dart';
import 'package:smart_vehicle_app/services/api/api_services.dart';

import 'support/memory_api_token_storage.dart';

const _runLocalApiSmoke = bool.fromEnvironment('RUN_LOCAL_API_SMOKE');

void main() {
  test(
    'Flutter API services complete auth, vehicle, QR, message, and notification HTTP flows',
    skip: !_runLocalApiSmoke,
    () async {
      final config = ApiConfig.fromBaseUrl('http://127.0.0.1:3000/api');
      final owner = ApiServices(
        config: config,
        tokenStorage: MemoryApiTokenStorage(),
      );
      final publicUser = ApiServices(
        config: config,
        tokenStorage: MemoryApiTokenStorage(),
      );
      addTearDown(owner.close);
      addTearDown(publicUser.close);

      final health = await owner.client.get('health', authenticated: false);
      if (health is! Map<String, dynamic>) {
        fail('The health endpoint did not return an object.');
      }
      expect(health['status'], 'ok');
      expect(health['storage'], 'development-memory-only');

      await expectLater(
        owner.vehicles.listVehicles(),
        throwsA(isA<ApiException>().having(
          (error) => error.statusCode,
          'statusCode',
          401,
        )),
      );

      final suffix = DateTime.now().microsecondsSinceEpoch.toString();
      const password = 'local-api-smoke-password';
      final ownerProfile = await owner.auth.register(
        name: 'Local API Smoke Owner',
        email: 'flutter-owner-$suffix@example.test',
        password: password,
        role: AppRole.owner,
      );
      expect(ownerProfile.role, AppRole.owner);

      final publicProfile = await publicUser.auth.register(
        name: 'Local API Smoke Public',
        email: 'flutter-public-$suffix@example.test',
        password: password,
        role: AppRole.publicUser,
      );
      expect(publicProfile.role, AppRole.publicUser);

      await expectLater(
        owner.auth.login(
          email: ownerProfile.email,
          password: 'incorrect-local-smoke-password',
        ),
        throwsA(isA<ApiException>().having(
          (error) => error.statusCode,
          'statusCode',
          401,
        )),
      );
      final currentUser = await owner.auth.currentUser();
      expect(currentUser.id, ownerProfile.id);
      expect(currentUser.email, ownerProfile.email);

      await expectLater(
        publicUser.vehicles.listVehicles(),
        throwsA(isA<ApiException>().having(
          (error) => error.statusCode,
          'statusCode',
          403,
        )),
      );

      await expectLater(
        owner.vehicles.createVehicle(
          make: 'Honda',
          model: 'Civic',
          year: 1800,
          color: 'White',
          plate: 'FL$suffix',
        ),
        throwsA(isA<ApiException>().having(
          (error) => error.statusCode,
          'statusCode',
          400,
        )),
      );

      final vehicle = await owner.vehicles.createVehicle(
        make: 'Honda',
        model: 'Civic',
        year: 2022,
        color: 'White',
        plate: 'FL$suffix',
      );
      expect(vehicle.id, isNotEmpty);
      expect(vehicle.plate, 'FL$suffix');

      final issuedToken = await owner.vehicles.issueQrToken(vehicle.id);
      final publicVehicle = await publicUser.qr.validate(issuedToken.token);
      expect(publicVehicle.make, 'Honda');
      expect(publicVehicle.plate, isNull);
      expect(publicVehicle.ownerId, isNull);
      expect(publicVehicle.toAppVehicle().description, '2022  •  White');

      final sent = await publicUser.messages.sendAnonymousMessage(
        vehicleToken: issuedToken.token,
        category: MessageCategory.parking,
        content: 'Please move your vehicle from the entrance.',
      );
      expect(sent.sentByPublic, isTrue);

      final received = await owner.messages.history(role: AppRole.owner);
      expect(received.single.id, sent.id);
      expect(received.single.sentByPublic, isFalse);

      final notifications = await owner.notifications.listNotifications();
      expect(notifications.first.title, 'New anonymous message');
      await owner.notifications.markAllRead();
      expect(
        (await owner.notifications.listNotifications())
            .every((item) => item.isRead),
        isTrue,
      );

      await owner.vehicles.deleteVehicle(vehicle.id);
      await owner.auth.signOut();
      expect(await owner.auth.hasSession(), isFalse);
      expect(publicProfile.email, contains('@example.test'));
    },
  );
}
