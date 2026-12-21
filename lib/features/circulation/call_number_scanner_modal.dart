import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:library_app/core/models/library_models.dart';
import 'package:library_app/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Camera scanner dialog that reads a printed call number label via OCR.
class CallNumberScannerModal extends StatefulWidget {
  const CallNumberScannerModal({super.key});

  /// Opens the scanner modal and returns the scanned call number, or `null` if cancelled.
  static Future<String?> scan(BuildContext context) {
    return showDialog<String>(
      context: context,
      builder: (_) => const CallNumberScannerModal(),
    );
  }

  @override
  State<CallNumberScannerModal> createState() => _CallNumberScannerModalState();
}

class _CallNumberScannerModalState extends State<CallNumberScannerModal> {
  final _manualCtrl = TextEditingController();
  CameraController? _camera;
  TextRecognizer? _recognizer;
  InputImageRotation? _rotation;
  bool _busy = false;
  bool _handled = false;
  String? _error;
  String _status = 'Starting camera...';

  @override
  void initState() {
    super.initState();
    _startCamera();
  }

  Future<void> _startCamera() async {
    if (kIsWeb) {
      setState(() => _error = 'OCR scanning is only available on Android and iOS');
      return;
    }
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw CameraException('noCamera', 'No camera found');
      }
      final camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        camera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: defaultTargetPlatform == TargetPlatform.android
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      final rotation = InputImageRotationValue.fromRawValue(
        camera.sensorOrientation,
      );
      if (!controller.supportsImageStreaming() || rotation == null) {
        await controller.dispose();
        throw CameraException(
          'unsupported',
          'Camera image streaming is not supported on this device',
        );
      }
      _recognizer = TextRecognizer(script: TextRecognitionScript.latin);
      _rotation = rotation;
      await controller.startImageStream(_onImage);
      if (!mounted) {
        await controller.stopImageStream();
        await controller.dispose();
        return;
      }
      setState(() {
        _camera = controller;
        _status = 'Searching for a call number...';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is CameraException ? (e.description ?? e.code) : e.toString();
      });
    }
  }

  Future<void> _onImage(CameraImage image) async {
    final recognizer = _recognizer;
    final rotation = _rotation;
    if (_busy || _handled || recognizer == null || rotation == null) return;
    if (image.planes.isEmpty) return;
    final format = switch (image.format.group) {
      ImageFormatGroup.nv21 => InputImageFormat.nv21,
      ImageFormatGroup.bgra8888 => InputImageFormat.bgra8888,
      ImageFormatGroup.yuv420 => InputImageFormat.yuv420,
      _ => null,
    };
    if (format == null) return;
    final plane = image.planes.first;
    _busy = true;
    try {
      final input = InputImage.fromBytes(
        bytes: plane.bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: format,
          bytesPerRow: plane.bytesPerRow,
        ),
      );
      final result = await recognizer.processImage(input);
      String? candidate;
      for (final block in result.blocks) {
        candidate = extractCallNumber(block.text);
        if (candidate != null) break;
      }
      candidate ??= extractCallNumber(result.text);
      if (candidate != null && !_handled && mounted) {
        _handled = true;
        Navigator.of(context).pop(candidate);
        return;
      }
      final text = result.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      final status =
          text.isEmpty ? 'Searching for a call number...' : 'Reading: $text';
      if (mounted && status != _status) setState(() => _status = status);
    } catch (e) {
      final status = 'Scan error: $e';
      if (mounted && status != _status) setState(() => _status = status);
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    final camera = _camera;
    if (camera != null) {
      unawaited(() async {
        try {
          await camera.stopImageStream();
        } catch (_) {}
        await camera.dispose();
      }());
    }
    _recognizer?.close();
    _manualCtrl.dispose();
    super.dispose();
  }

  void _submitManual() {
    final value = _manualCtrl.text.trim();
    if (value.isEmpty) return;
    _handled = true;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 520),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Scan Copy Label',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close scanner',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Fill the frame with the printed call number label, or enter the call number below.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: _buildCameraArea(theme),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _status,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _manualCtrl,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Enter call number manually',
                        hintText: 'e.g. QA76.76 .M37 C.2',
                      ),
                      onSubmitted: (_) => _submitManual(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _submitManual,
                    child: const Text('Use'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCameraArea(ThemeData theme) {
    final camera = _camera;
    if (_error != null) {
      return Container(
        color: AppTheme.background,
        padding: const EdgeInsets.all(20),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.videocam_off_outlined,
              size: 40,
              color: AppTheme.error,
            ),
            const SizedBox(height: 12),
            Text(
              'Camera unavailable: $_error',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Use the field below to enter the call number manually.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      );
    }
    if (camera == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return CameraPreview(camera);
  }
}
