import 'api_client.dart';
import 'api_dtos.dart';

class VehicleApiService {
  const VehicleApiService({required ApiClient client}) : _client = client;

  final ApiClient _client;

  Future<List<ApiVehicle>> listVehicles() async => requireJsonList(
        await _client.get('vehicles'),
        'vehicle',
        ApiVehicle.fromJson,
      );

  Future<ApiVehicle> getVehicle(String id) async => ApiVehicle.fromJson(
        await _client.get('vehicles/${Uri.encodeComponent(id)}'),
      );

  Future<ApiVehicle> createVehicle({
    required String make,
    required String model,
    required int year,
    required String color,
    required String plate,
  }) async =>
      ApiVehicle.fromJson(
        await _client.post(
          'vehicles',
          body: {
            'make': make,
            'model': model,
            'year': year,
            'color': color,
            'plate': plate,
          },
        ),
      );

  Future<ApiVehicle> updateVehicle(
    String id, {
    String? make,
    String? model,
    int? year,
    String? color,
    String? plate,
  }) async {
    final changes = <String, Object>{};
    if (make != null) changes['make'] = make;
    if (model != null) changes['model'] = model;
    if (year != null) changes['year'] = year;
    if (color != null) changes['color'] = color;
    if (plate != null) changes['plate'] = plate;
    if (changes.isEmpty) {
      throw ArgumentError('Provide a vehicle field to update.');
    }
    return ApiVehicle.fromJson(
      await _client.patch(
        'vehicles/${Uri.encodeComponent(id)}',
        body: changes,
      ),
    );
  }

  Future<void> deleteVehicle(String id) async {
    await _client.delete('vehicles/${Uri.encodeComponent(id)}');
  }

  Future<ApiQrToken> issueQrToken(String vehicleId) async =>
      ApiQrToken.fromJson(
        await _client.post(
          'vehicles/${Uri.encodeComponent(vehicleId)}/qr-token',
        ),
      );
}
