import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../constants/app_theme.dart';
import '../models/app_models.dart';
import '../services/api/api_dtos.dart';
import '../services/api/api_exception.dart';
import '../services/api/api_services.dart';
import '../services/api/message_api_service.dart';
import '../services/api/vehicle_api_service.dart';
import '../widgets/app_widgets.dart';
import 'message_screens.dart';

class VehiclesScreen extends StatefulWidget {
  const VehiclesScreen({
    super.key,
    required this.api,
  });

  final VehicleApiService api;

  @override
  State<VehiclesScreen> createState() => _VehiclesScreenState();
}

class _VehiclesScreenState extends State<VehiclesScreen> {
  late Future<List<ApiVehicle>> _vehicles;

  @override
  void initState() {
    super.initState();
    _loadVehicles();
  }

  void _loadVehicles() {
    _vehicles = widget.api.listVehicles();
  }

  @override
  Widget build(BuildContext context) => PageBody(
        children: [
          const Greeting(
            name: 'My vehicles',
            subtitle: 'Manage your registered vehicles and their QR codes.',
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _openAddVehicle(context),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add a vehicle'),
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
                return Column(
                  children: [
                    EmptyState(
                      title: 'Could not load vehicles',
                      message: _errorMessage(snapshot.error!),
                      icon: Icons.error_outline_rounded,
                    ),
                    TextButton.icon(
                      onPressed: () => setState(_loadVehicles),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Try again'),
                    ),
                  ],
                );
              }
              final vehicles = snapshot.data ?? const <ApiVehicle>[];
              if (vehicles.isEmpty) {
                return const EmptyState(
                  title: 'No vehicles yet',
                  message: 'Add a vehicle to create its QR code.',
                  icon: Icons.directions_car_outlined,
                );
              }
              return Column(
                children: vehicles
                    .map(
                      (apiVehicle) => VehicleCard(
                        vehicle: apiVehicle.toAppVehicle(),
                        onTap: () => _openDetails(context, apiVehicle),
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ],
      );

  Future<void> _openAddVehicle(BuildContext context) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AddVehicleScreen(api: widget.api),
      ),
    );
    if (!mounted || saved != true) return;
    setState(_loadVehicles);
  }

  Future<void> _openDetails(
    BuildContext context,
    ApiVehicle apiVehicle,
  ) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => VehicleDetailsScreen(
          vehicle: apiVehicle.toAppVehicle(),
          api: widget.api,
        ),
      ),
    );
    if (!mounted || changed != true) return;
    setState(_loadVehicles);
  }

  String _errorMessage(Object error) =>
      error is ApiException ? error.message : error.toString();
}

class AddVehicleScreen extends StatefulWidget {
  const AddVehicleScreen({
    super.key,
    this.api,
    this.vehicle,
  });

  final VehicleApiService? api;
  final Vehicle? vehicle;

  @override
  State<AddVehicleScreen> createState() => _AddVehicleScreenState();
}

class _AddVehicleScreenState extends State<AddVehicleScreen> {
  final _formKey = GlobalKey<FormState>();
  final _makeController = TextEditingController();
  final _modelController = TextEditingController();
  final _yearController = TextEditingController();
  final _colorController = TextEditingController();
  final _plateController = TextEditingController();
  bool _isSubmitting = false;
  ApiServices? _ownedApiServices;
  late final VehicleApiService _api;

  bool get _isEditing => widget.vehicle != null;

  @override
  void initState() {
    super.initState();
    if (widget.api case final api?) {
      _api = api;
    } else {
      _ownedApiServices = ApiServices();
      _api = _ownedApiServices!.vehicles;
    }
    final vehicle = widget.vehicle;
    if (vehicle != null) {
      _makeController.text = vehicle.make;
      _modelController.text = vehicle.model;
      _yearController.text = vehicle.year.toString();
      _colorController.text = vehicle.color;
      _plateController.text = vehicle.plate;
    }
  }

  @override
  void dispose() {
    _ownedApiServices?.close();
    _makeController.dispose();
    _modelController.dispose();
    _yearController.dispose();
    _colorController.dispose();
    _plateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(_isEditing ? 'Edit vehicle' : 'Add a vehicle'),
        ),
        body: SafeArea(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'Vehicle details',
                  style: TextStyle(
                    color: AppColors.navy,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _isEditing
                      ? 'Update the details that identify your vehicle.'
                      : 'Add the details that will help identify your vehicle.',
                  style: const TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _makeController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Make',
                    hintText: 'e.g. Honda',
                    prefixIcon: Icon(Icons.directions_car_outlined),
                  ),
                  validator: (value) => _boundedRequiredValidator(
                    value,
                    minimum: 1,
                    maximum: 60,
                    label: 'Make',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _modelController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Model',
                    hintText: 'e.g. Civic',
                    prefixIcon: Icon(Icons.car_rental_outlined),
                  ),
                  validator: (value) => _boundedRequiredValidator(
                    value,
                    minimum: 1,
                    maximum: 60,
                    label: 'Model',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _yearController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Model year',
                    prefixIcon: Icon(Icons.calendar_today_outlined),
                  ),
                  validator: (value) {
                    final year = int.tryParse(value ?? '');
                    if (year == null ||
                        year < 1900 ||
                        year > DateTime.now().year + 1) {
                      return 'Enter a valid model year';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _colorController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Color',
                    prefixIcon: Icon(Icons.palette_outlined),
                  ),
                  validator: (value) => _boundedRequiredValidator(
                    value,
                    minimum: 1,
                    maximum: 40,
                    label: 'Color',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _plateController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Registration / plate number',
                    prefixIcon: Icon(Icons.confirmation_number_outlined),
                  ),
                  validator: _plateValidator,
                ),
                const SizedBox(height: 22),
                FilledButton.icon(
                  onPressed: _isSubmitting ? null : _save,
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          _isEditing
                              ? Icons.save_outlined
                              : Icons.qr_code_2_rounded,
                        ),
                  label: Text(
                    _isSubmitting
                        ? 'Saving...'
                        : _isEditing
                            ? 'Save changes'
                            : 'Save vehicle and create QR',
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      );

  Future<void> _save() async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isSubmitting = true);
    try {
      final saved = _isEditing
          ? await _api.updateVehicle(
              widget.vehicle!.id,
              make: _makeController.text.trim(),
              model: _modelController.text.trim(),
              year: int.parse(_yearController.text),
              color: _colorController.text.trim(),
              plate: _plateController.text.trim(),
            )
          : await _api.createVehicle(
              make: _makeController.text.trim(),
              model: _modelController.text.trim(),
              year: int.parse(_yearController.text),
              color: _colorController.text.trim(),
              plate: _plateController.text.trim(),
            );
      if (!mounted) return;
      if (_isEditing) {
        Navigator.of(context).pop(saved.toAppVehicle());
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Vehicle added successfully.')),
        );
        Navigator.of(context).pop(true);
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }
}

class VehicleCard extends StatelessWidget {
  const VehicleCard({super.key, required this.vehicle, required this.onTap});

  final Vehicle vehicle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.directions_car_filled_rounded,
                        color: AppColors.blue,
                        size: 27,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            vehicle.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            vehicle.description,
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded,
                        color: AppColors.muted),
                  ],
                ),
                const Divider(height: 24),
                Row(
                  children: [
                    const Icon(
                      Icons.qr_code_2_rounded,
                      size: 18,
                      color: AppColors.blue,
                    ),
                    const SizedBox(width: 7),
                    const Expanded(
                      child: Text(
                        'Secure QR code',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: onTap,
                      child: const Text('View QR'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
}

class SecureVehicleQrCode extends StatelessWidget {
  const SecureVehicleQrCode({super.key, required this.token});

  final String token;

  @override
  Widget build(BuildContext context) => QrImageView(
        data: token,
        version: QrVersions.auto,
        size: 210,
        backgroundColor: Colors.white,
      );
}

class VehicleDetailsScreen extends StatefulWidget {
  const VehicleDetailsScreen({
    super.key,
    required this.vehicle,
    this.api,
    this.messageApi,
    this.messageVehicleToken,
    this.showOwnerControls = true,
  });

  final Vehicle vehicle;
  final VehicleApiService? api;
  final MessageApiService? messageApi;
  final String? messageVehicleToken;
  final bool showOwnerControls;

  @override
  State<VehicleDetailsScreen> createState() => _VehicleDetailsScreenState();
}

class _VehicleDetailsScreenState extends State<VehicleDetailsScreen> {
  // Browser timers overflow above 2^31-1 milliseconds (~24.8 days).
  static const _maxQrExpiryTimerDelay = Duration(days: 24);

  late Vehicle _vehicle;
  bool _isDeleting = false;
  bool _isQrLoading = false;
  String? _qrError;
  ApiQrToken? _qrToken;
  Timer? _qrExpiryTimer;

  @override
  void initState() {
    super.initState();
    _vehicle = widget.showOwnerControls
        ? widget.vehicle
        : Vehicle(
            id: widget.vehicle.id,
            make: widget.vehicle.make,
            model: widget.vehicle.model,
            year: widget.vehicle.year,
            color: widget.vehicle.color,
            plate: '',
          );
    if (widget.showOwnerControls) {
      _loadQrToken();
    }
  }

  @override
  void dispose() {
    _qrExpiryTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Vehicle details')),
        body: PageBody(
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.directions_car_filled_rounded,
                    color: AppColors.blue,
                    size: 42,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _vehicle.name,
                          style: const TextStyle(
                            color: AppColors.navy,
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(_vehicle.description),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (widget.showOwnerControls) ...[
              const SectionTitle(title: 'Vehicle QR code'),
              const SizedBox(height: 6),
              _buildQrCard(context),
              const SizedBox(height: 18),
            ],
            if (widget.showOwnerControls && widget.api != null) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _editVehicle,
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Edit vehicle'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isDeleting ? null : _deleteVehicle,
                      icon: _isDeleting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.delete_outline_rounded),
                      label: Text(_isDeleting ? 'Deleting...' : 'Delete'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ServiceBuilder(
                builder: (context, service) => Card(
                  child: SwitchListTile(
                    value: service.locationSharingEnabled,
                    onChanged: service.setLocationSharing,
                    secondary: const Icon(Icons.location_on_outlined),
                    title: const Text('Live location sharing'),
                    subtitle: const Text(
                      'Local preference only; no GPS data is collected.',
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (!widget.showOwnerControls) ...[
              FilledButton.icon(
                onPressed: _openMessageComposer,
                icon: const Icon(Icons.message_outlined),
                label: const Text('Send an anonymous message'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _openComplaintComposer,
                icon: const Icon(Icons.flag_outlined),
                label: const Text('Report a vehicle issue'),
              ),
            ],
          ],
        ),
      );

  void _openMessageComposer() {
    final api = widget.messageApi;
    final vehicleToken = widget.messageVehicleToken;
    if (api == null || vehicleToken == null || vehicleToken.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('A verified QR code is required to send a message.'),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SendAnonymousMessageScreen(
          vehicle: _vehicle,
          vehicleToken: vehicleToken,
          api: api,
        ),
      ),
    );
  }

  void _openComplaintComposer() {
    final api = widget.messageApi;
    final vehicleToken = widget.messageVehicleToken;
    if (api == null || vehicleToken == null || vehicleToken.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('A verified QR code is required to submit a report.'),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SubmitComplaintScreen(
          vehicle: _vehicle,
          vehicleToken: vehicleToken,
          api: api,
        ),
      ),
    );
  }

  Future<void> _editVehicle() async {
    final updated = await Navigator.of(context).push<Vehicle>(
      MaterialPageRoute<Vehicle>(
        builder: (_) => AddVehicleScreen(
          api: widget.api!,
          vehicle: _vehicle,
        ),
      ),
    );
    if (!mounted || updated == null) return;
    setState(() => _vehicle = updated);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Vehicle updated successfully.')),
    );
  }

  Widget _buildQrCard(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              if (_isQrLoading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 12),
                      Text('Preparing secure QR code...'),
                    ],
                  ),
                )
              else if (_qrError != null)
                Column(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: Colors.red,
                      size: 36,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _qrError!,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _loadQrToken,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Try again'),
                    ),
                  ],
                )
              else if (_qrToken != null)
                Column(
                  children: [
                    SecureVehicleQrCode(token: _qrToken!.token),
                    const SizedBox(height: 8),
                    Text(
                      'Expires ${_formatExpiry(_qrToken!.expiresAt)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _shareQr(context),
                            icon: const Icon(Icons.share_outlined),
                            label: const Text('Share QR'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: () => _saveQr(context),
                            icon: const Icon(Icons.download_outlined),
                            label: const Text('Save QR'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: _confirmQrRefresh,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Refresh secure QR'),
                    ),
                  ],
                )
              else
                const Text('A secure QR code is not available.'),
            ],
          ),
        ),
      );

  Future<void> _loadQrToken() async {
    if (_isQrLoading) return;
    final api = widget.api;
    if (api == null) {
      setState(() => _qrError = 'Secure QR service is unavailable.');
      return;
    }
    _qrExpiryTimer?.cancel();
    setState(() {
      _isQrLoading = true;
      _qrError = null;
      _qrToken = null;
    });
    try {
      final token = await api.issueQrToken(_vehicle.id);
      if (!mounted) return;
      if (token.token.trim().isEmpty ||
          !token.expiresAt.isAfter(DateTime.now())) {
        throw const ApiException(
          code: 'INVALID_RESPONSE',
          message: 'The server returned an invalid or expired QR token.',
        );
      }
      setState(() => _qrToken = token);
      _scheduleQrExpiry(token);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _qrError = error.message);
    } finally {
      if (mounted) setState(() => _isQrLoading = false);
    }
  }

  void _scheduleQrExpiry(ApiQrToken token) {
    final remaining = token.expiresAt.difference(DateTime.now());
    final delay = remaining < _maxQrExpiryTimerDelay
        ? remaining
        : _maxQrExpiryTimerDelay;
    _qrExpiryTimer = Timer(delay, () {
      if (!mounted || !identical(_qrToken, token)) return;
      if (token.expiresAt.isAfter(DateTime.now())) {
        _scheduleQrExpiry(token);
        return;
      }
      setState(() {
        _qrToken = null;
        _qrError =
            'This QR code has expired. Generate a new one to continue.';
      });
    });
  }

  Future<void> _confirmQrRefresh() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Refresh secure QR?'),
        content: const Text(
          'Issuing a new code revokes the current QR code. Existing copies will stop working.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Refresh'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _loadQrToken();
  }

  String _formatExpiry(DateTime value) {
    final local = value.toLocal();
    return '${local.month}/${local.day}/${local.year}';
  }

  Future<void> _deleteVehicle() async {
    final api = widget.api;
    if (api == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete vehicle?'),
        content: Text('Delete ${_vehicle.name} from your vehicles?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _isDeleting) return;
    setState(() => _isDeleting = true);
    try {
      await api.deleteVehicle(_vehicle.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vehicle deleted successfully.')),
      );
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  Future<File> _createQrImage() async {
    final qrToken = _qrToken;
    if (qrToken == null || !qrToken.expiresAt.isAfter(DateTime.now())) {
      throw StateError('A current secure QR token is not available.');
    }
    final painter = QrPainter(
      data: qrToken.token,
      version: QrVersions.auto,
      gapless: true,
    );
    final imageData = await painter.toImageData(
      1024,
      format: ui.ImageByteFormat.png,
    );
    if (imageData == null) {
      throw StateError('The QR image could not be generated.');
    }

    final directory = await getApplicationDocumentsDirectory();
    final file = File(
      '${directory.path}${Platform.pathSeparator}vehicle_${_vehicle.id}_qr.png',
    );
    return file.writeAsBytes(imageData.buffer.asUint8List(), flush: true);
  }

  Future<void> _saveQr(BuildContext context) async {
    try {
      final file = await _createQrImage();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'QR image saved to app storage: ${file.uri.pathSegments.last}',
          ),
        ),
      );
    } on FileSystemException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Could not save the QR image: ${error.message}')),
      );
    } on MissingPlatformDirectoryException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('App storage is unavailable: ${error.message}')),
      );
    } on PlatformException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'App storage is unavailable: ${error.message ?? error.code}',
          ),
        ),
      );
    } on MissingPluginException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('App storage is unavailable: $error')),
      );
    } on StateError catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  Future<void> _shareQr(BuildContext context) async {
    try {
      final file = await _createQrImage();
      if (!context.mounted) return;
      await Share.shareXFiles(
        [XFile(file.path)],
        subject: 'Vehicle QR code',
        text: 'Smart Vehicle QR for ${_vehicle.name}.',
      );
    } on FileSystemException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Could not prepare the QR image: ${error.message}')),
      );
    } on MissingPlatformDirectoryException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('App storage is unavailable: ${error.message}')),
      );
    } on PlatformException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not open the share sheet: ${error.message ?? error.code}',
          ),
        ),
      );
    } on MissingPluginException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Sharing is unavailable: $error')),
      );
    } on StateError catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }
}

String? _boundedRequiredValidator(
  String? value, {
  required int minimum,
  required int maximum,
  required String label,
}) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return '$label is required';
  if (text.length < minimum || text.length > maximum) {
    return '$label must be between $minimum and $maximum characters';
  }
  return null;
}

String? _plateValidator(String? value) {
  final plate = value?.trim() ?? '';
  if (plate.length < 3 || plate.length > 20) {
    return 'Enter a plate number between 3 and 20 characters';
  }
  if (!RegExp(r'^[A-Za-z0-9 -]+$').hasMatch(plate)) {
    return 'Use only letters, numbers, spaces, and hyphens';
  }
  return null;
}
