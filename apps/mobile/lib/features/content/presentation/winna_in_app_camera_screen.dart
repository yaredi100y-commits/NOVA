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

  Future<void> _initializeCamera({CameraLensDirection direction = CameraLensDirection.back}) async {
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

  Future<void> _capturePhoto() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _takingPhoto || _recording) return;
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
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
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
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Create'),
        actions: [
          IconButton(
            tooltip: 'Switch camera',
            onPressed: _initializing || _recording ? null : _switchCamera,
            icon: const Icon(Icons.flip_camera_ios_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: _initializing
                    ? const CircularProgressIndicator(color: Color(0xFF20BFFF))
                    : _error != null
                        ? Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(_error!, textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white)),
                          )
                        : controller != null && controller.value.isInitialized
                            ? AspectRatio(
                                aspectRatio: controller.value.aspectRatio,
                                child: CameraPreview(controller),
                              )
                            : const SizedBox.shrink(),
              ),
            ),
            if (_error == null) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ChoiceChip(
                      label: const Text('Video'),
                      selected: _videoMode,
                      onSelected: _recording ? null : (_) => setState(() => _videoMode = true),
                    ),
                    const SizedBox(width: 12),
                    ChoiceChip(
                      label: const Text('Photo'),
                      selected: !_videoMode,
                      onSelected: _recording ? null : (_) => setState(() => _videoMode = false),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 26),
                child: GestureDetector(
                  onTap: _initializing ? null : (_videoMode ? _toggleRecording : _capturePhoto),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: _recording ? 76 : 68,
                    height: _recording ? 76 : 68,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _recording ? Colors.red : Colors.white,
                      border: Border.all(color: Colors.white70, width: 5),
                    ),
                    child: Icon(
                      _videoMode
                          ? (_recording ? Icons.stop_rounded : Icons.videocam_rounded)
                          : Icons.camera_alt_rounded,
                      color: _recording ? Colors.white : Colors.black87,
                      size: 30,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
