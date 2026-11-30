import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../constants/app_theme.dart';
import '../services/api/api_exception.dart';
import '../services/api/message_api_service.dart';
import '../services/api/qr_api_service.dart';
import '../widgets/app_widgets.dart';
import 'vehicle_screens.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({
    super.key,
    required this.api,
    required this.messageApi,
  });

  final QrApiService api;
  final MessageApiService messageApi;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  late final MobileScannerController _controller;
  bool _processingCode = false;
  bool _isLookingUp = false;
  String? _cameraError;

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController(
      autoStart: false,
      detectionSpeed: DetectionSpeed.noDuplicates,
      formats: const [BarcodeFormat.qrCode],
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageBody(
        children: [
          const Greeting(
            name: 'Scan a vehicle',
            subtitle:
                'Scan a secure vehicle QR code to view its public contact card.',
          ),
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: SizedBox(
              height: 340,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MobileScanner(
                    controller: _controller,
                    onDetect: _onDetect,
                    errorBuilder: (context, error) => _ScannerError(
                      error: error,
                      onRetry: _startScanner,
                    ),
                    placeholderBuilder: (context) => const ColoredBox(
                      color: AppColors.navy,
                      child: Center(
                        child: Icon(
                          Icons.qr_code_scanner_rounded,
                          color: Colors.white54,
                          size: 96,
                        ),
                      ),
                    ),
                  ),
                  IgnorePointer(
                    child: Center(
                      child: Container(
                        width: 230,
                        height: 230,
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: const Color(0xFF60A5FA),
                            width: 3,
                          ),
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 14,
                    right: 14,
                    child: ValueListenableBuilder(
                      valueListenable: _controller,
                      builder: (context, state, _) => IconButton.filledTonal(
                        tooltip: 'Toggle flashlight',
                        onPressed: state.isRunning
                            ? () => _controller.toggleTorch()
                            : null,
                        icon: Icon(
                          state.torchState == TorchState.on
                              ? Icons.flash_on_rounded
                              : Icons.flash_off_rounded,
                        ),
                      ),
                    ),
                  ),
                  ValueListenableBuilder(
                    valueListenable: _controller,
                    builder: (context, state, _) {
                      if (state.isRunning || state.isStarting) {
                        return const SizedBox.shrink();
                      }
                      return Positioned(
                        left: 18,
                        right: 18,
                        bottom: 18,
                        child: FilledButton.icon(
                          onPressed: _startScanner,
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('Start camera scanner'),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          if (_cameraError != null) ...[
            const SizedBox(height: 12),
            InfoBanner(text: _cameraError!, warning: true),
          ],
          if (_isLookingUp) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            const Center(child: Text('Checking secure QR code...')),
          ],
          const SizedBox(height: 14),
          const InfoBanner(
            text:
                'Secure vehicle QR codes do not expire. Scanning shows public vehicle details and the owner phone number, when provided.',
          ),
        ],
      );

  Future<void> _startScanner() async {
    setState(() => _cameraError = null);
    try {
      await _controller.start();
    } on MobileScannerException catch (error) {
      if (!mounted) return;
      setState(() {
        _cameraError = error.errorCode ==
                MobileScannerErrorCode.permissionDenied
            ? 'Camera access was denied. Allow camera access in your device settings, then try again.'
            : 'Could not start the camera: ${error.toString()}';
      });
    }
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_processingCode) return;
    final value = capture.barcodes
        .map((barcode) => barcode.rawValue)
        .whereType<String>()
        .firstWhere((rawValue) => rawValue.isNotEmpty, orElse: () => '');
    if (value.isEmpty) return;

    _processingCode = true;
    try {
      await _controller.stop();
    } on MobileScannerException catch (error) {
      if (!mounted) return;
      setState(() => _cameraError = 'Could not stop the camera: $error');
      _processingCode = false;
      return;
    }
    if (!mounted) {
      _processingCode = false;
      return;
    }
    final token = _extractToken(value);
    if (token == null) {
      setState(() {
        _cameraError =
            'This QR code is malformed or is not a secure vehicle code.';
        _isLookingUp = false;
      });
      _processingCode = false;
      return;
    }
    setState(() {
      _cameraError = null;
      _isLookingUp = true;
    });
    try {
      final apiVehicle = await widget.api.validate(token);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => VehicleDetailsScreen(
            vehicle: apiVehicle.toAppVehicle(),
            ownerPhone: apiVehicle.ownerPhone,
            showOwnerControls: false,
            messageApi: widget.messageApi,
            messageVehicleToken: token,
          ),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _cameraError = _lookupErrorMessage(error));
    } finally {
      _processingCode = false;
      if (mounted) setState(() => _isLookingUp = false);
    }
  }

  String? _extractToken(String payload) {
    final token = payload.trim();
    if (token.length < 20 || token.length > 2048) return null;
    final parts = token.split('.');
    if (parts.length != 3 || parts.any((part) => part.isEmpty)) return null;
    return token;
  }

  String _lookupErrorMessage(ApiException error) {
    if (error.code == 'NETWORK_ERROR' || error.code == 'REQUEST_TIMEOUT') {
      return 'Could not verify this QR code. Check your connection and try again.';
    }
    if (error.statusCode == 400) return 'This QR code is malformed.';
    if (error.statusCode == 401) {
      return 'This QR code is invalid or revoked.';
    }
    if (error.statusCode != null && error.statusCode! >= 500) {
      return 'The QR lookup service is unavailable. Try again later.';
    }
    return error.message;
  }
}

class _ScannerError extends StatelessWidget {
  const _ScannerError({required this.error, required this.onRetry});

  final MobileScannerException error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: AppColors.navy,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.no_photography_outlined,
                    color: Colors.white, size: 42),
                const SizedBox(height: 10),
                Text(
                  error.errorCode == MobileScannerErrorCode.permissionDenied
                      ? 'Camera permission is required'
                      : 'Camera scanner unavailable',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Allow camera access to scan a vehicle QR code.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: onRetry,
                  child: const Text('Try camera again'),
                ),
              ],
            ),
          ),
        ),
      );
}
