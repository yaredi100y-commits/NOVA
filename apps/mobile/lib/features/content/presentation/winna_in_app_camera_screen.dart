import 'dart:io';

import 'package:camera/camera.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

class WinnaInAppCameraScreen extends StatefulWidget {
  const WinnaInAppCameraScreen({super.key});

  @override
  State<WinnaInAppCameraScreen> createState() => _WinnaInAppCameraScreenState();
}

class _WinnaInAppCameraScreenState extends State<WinnaInAppCameraScreen> {
  static const _blue = Color(0xFF20BFFF);
  static const _navy = Color(0xFF14243A);
  static const _canvas = Color(0xFFF4F7FB);

  CameraController? _controller;
  bool _initializing = true;
  bool _recording = false;
  bool _takingPhoto = false;
  bool _videoMode = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }

  Future<void> _initializeCamera({
    CameraLensDirection direction = CameraLensDirection.back,
  }) async {
    setState(() {
      _initializing = true;
      _error = null;
    });
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw Exception('No camera is available on this device.');
      final selected = cameras.firstWhere(
        (camera) => camera.lensDirection == direction,
        orElse: () => cameras.first,
      );
      final previous = _controller;
      _controller = null;
      if (previous != null) await previous.dispose();
      final controller = CameraController(
        selected,
        ResolutionPreset.high,
        enableAudio: true,
      );
      _controller = controller;
      await controller.initialize();
      if (!mounted) return;
      setState(() => _initializing = false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _error = 'Camera could not start. Check camera and microphone permissions. $error';
      });
    }
  }

  Future<void> _switchCamera() async {
    final current = _controller?.description.lensDirection;
    await _initializeCamera(
      direction: current == CameraLensDirection.front
          ? CameraLensDirection.back
          : CameraLensDirection.front,
    );
  }

  Future<void> _pickFromGallery() async {
    if (_recording || _takingPhoto) return;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.media,
        allowMultiple: false,
        withData: false,
      );
      if (!mounted || result == null || result.files.isEmpty) return;
      Navigator.of(context).pop(result.files.single);
    } catch (error) {
      if (mounted) _showError('Could not open gallery: $error');
    }
  }

  Future<void> _capturePhoto() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized ||
        _takingPhoto || _recording) return;
    setState(() => _takingPhoto = true);
    try {
      final image = await controller.takePicture();
      final file = File(image.path);
      final result = PlatformFile(
        name: image.name,
        path: image.path,
        size: await file.length(),
      );
      if (mounted) Navigator.of(context).pop(result);
    } catch (error) {
      if (mounted) _showError('Could not take photo: $error');
    } finally {
      if (mounted) setState(() => _takingPhoto = false);
    }
  }

  Future<void> _toggleRecording() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _takingPhoto) return;
    try {
      if (!_recording) {
        await controller.prepareForVideoRecording();
        await controller.startVideoRecording();
        if (mounted) setState(() => _recording = true);
      } else {
        final video = await controller.stopVideoRecording();
        if (mounted) setState(() => _recording = false);
        final file = File(video.path);
        final result = PlatformFile(
          name: video.name,
          path: video.path,
          size: await file.length(),
        );
        if (mounted) Navigator.of(context).pop(result);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _recording = false);
        _showError('Could not record video: $error');
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: _canvas,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _navy,
        elevation: 0,
        titleSpacing: 20,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('WINNA', style: TextStyle(
              color: _navy, fontWeight: FontWeight.w900,
              letterSpacing: 1.2, fontSize: 17,
            )),
            Text('Create your moment', style: TextStyle(
              color: Color(0xFF718096), fontSize: 11,
              fontWeight: FontWeight.w500,
            )),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Switch camera',
            onPressed: _initializing || _recording ? null : _switchCamera,
            icon: const Icon(Icons.flip_camera_ios_rounded, color: _navy),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    width: double.infinity,
                    color: _navy,
                    child: Center(
                      child: _initializing
                          ? const CircularProgressIndicator(color: _blue)
                          : _error != null
                              ? Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.camera_alt_outlined,
                                          color: Colors.white70, size: 42),
                                      const SizedBox(height: 14),
                                      Text(_error!, textAlign: TextAlign.center,
                                          style: const TextStyle(color: Colors.white)),
                                      const SizedBox(height: 16),
                                      FilledButton(
                                        onPressed: _initializeCamera,
                                        style: FilledButton.styleFrom(
                                          backgroundColor: _blue,
                                          foregroundColor: Colors.white,
                                        ),
                                        child: const Text('Try again'),
                                      ),
                                    ],
                                  ),
                                )
                              : controller != null && controller.value.isInitialized
                                  ? CameraPreview(controller)
                                  : const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            ),
            if (_error == null) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _modeChip('Video', true),
                    const SizedBox(width: 10),
                    _modeChip('Photo', false),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Row(
                  children: [
                    SizedBox(
                      width: 52,
                      child: _recording
                          ? const SizedBox.shrink()
                          : IconButton(
                              key: const ValueKey('camera_open_gallery'),
                              tooltip: 'Open gallery',
                              onPressed: _initializing ? null : _pickFromGallery,
                              icon: const Icon(
                                Icons.photo_library_outlined,
                                color: _blue,
                                size: 27,
                              ),
                            ),
                    ),
                    Expanded(
                      child: Center(
                        child: GestureDetector(
                          onTap: _initializing || _takingPhoto
                              ? null
                              : (_videoMode ? _toggleRecording : _capturePhoto),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            width: _recording ? 76 : 68,
                            height: _recording ? 76 : 68,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _recording ? const Color(0xFFE5484D) : _blue,
                              border: Border.all(color: Colors.white, width: 5),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x2220BFFF),
                                  blurRadius: 16,
                                  offset: Offset(0, 5),
                                ),
                              ],
                            ),
                            child: Icon(
                              _videoMode
                                  ? (_recording ? Icons.stop_rounded : Icons.videocam_rounded)
                                  : Icons.camera_alt_rounded,
                              color: Colors.white,
                              size: 29,
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 52,
                      child: _recording
                          ? const Icon(Icons.fiber_manual_record,
                              color: Color(0xFFE5484D), size: 13)
                          : const Icon(Icons.flash_off_rounded,
                              color: Color(0xFF9AA7B7), size: 22),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _modeChip(String label, bool video) {
    final selected = _videoMode == video;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: _recording ? null : (_) => setState(() => _videoMode = video),
      selectedColor: _blue,
      backgroundColor: Colors.white,
      side: BorderSide(
        color: selected ? _blue : const Color(0xFFDCE5EF),
      ),
      labelStyle: TextStyle(
        color: selected ? Colors.white : _navy,
        fontWeight: FontWeight.w700,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    );
  }
}
