import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'winna_in_app_camera_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';
import 'package:image/image.dart' as img;

import '../../../core/network/winna_api_config.dart';

class WinnaVideoUploadScreen extends StatefulWidget {
  const WinnaVideoUploadScreen({super.key, this.initialFile});

  final PlatformFile? initialFile;

  @override
  State<WinnaVideoUploadScreen> createState() => _WinnaVideoUploadScreenState();
}

class _WinnaVideoUploadScreenState extends State<WinnaVideoUploadScreen> {
  @override
  void initState() {
    super.initState();
    final initial = widget.initialFile;
    if (initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _useSelectedFile(initial);
      });
    }
  }

  static const _blue = Color(0xFF20BFFF);
  final _caption = TextEditingController();
  final _storage = const FlutterSecureStorage();
  final _client = http.Client();
  PlatformFile? _file;
  VideoPlayerController? _previewController;
  String? _previewError;
  bool _previewMuted = true;
  String _visibility = 'PUBLIC';
  String _publishAs = 'WATCH';
  String _storyExpiry = 'ONE_DAY';
  String _stage = 'Choose a photo or video to get started';
  bool _busy = false;
  bool _showPostDetails = false;
  bool _imageBusy = false;
  double _trimStartSeconds = 0;
  double _trimEndSeconds = 0;

  String get _base => WinnaApiConfig.baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
  Uri _uri(String path) => Uri.parse(_base + '/api/v1/' + path);

  Future<void> _pick() async {
    if (_busy) return;
    final source = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 42, height: 4,
                decoration: BoxDecoration(color: Colors.black12,
                  borderRadius: BorderRadius.circular(8))),
              const SizedBox(height: 18),
              const Text('Add media', style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0x1F20BFFF),
                  child: Icon(Icons.camera_alt_rounded, color: _blue)),
                title: const Text('Camera'),
                subtitle: const Text('Take a photo or record a video'),
                onTap: () => Navigator.pop(sheetContext, 'camera'),
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0x1F20BFFF),
                  child: Icon(Icons.photo_library_outlined, color: _blue)),
                title: const Text('Gallery'),
                subtitle: const Text('Choose an existing photo or video'),
                onTap: () => Navigator.pop(sheetContext, 'gallery'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || source == null) return;
    if (source == 'camera') {
      final captured = await Navigator.of(context).push<PlatformFile>(
        MaterialPageRoute<PlatformFile>(
          builder: (_) => const WinnaInAppCameraScreen(),
        ),
      );
      if (captured != null) await _useSelectedFile(captured);
      return;
    }
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.media, allowMultiple: false, withData: false,
      );
      if (!mounted || result == null || result.files.isEmpty) return;
      await _useSelectedFile(result.files.single);
    } catch (error) {
      _message('Could not select media: ' + error.toString());
    }
  }

  Future<void> _useSelectedFile(PlatformFile file) async {
    final ext = file.extension?.toLowerCase();
    if (!['mp4', 'webm', 'jpg', 'jpeg', 'png', 'webp'].contains(ext)) {
      _message('Choose an MP4, WebM, JPG, PNG or WebP file.');
      return;
    }
    if (file.size < 1 || file.size > 500 * 1024 * 1024 ||
        file.path == null || file.path!.isEmpty) {
      _message('The selected media must be accessible and no larger than 500 MB.');
      return;
    }
    setState(() {
      _file = file;
      _previewError = null;
      _trimStartSeconds = 0;
      _trimEndSeconds = 0;
      _stage = 'Ready to edit';
    });
    if (_isVideo(file)) {
      await _loadPreview(file);
    } else {
      final previous = _previewController;
      _previewController = null;
      if (previous != null) await previous.dispose();
    }
  }

  Future<void> _transformImage({required bool cropSquare}) async {
    final selected = _file;
    if (selected == null || _isVideo(selected) || _imageBusy || _busy) return;
    setState(() => _imageBusy = true);
    try {
      final bytes = await File(selected.path!).readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) throw Exception('This image format could not be edited.');
      final img.Image edited;
      if (cropSquare) {
        final side = decoded.width < decoded.height ? decoded.width : decoded.height;
        edited = img.copyCrop(decoded,
          x: (decoded.width - side) ~/ 2,
          y: (decoded.height - side) ~/ 2,
          width: side, height: side);
      } else {
        edited = img.copyRotate(decoded, angle: 90);
      }
      final output = img.encodeJpg(edited, quality: 92);
      final directory = await Directory.systemTemp.createTemp('winna_editor_');
      final name = selected.name.replaceAll(RegExp(r'\.[^.]+
  String _mimeType(PlatformFile file) {
    switch (file.extension?.toLowerCase()) {
      case 'webm': return 'video/webm';
      case 'jpg':
      case 'jpeg': return 'image/jpeg';
      case 'png': return 'image/png';
      case 'webp': return 'image/webp';
      default: return 'video/mp4';
    }
  }

  Future<void> _loadPreview(PlatformFile file) async {
    final previous = _previewController;
    _previewController = null;
    if (previous != null) await previous.dispose();
    if (!mounted || file.path == null) return;

    final controller = VideoPlayerController.file(File(file.path!));
    _previewController = controller;
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(_previewMuted ? 0 : 1);
      await controller.pause();
      if (mounted && identical(_previewController, controller)) {
        final seconds = controller.value.duration.inMilliseconds / 1000;
        setState(() {
          _previewError = null;
          _trimStartSeconds = 0;
          _trimEndSeconds = seconds;
        });
      }
    } catch (_) {
      await controller.dispose();
      if (identical(_previewController, controller)) {
        _previewController = null;
      }
      if (mounted) setState(() => _previewError = 'Preview is unavailable for this video.');
    }
  }

  String _formatPreviewTime(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = duration.inHours;
    return hours > 0
        ? '$hours:$minutes:$seconds'
        : '$minutes:$seconds';
  }

  Future<void> _togglePreviewSound() async {
    final controller = _previewController;
    if (controller == null || !controller.value.isInitialized || _busy) return;
    final nextMuted = !_previewMuted;
    await controller.setVolume(nextMuted ? 0 : 1);
    if (mounted) setState(() => _previewMuted = nextMuted);
  }

  Map<String, dynamic> _decode(String body) {
    final value = body.isEmpty ? <String, dynamic>{} : jsonDecode(body);
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid server response.');
    }
    return value;
  }

  String _error(Map<String, dynamic> value) {
    final message = value['message'];
    return message is List ? message.join(', ') : (message?.toString() ?? 'Request failed.');
  }

  Future<Map<String, dynamic>> _request(
    String method, String path, String token, [Map<String, dynamic>? body]
  ) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      'Authorization': 'Bearer ' + token,
      if (body != null) 'Content-Type': 'application/json',
    };
    final uri = _uri(path);
    final response = method == 'GET'
        ? await _client.get(uri, headers: headers).timeout(const Duration(seconds: 25))
        : await _client.post(uri, headers: headers,
            body: body == null ? null : jsonEncode(body))
            .timeout(const Duration(seconds: 30));
    final data = _decode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_error(data));
    }
    return data;
  }

  Future<void> _sendFile(File file, Uri uri, Map<String, String> headers, int size) async {
    final request = http.StreamedRequest('PUT', uri)
      ..headers.addAll(headers)
      ..contentLength = size;
    final responseFuture = _client.send(request).timeout(const Duration(minutes: 15));
    await request.sink.addStream(file.openRead());
    await request.sink.close();
    final response = await responseFuture;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Storage upload failed (HTTP ' + response.statusCode.toString() + ').');
    }
  }

  Future<void> _waitReady(String id, String token) async {
    for (var i = 0; i < 180; i++) {
      await Future<void>.delayed(const Duration(seconds: 5));
      if (!mounted) throw Exception('Upload screen was closed.');
      final status = await _request('GET', 'media/' + Uri.encodeComponent(id), token);
      final value = status['status']?.toString().toUpperCase();
      if (value == 'READY') return;
      if (value == 'REJECTED' || value == 'FAILED') {
        throw Exception('Video processing was not approved. Please choose another video.');
      }
      if (mounted) setState(() => _stage = value == 'PROCESSING'
          ? 'Checking and processing video…'
          : 'Waiting for secure video processing…');
    }
    throw Exception('Video processing is taking longer than expected.');
  }

  Future<void> _publish() async {
    final selected = _file;
    if (_busy || selected == null) return;
    if (_base.isEmpty) {
      _message('WINNA server is not connected yet.');
      return;
    }
    setState(() {
      _busy = true;
      _stage = 'Preparing secure upload…';
    });
    try {
      final token = await _storage.read(key: 'winna_access_token');
      if (token == null || token.isEmpty) throw Exception('Please sign in again.');
      final file = File(selected.path!);
      if (!await file.exists()) throw Exception('The selected video is unavailable.');
      final size = await file.length();
      final mime = _mimeType(selected);

      final previewDuration = _previewController?.value.isInitialized == true
          ? _previewController!.value.duration.inMilliseconds / 1000
          : 0.0;
      final hasVideoTrim = _isVideo(selected) &&
          previewDuration >= 1 &&
          (_trimStartSeconds > 0.01 || _trimEndSeconds < previewDuration - 0.5);
      final created = await _request('POST', 'media/uploads', token, {
        'purpose': 'CONTENT',
        'mimeType': mime,
        'sizeBytes': size,
        'filename': selected.name,
        if (hasVideoTrim) 'trimStartSeconds': (_trimStartSeconds * 1000).round() / 1000,
        if (hasVideoTrim) 'trimEndSeconds': (_trimEndSeconds * 1000).round() / 1000,
      });
      final asset = created['asset'];
      final rawHeaders = created['requiredHeaders'];
      if (asset is! Map || rawHeaders is! Map) {
        throw const FormatException('Upload instructions are incomplete.');
      }
      final id = asset['id']?.toString() ?? '';
      final objectKey = asset['objectKey']?.toString() ?? '';
      final uploadUrl = created['uploadUrl']?.toString() ?? '';
      if (id.isEmpty || objectKey.isEmpty || uploadUrl.isEmpty) {
        throw const FormatException('The server did not return the upload object key.');
      }
      final headers = rawHeaders.map((key, value) =>
          MapEntry(key.toString(), value.toString()));
      if (mounted) setState(() => _stage = 'Uploading media securely…');
      await _sendFile(file, Uri.parse(uploadUrl), headers, size);

      if (mounted) setState(() => _stage = 'Confirming upload…');
      await _request('POST', 'media/uploads/' + Uri.encodeComponent(id) + '/complete', token);
      await _waitReady(id, token);

      if (mounted) setState(() => _stage = _publishAs == 'STORY'
          ? 'Publishing Story…' : 'Publishing Post…');
      final caption = _caption.text.trim();
      if (_publishAs == 'STORY') {
        await _request('POST', 'stories', token, {
          'mediaAssetId': id,
          if (caption.isNotEmpty) 'caption': caption,
          'expiry': _storyExpiry,
        });
      } else {
        await _request('POST', 'content', token, {
          'type': _isVideo(selected) ? 'VIDEO' : 'POST',
          'visibility': _visibility,
          if (caption.isNotEmpty) 'body': caption,
          'mediaObjectKey': objectKey,
          'allowComments': true,
          'publish': true,
        });
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() => _stage = 'Upload did not finish');
        _message('Could not publish media: ' + error.toString());
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  void dispose() {
    _previewController?.dispose();
    _caption.dispose();
    _client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        title: Text(_publishAs == 'STORY'
            ? 'Create Story'
            : (_showPostDetails ? 'Post Details' : 'Media Editor')),
        leading: _showPostDetails
            ? IconButton(
                tooltip: 'Back to editor',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: _busy ? null : () => setState(() => _showPostDetails = false),
              )
            : null,
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF14243A),
        elevation: 0,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            InkWell(
              onTap: _busy ? null : _pick,
              borderRadius: BorderRadius.circular(18),
              child: Container(
                height: 180,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFDCE5ED)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(_file == null ? Icons.add_photo_alternate_outlined :
                      (_isVideo(_file!) ? Icons.video_library_outlined : Icons.image_outlined),
                      size: 48, color: _blue),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(file?.name ?? 'Choose a photo or video',
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(height: 6),
                    Text(file == null ? 'Photo or video • Up to 500 MB'
                        : (file.size / (1024 * 1024)).toStringAsFixed(1) + ' MB • Tap to change',
                      style: const TextStyle(color: Colors.black54, fontSize: 12)),
                  ],
                ),
              ),
            ),
            if (file != null && !_isVideo(file)) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 360),
                  color: const Color(0xFFE8EDF3),
                  child: Image.file(
                    File(file.path!),
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const SizedBox(
                      height: 180,
                      child: Center(child: Text('Image preview unavailable')),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: OutlinedButton.icon(
                    onPressed: _busy || _imageBusy
                        ? null : () => _transformImage(cropSquare: true),
                    icon: const Icon(Icons.crop_square_rounded),
                    label: const Text('Crop 1:1'),
                  )),
                  const SizedBox(width: 10),
                  Expanded(child: OutlinedButton.icon(
                    onPressed: _busy || _imageBusy
                        ? null : () => _transformImage(cropSquare: false),
                    icon: const Icon(Icons.rotate_right_rounded),
                    label: const Text('Rotate 90°'),
                  )),
                ],
              ),
              if (_imageBusy)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: LinearProgressIndicator(color: _blue),
                ),
            ],
            if (file != null && _isVideo(file)) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 320),
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(16),
                ),
                clipBehavior: Clip.antiAlias,
                child: _previewController != null &&
                        _previewController!.value.isInitialized
                    ? AspectRatio(
                        aspectRatio: _previewController!.value.aspectRatio,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            VideoPlayer(_previewController!),
                            ValueListenableBuilder<VideoPlayerValue>(
                              valueListenable: _previewController!,
                              builder: (context, value, child) => Stack(
                                children: [
                                  Center(
                                    child: AnimatedOpacity(
                                      opacity: value.isPlaying ? 0.0 : 1.0,
                                      duration: const Duration(milliseconds: 180),
                                      child: IconButton.filled(
                                        onPressed: _busy
                                            ? null
                                            : () => _previewController!.play(),
                                        style: IconButton.styleFrom(
                                          backgroundColor: Colors.black54,
                                          foregroundColor: Colors.white,
                                        ),
                                        iconSize: 38,
                                        icon: const Icon(Icons.play_arrow_rounded),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: 0,
                                    right: 0,
                                    bottom: 0,
                                    child: Container(
                                      padding: const EdgeInsets.fromLTRB(10, 18, 8, 5),
                                      decoration: const BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [Colors.transparent, Colors.black87],
                                        ),
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          VideoProgressIndicator(
                                            _previewController!,
                                            allowScrubbing: !_busy,
                                            colors: const VideoProgressColors(
                                              playedColor: _blue,
                                              bufferedColor: Colors.white38,
                                              backgroundColor: Colors.white24,
                                            ),
                                            padding: const EdgeInsets.symmetric(vertical: 5),
                                          ),
                                          Row(
                                            children: [
                                              Text(
                                                _formatPreviewTime(value.position),
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11,
                                                  fontFeatures: [FontFeature.tabularFigures()],
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              const Text(
                                                '/',
                                                style: TextStyle(color: Colors.white60, fontSize: 11),
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                _formatPreviewTime(value.duration),
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11,
                                                  fontFeatures: [FontFeature.tabularFigures()],
                                                ),
                                              ),
                                              const Spacer(),
                                              IconButton(
                                                visualDensity: VisualDensity.compact,
                                                constraints: const BoxConstraints(
                                                  minWidth: 36, minHeight: 36,
                                                ),
                                                padding: EdgeInsets.zero,
                                                onPressed: _busy ? null : _togglePreviewSound,
                                                color: Colors.white,
                                                icon: Icon(_previewMuted
                                                    ? Icons.volume_off_rounded
                                                    : Icons.volume_up_rounded),
                                                tooltip: _previewMuted ? 'Turn sound on' : 'Mute preview',
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      )
                    : SizedBox(
                        height: 120,
                        child: Center(
                          child: Text(
                            _previewError ?? 'Preparing video preview…',
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ),
                      ),
              ),
            ],
            if (file != null && _isVideo(file) &&
                _previewController?.value.isInitialized == true) ...[
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFDCE5ED)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.content_cut_rounded, color: _blue),
                        SizedBox(width: 8),
                        Text('Trim video', style: TextStyle(
                          color: Color(0xFF14243A), fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Choose the section to publish. The server will export this exact range.',
                      style: TextStyle(color: Colors.black54, fontSize: 12),
                    ),
                    if (_previewController!.value.duration.inSeconds >= 1) ...[
                      RangeSlider(
                        values: RangeValues(
                          _trimStartSeconds.clamp(0.0, _trimEndSeconds - 1).toDouble(),
                          _trimEndSeconds.clamp(_trimStartSeconds + 1,
                            _previewController!.value.duration.inMilliseconds / 1000).toDouble(),
                        ),
                        min: 0,
                        max: _previewController!.value.duration.inMilliseconds / 1000,
                        divisions: _previewController!.value.duration.inSeconds,
                        activeColor: _blue,
                        labels: RangeLabels(
                          _formatPreviewTime(Duration(
                            milliseconds: (_trimStartSeconds * 1000).round())),
                          _formatPreviewTime(Duration(
                            milliseconds: (_trimEndSeconds * 1000).round())),
                        ),
                        onChanged: _busy ? null : (range) {
                          final previousStart = _trimStartSeconds;
                          setState(() {
                            if (range.end - range.start < 1) {
                              if ((range.start - previousStart).abs() > 0.001) {
                                _trimStartSeconds = (range.end - 1).clamp(0.0, range.end).toDouble();
                                _trimEndSeconds = range.end;
                              } else {
                                _trimStartSeconds = range.start;
                                _trimEndSeconds = (range.start + 1).clamp(
                                  range.start, _previewController!.value.duration.inMilliseconds / 1000,
                                ).toDouble();
                              }
                            } else {
                              _trimStartSeconds = range.start;
                              _trimEndSeconds = range.end;
                            }
                          });
                        },
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Start: ${_formatPreviewTime(Duration(milliseconds: (_trimStartSeconds * 1000).round()))}',
                            style: const TextStyle(fontSize: 12, color: Colors.black54)),
                          Text('End: ${_formatPreviewTime(Duration(milliseconds: (_trimEndSeconds * 1000).round()))}',
                            style: const TextStyle(fontSize: 12, color: Colors.black54)),
                        ],
                      ),
                      TextButton.icon(
                        onPressed: _busy ? null : () => setState(() {
                          _trimStartSeconds = 0;
                          _trimEndSeconds =
                              _previewController!.value.duration.inMilliseconds / 1000;
                        }),
                        icon: const Icon(Icons.restart_alt_rounded, size: 18),
                        label: const Text('Reset trim'),
                      ),
                    ] else
                      const Text('This video is shorter than one second and cannot be trimmed.',
                        style: TextStyle(fontSize: 12, color: Colors.black54)),
                  ],
                ),
              ),
            ],
            if (!_showPostDetails) ...[
            const Text('Publish as', style: TextStyle(
              color: Color(0xFF14243A), fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'WATCH',
                  icon: Icon(Icons.play_circle_outline),
                  label: Text('Watch Post'),
                ),
                ButtonSegment(
                  value: 'STORY',
                  icon: Icon(Icons.circle_outlined),
                  label: Text('Story'),
                ),
              ],
              selected: {_publishAs},
              onSelectionChanged: _busy
                  ? null
                  : (selection) {
                      setState(() {
                        _publishAs = selection.first;
                        if (_publishAs == 'STORY' && _caption.text.length > 500) {
                          _caption.text = _caption.text.substring(0, 500);
                          _caption.selection = TextSelection.collapsed(
                            offset: _caption.text.length,
                          );
                        }
                      });
                    },
              style: SegmentedButton.styleFrom(
                foregroundColor: Colors.black87,
                selectedForegroundColor: Colors.white,
                selectedBackgroundColor: _blue,
              ),
            ),
            ],
            if (_publishAs == 'STORY') ...[
              const SizedBox(height: 14),
              const Text('Story expiry', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _storyExpiry,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                items: const [
                  DropdownMenuItem(value: 'ONE_DAY', child: Text('1 day')),
                  DropdownMenuItem(value: 'THREE_DAYS', child: Text('3 days')),
                  DropdownMenuItem(value: 'ONE_WEEK', child: Text('1 week')),
                ],
                onChanged: _busy
                    ? null
                    : (value) {
                        if (value != null) setState(() => _storyExpiry = value);
                      },
              ),
            ],
            if (_publishAs == 'STORY' || _showPostDetails) ...[
            const SizedBox(height: 20),
            const Text('Caption', style: TextStyle(
              color: Color(0xFF14243A), fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            TextField(
              controller: _caption, enabled: !_busy, maxLength: _publishAs == 'STORY' ? 500 : 50000, maxLines: 4,
              decoration: InputDecoration(
                hintText: 'Write a caption…',
                filled: true, fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            ],
            if (_publishAs == 'WATCH' && _showPostDetails) ...[
            const SizedBox(height: 12),
            const Text('Who can watch?', style: TextStyle(
              color: Color(0xFF14243A), fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _visibility,
              decoration: InputDecoration(
                filled: true, fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
              items: const [
                DropdownMenuItem(value: 'PUBLIC', child: Text('Everyone')),
                DropdownMenuItem(value: 'FOLLOWERS', child: Text('Followers')),
                DropdownMenuItem(value: 'PRIVATE', child: Text('Only me')),
              ],
              onChanged: _busy ? null : (value) {
                if (value != null) setState(() => _visibility = value);
              },
            ),
            ],
            const SizedBox(height: 18),
            if (_busy) const LinearProgressIndicator(color: _blue),
            const SizedBox(height: 10),
            Text(_stage, style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 18),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: _busy || file == null
                    ? null
                    : (_publishAs == 'WATCH' && !_showPostDetails
                        ? () => setState(() => _showPostDetails = true)
                        : _publish),
                style: FilledButton.styleFrom(
                  backgroundColor: _blue, foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                ),
                icon: _busy
                    ? const SizedBox(width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Icon(_publishAs == 'WATCH' && !_showPostDetails
                        ? Icons.arrow_forward_rounded : Icons.cloud_upload_outlined),
                label: Text(_busy ? 'Please wait…'
                    : _publishAs == 'STORY' ? 'Share Story'
                    : (_showPostDetails ? 'Post' : 'Next')),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _publishAs == 'WATCH' && !_showPostDetails
                ? 'Review your media, then continue to add post details.'
                : 'Photos and videos are checked and processed securely before publishing.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black45, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
), '');
      final outputFile = File('${directory.path}/${name}_edited.jpg');
      await outputFile.writeAsBytes(output, flush: true);
      final next = PlatformFile(name: '${name}_edited.jpg',
        path: outputFile.path, size: output.length);
      if (!mounted) return;
      setState(() {
        _file = next;
        _stage = cropSquare ? 'Square crop applied' : 'Image rotated 90°';
      });
      _message(cropSquare ? 'Square crop applied.' : 'Image rotated.');
    } catch (error) {
      if (mounted) _message('Could not edit image: ${error.toString()}');
    } finally {
      if (mounted) setState(() => _imageBusy = false);
    }
  }

  bool _isVideo(PlatformFile file) =>
      const ['mp4', 'webm'].contains(file.extension?.toLowerCase());

  String _mimeType(PlatformFile file) {
    switch (file.extension?.toLowerCase()) {
      case 'webm': return 'video/webm';
      case 'jpg':
      case 'jpeg': return 'image/jpeg';
      case 'png': return 'image/png';
      case 'webp': return 'image/webp';
      default: return 'video/mp4';
    }
  }

  Future<void> _loadPreview(PlatformFile file) async {
    final previous = _previewController;
    _previewController = null;
    if (previous != null) await previous.dispose();
    if (!mounted || file.path == null) return;

    final controller = VideoPlayerController.file(File(file.path!));
    _previewController = controller;
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(_previewMuted ? 0 : 1);
      await controller.pause();
      if (mounted && identical(_previewController, controller)) {
        setState(() => _previewError = null);
      }
    } catch (_) {
      await controller.dispose();
      if (identical(_previewController, controller)) {
        _previewController = null;
      }
      if (mounted) setState(() => _previewError = 'Preview is unavailable for this video.');
    }
  }

  String _formatPreviewTime(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = duration.inHours;
    return hours > 0
        ? '$hours:$minutes:$seconds'
        : '$minutes:$seconds';
  }

  Future<void> _togglePreviewSound() async {
    final controller = _previewController;
    if (controller == null || !controller.value.isInitialized || _busy) return;
    final nextMuted = !_previewMuted;
    await controller.setVolume(nextMuted ? 0 : 1);
    if (mounted) setState(() => _previewMuted = nextMuted);
  }

  Map<String, dynamic> _decode(String body) {
    final value = body.isEmpty ? <String, dynamic>{} : jsonDecode(body);
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid server response.');
    }
    return value;
  }

  String _error(Map<String, dynamic> value) {
    final message = value['message'];
    return message is List ? message.join(', ') : (message?.toString() ?? 'Request failed.');
  }

  Future<Map<String, dynamic>> _request(
    String method, String path, String token, [Map<String, dynamic>? body]
  ) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      'Authorization': 'Bearer ' + token,
      if (body != null) 'Content-Type': 'application/json',
    };
    final uri = _uri(path);
    final response = method == 'GET'
        ? await _client.get(uri, headers: headers).timeout(const Duration(seconds: 25))
        : await _client.post(uri, headers: headers,
            body: body == null ? null : jsonEncode(body))
            .timeout(const Duration(seconds: 30));
    final data = _decode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_error(data));
    }
    return data;
  }

  Future<void> _sendFile(File file, Uri uri, Map<String, String> headers, int size) async {
    final request = http.StreamedRequest('PUT', uri)
      ..headers.addAll(headers)
      ..contentLength = size;
    final responseFuture = _client.send(request).timeout(const Duration(minutes: 15));
    await request.sink.addStream(file.openRead());
    await request.sink.close();
    final response = await responseFuture;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Storage upload failed (HTTP ' + response.statusCode.toString() + ').');
    }
  }

  Future<void> _waitReady(String id, String token) async {
    for (var i = 0; i < 180; i++) {
      await Future<void>.delayed(const Duration(seconds: 5));
      if (!mounted) throw Exception('Upload screen was closed.');
      final status = await _request('GET', 'media/' + Uri.encodeComponent(id), token);
      final value = status['status']?.toString().toUpperCase();
      if (value == 'READY') return;
      if (value == 'REJECTED' || value == 'FAILED') {
        throw Exception('Video processing was not approved. Please choose another video.');
      }
      if (mounted) setState(() => _stage = value == 'PROCESSING'
          ? 'Checking and processing video…'
          : 'Waiting for secure video processing…');
    }
    throw Exception('Video processing is taking longer than expected.');
  }

  Future<void> _publish() async {
    final selected = _file;
    if (_busy || selected == null) return;
    if (_base.isEmpty) {
      _message('WINNA server is not connected yet.');
      return;
    }
    setState(() {
      _busy = true;
      _stage = 'Preparing secure upload…';
    });
    try {
      final token = await _storage.read(key: 'winna_access_token');
      if (token == null || token.isEmpty) throw Exception('Please sign in again.');
      final file = File(selected.path!);
      if (!await file.exists()) throw Exception('The selected video is unavailable.');
      final size = await file.length();
      final mime = _mimeType(selected);

      final created = await _request('POST', 'media/uploads', token, {
        'purpose': 'CONTENT',
        'mimeType': mime,
        'sizeBytes': size,
        'filename': selected.name,
      });
      final asset = created['asset'];
      final rawHeaders = created['requiredHeaders'];
      if (asset is! Map || rawHeaders is! Map) {
        throw const FormatException('Upload instructions are incomplete.');
      }
      final id = asset['id']?.toString() ?? '';
      final objectKey = asset['objectKey']?.toString() ?? '';
      final uploadUrl = created['uploadUrl']?.toString() ?? '';
      if (id.isEmpty || objectKey.isEmpty || uploadUrl.isEmpty) {
        throw const FormatException('The server did not return the upload object key.');
      }
      final headers = rawHeaders.map((key, value) =>
          MapEntry(key.toString(), value.toString()));
      if (mounted) setState(() => _stage = 'Uploading media securely…');
      await _sendFile(file, Uri.parse(uploadUrl), headers, size);

      if (mounted) setState(() => _stage = 'Confirming upload…');
      await _request('POST', 'media/uploads/' + Uri.encodeComponent(id) + '/complete', token);
      await _waitReady(id, token);

      if (mounted) setState(() => _stage = _publishAs == 'STORY'
          ? 'Publishing Story…' : 'Publishing Post…');
      final caption = _caption.text.trim();
      if (_publishAs == 'STORY') {
        await _request('POST', 'stories', token, {
          'mediaAssetId': id,
          if (caption.isNotEmpty) 'caption': caption,
          'expiry': _storyExpiry,
        });
      } else {
        await _request('POST', 'content', token, {
          'type': _isVideo(selected) ? 'VIDEO' : 'POST',
          'visibility': _visibility,
          if (caption.isNotEmpty) 'body': caption,
          'mediaObjectKey': objectKey,
          'allowComments': true,
          'publish': true,
        });
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() => _stage = 'Upload did not finish');
        _message('Could not publish media: ' + error.toString());
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  void dispose() {
    _previewController?.dispose();
    _caption.dispose();
    _client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        title: Text(_publishAs == 'STORY'
            ? 'Create Story'
            : (_showPostDetails ? 'Post Details' : 'Media Editor')),
        leading: _showPostDetails
            ? IconButton(
                tooltip: 'Back to editor',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: _busy ? null : () => setState(() => _showPostDetails = false),
              )
            : null,
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF14243A),
        elevation: 0,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            InkWell(
              onTap: _busy ? null : _pick,
              borderRadius: BorderRadius.circular(18),
              child: Container(
                height: 180,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFDCE5ED)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(_file == null ? Icons.add_photo_alternate_outlined :
                      (_isVideo(_file!) ? Icons.video_library_outlined : Icons.image_outlined),
                      size: 48, color: _blue),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(file?.name ?? 'Choose a photo or video',
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(height: 6),
                    Text(file == null ? 'Photo or video • Up to 500 MB'
                        : (file.size / (1024 * 1024)).toStringAsFixed(1) + ' MB • Tap to change',
                      style: const TextStyle(color: Colors.black54, fontSize: 12)),
                  ],
                ),
              ),
            ),
            if (file != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 320),
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(16),
                ),
                clipBehavior: Clip.antiAlias,
                child: _previewController != null &&
                        _previewController!.value.isInitialized
                    ? AspectRatio(
                        aspectRatio: _previewController!.value.aspectRatio,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            VideoPlayer(_previewController!),
                            ValueListenableBuilder<VideoPlayerValue>(
                              valueListenable: _previewController!,
                              builder: (context, value, child) => Stack(
                                children: [
                                  Center(
                                    child: AnimatedOpacity(
                                      opacity: value.isPlaying ? 0.0 : 1.0,
                                      duration: const Duration(milliseconds: 180),
                                      child: IconButton.filled(
                                        onPressed: _busy
                                            ? null
                                            : () => _previewController!.play(),
                                        style: IconButton.styleFrom(
                                          backgroundColor: Colors.black54,
                                          foregroundColor: Colors.white,
                                        ),
                                        iconSize: 38,
                                        icon: const Icon(Icons.play_arrow_rounded),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: 0,
                                    right: 0,
                                    bottom: 0,
                                    child: Container(
                                      padding: const EdgeInsets.fromLTRB(10, 18, 8, 5),
                                      decoration: const BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [Colors.transparent, Colors.black87],
                                        ),
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          VideoProgressIndicator(
                                            _previewController!,
                                            allowScrubbing: !_busy,
                                            colors: const VideoProgressColors(
                                              playedColor: _blue,
                                              bufferedColor: Colors.white38,
                                              backgroundColor: Colors.white24,
                                            ),
                                            padding: const EdgeInsets.symmetric(vertical: 5),
                                          ),
                                          Row(
                                            children: [
                                              Text(
                                                _formatPreviewTime(value.position),
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11,
                                                  fontFeatures: [FontFeature.tabularFigures()],
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              const Text(
                                                '/',
                                                style: TextStyle(color: Colors.white60, fontSize: 11),
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                _formatPreviewTime(value.duration),
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11,
                                                  fontFeatures: [FontFeature.tabularFigures()],
                                                ),
                                              ),
                                              const Spacer(),
                                              IconButton(
                                                visualDensity: VisualDensity.compact,
                                                constraints: const BoxConstraints(
                                                  minWidth: 36, minHeight: 36,
                                                ),
                                                padding: EdgeInsets.zero,
                                                onPressed: _busy ? null : _togglePreviewSound,
                                                color: Colors.white,
                                                icon: Icon(_previewMuted
                                                    ? Icons.volume_off_rounded
                                                    : Icons.volume_up_rounded),
                                                tooltip: _previewMuted ? 'Turn sound on' : 'Mute preview',
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      )
                    : SizedBox(
                        height: 120,
                        child: Center(
                          child: Text(
                            _previewError ?? 'Preparing video preview…',
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ),
                      ),
              ),
            ],
            if (!_showPostDetails) ...[
            const Text('Publish as', style: TextStyle(
              color: Color(0xFF14243A), fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'WATCH',
                  icon: Icon(Icons.play_circle_outline),
                  label: Text('Watch Post'),
                ),
                ButtonSegment(
                  value: 'STORY',
                  icon: Icon(Icons.circle_outlined),
                  label: Text('Story'),
                ),
              ],
              selected: {_publishAs},
              onSelectionChanged: _busy
                  ? null
                  : (selection) {
                      setState(() {
                        _publishAs = selection.first;
                        if (_publishAs == 'STORY' && _caption.text.length > 500) {
                          _caption.text = _caption.text.substring(0, 500);
                          _caption.selection = TextSelection.collapsed(
                            offset: _caption.text.length,
                          );
                        }
                      });
                    },
              style: SegmentedButton.styleFrom(
                foregroundColor: Colors.black87,
                selectedForegroundColor: Colors.white,
                selectedBackgroundColor: _blue,
              ),
            ),
            ],
            if (_publishAs == 'STORY') ...[
              const SizedBox(height: 14),
              const Text('Story expiry', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _storyExpiry,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                items: const [
                  DropdownMenuItem(value: 'ONE_DAY', child: Text('1 day')),
                  DropdownMenuItem(value: 'THREE_DAYS', child: Text('3 days')),
                  DropdownMenuItem(value: 'ONE_WEEK', child: Text('1 week')),
                ],
                onChanged: _busy
                    ? null
                    : (value) {
                        if (value != null) setState(() => _storyExpiry = value);
                      },
              ),
            ],
            if (_publishAs == 'STORY' || _showPostDetails) ...[
            const SizedBox(height: 20),
            const Text('Caption', style: TextStyle(
              color: Color(0xFF14243A), fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            TextField(
              controller: _caption, enabled: !_busy, maxLength: _publishAs == 'STORY' ? 500 : 50000, maxLines: 4,
              decoration: InputDecoration(
                hintText: 'Write a caption…',
                filled: true, fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            ],
            if (_publishAs == 'WATCH' && _showPostDetails) ...[
            const SizedBox(height: 12),
            const Text('Who can watch?', style: TextStyle(
              color: Color(0xFF14243A), fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _visibility,
              decoration: InputDecoration(
                filled: true, fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
              items: const [
                DropdownMenuItem(value: 'PUBLIC', child: Text('Everyone')),
                DropdownMenuItem(value: 'FOLLOWERS', child: Text('Followers')),
                DropdownMenuItem(value: 'PRIVATE', child: Text('Only me')),
              ],
              onChanged: _busy ? null : (value) {
                if (value != null) setState(() => _visibility = value);
              },
            ),
            ],
            const SizedBox(height: 18),
            if (_busy) const LinearProgressIndicator(color: _blue),
            const SizedBox(height: 10),
            Text(_stage, style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 18),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: _busy || file == null
                    ? null
                    : (_publishAs == 'WATCH' && !_showPostDetails
                        ? () => setState(() => _showPostDetails = true)
                        : _publish),
                style: FilledButton.styleFrom(
                  backgroundColor: _blue, foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                ),
                icon: _busy
                    ? const SizedBox(width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Icon(_publishAs == 'WATCH' && !_showPostDetails
                        ? Icons.arrow_forward_rounded : Icons.cloud_upload_outlined),
                label: Text(_busy ? 'Please wait…'
                    : _publishAs == 'STORY' ? 'Share Story'
                    : (_showPostDetails ? 'Post' : 'Next')),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _publishAs == 'WATCH' && !_showPostDetails
                ? 'Review your media, then continue to add post details.'
                : 'Photos and videos are checked and processed securely before publishing.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black45, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
), '');
      final editedFile = File('${directory.path}/${name.isEmpty ? 'edited_image' : name}.jpg');
      await editedFile.writeAsBytes(output, flush: true);
      if (!mounted) return;
      setState(() {
        _file = PlatformFile(
          name: '${name.isEmpty ? 'edited_image' : name}.jpg',
          size: output.length,
          path: editedFile.path,
        );
        _stage = cropSquare ? 'Image cropped successfully' : 'Image rotated successfully';
      });
    } catch (error) {
      if (mounted) _message('Could not edit image: ${error.toString()}');
    } finally {
      if (mounted) setState(() => _imageBusy = false);
    }
  }


  String _mimeType(PlatformFile file) {
    switch (file.extension?.toLowerCase()) {
      case 'webm': return 'video/webm';
      case 'jpg':
      case 'jpeg': return 'image/jpeg';
      case 'png': return 'image/png';
      case 'webp': return 'image/webp';
      default: return 'video/mp4';
    }
  }

  Future<void> _loadPreview(PlatformFile file) async {
    final previous = _previewController;
    _previewController = null;
    if (previous != null) await previous.dispose();
    if (!mounted || file.path == null) return;

    final controller = VideoPlayerController.file(File(file.path!));
    _previewController = controller;
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(_previewMuted ? 0 : 1);
      await controller.pause();
      if (mounted && identical(_previewController, controller)) {
        final seconds = controller.value.duration.inMilliseconds / 1000;
        setState(() {
          _previewError = null;
          _trimStartSeconds = 0;
          _trimEndSeconds = seconds;
        });
      }
    } catch (_) {
      await controller.dispose();
      if (identical(_previewController, controller)) {
        _previewController = null;
      }
      if (mounted) setState(() => _previewError = 'Preview is unavailable for this video.');
    }
  }

  String _formatPreviewTime(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = duration.inHours;
    return hours > 0
        ? '$hours:$minutes:$seconds'
        : '$minutes:$seconds';
  }

  Future<void> _togglePreviewSound() async {
    final controller = _previewController;
    if (controller == null || !controller.value.isInitialized || _busy) return;
    final nextMuted = !_previewMuted;
    await controller.setVolume(nextMuted ? 0 : 1);
    if (mounted) setState(() => _previewMuted = nextMuted);
  }

  Map<String, dynamic> _decode(String body) {
    final value = body.isEmpty ? <String, dynamic>{} : jsonDecode(body);
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid server response.');
    }
    return value;
  }

  String _error(Map<String, dynamic> value) {
    final message = value['message'];
    return message is List ? message.join(', ') : (message?.toString() ?? 'Request failed.');
  }

  Future<Map<String, dynamic>> _request(
    String method, String path, String token, [Map<String, dynamic>? body]
  ) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      'Authorization': 'Bearer ' + token,
      if (body != null) 'Content-Type': 'application/json',
    };
    final uri = _uri(path);
    final response = method == 'GET'
        ? await _client.get(uri, headers: headers).timeout(const Duration(seconds: 25))
        : await _client.post(uri, headers: headers,
            body: body == null ? null : jsonEncode(body))
            .timeout(const Duration(seconds: 30));
    final data = _decode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_error(data));
    }
    return data;
  }

  Future<void> _sendFile(File file, Uri uri, Map<String, String> headers, int size) async {
    final request = http.StreamedRequest('PUT', uri)
      ..headers.addAll(headers)
      ..contentLength = size;
    final responseFuture = _client.send(request).timeout(const Duration(minutes: 15));
    await request.sink.addStream(file.openRead());
    await request.sink.close();
    final response = await responseFuture;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Storage upload failed (HTTP ' + response.statusCode.toString() + ').');
    }
  }

  Future<void> _waitReady(String id, String token) async {
    for (var i = 0; i < 180; i++) {
      await Future<void>.delayed(const Duration(seconds: 5));
      if (!mounted) throw Exception('Upload screen was closed.');
      final status = await _request('GET', 'media/' + Uri.encodeComponent(id), token);
      final value = status['status']?.toString().toUpperCase();
      if (value == 'READY') return;
      if (value == 'REJECTED' || value == 'FAILED') {
        throw Exception('Video processing was not approved. Please choose another video.');
      }
      if (mounted) setState(() => _stage = value == 'PROCESSING'
          ? 'Checking and processing video…'
          : 'Waiting for secure video processing…');
    }
    throw Exception('Video processing is taking longer than expected.');
  }

  Future<void> _publish() async {
    final selected = _file;
    if (_busy || selected == null) return;
    if (_base.isEmpty) {
      _message('WINNA server is not connected yet.');
      return;
    }
    setState(() {
      _busy = true;
      _stage = 'Preparing secure upload…';
    });
    try {
      final token = await _storage.read(key: 'winna_access_token');
      if (token == null || token.isEmpty) throw Exception('Please sign in again.');
      final file = File(selected.path!);
      if (!await file.exists()) throw Exception('The selected video is unavailable.');
      final size = await file.length();
      final mime = _mimeType(selected);

      final previewDuration = _previewController?.value.isInitialized == true
          ? _previewController!.value.duration.inMilliseconds / 1000
          : 0.0;
      final hasVideoTrim = _isVideo(selected) &&
          previewDuration >= 1 &&
          (_trimStartSeconds > 0.01 || _trimEndSeconds < previewDuration - 0.5);
      final created = await _request('POST', 'media/uploads', token, {
        'purpose': 'CONTENT',
        'mimeType': mime,
        'sizeBytes': size,
        'filename': selected.name,
        if (hasVideoTrim) 'trimStartSeconds': (_trimStartSeconds * 1000).round() / 1000,
        if (hasVideoTrim) 'trimEndSeconds': (_trimEndSeconds * 1000).round() / 1000,
      });
      final asset = created['asset'];
      final rawHeaders = created['requiredHeaders'];
      if (asset is! Map || rawHeaders is! Map) {
        throw const FormatException('Upload instructions are incomplete.');
      }
      final id = asset['id']?.toString() ?? '';
      final objectKey = asset['objectKey']?.toString() ?? '';
      final uploadUrl = created['uploadUrl']?.toString() ?? '';
      if (id.isEmpty || objectKey.isEmpty || uploadUrl.isEmpty) {
        throw const FormatException('The server did not return the upload object key.');
      }
      final headers = rawHeaders.map((key, value) =>
          MapEntry(key.toString(), value.toString()));
      if (mounted) setState(() => _stage = 'Uploading media securely…');
      await _sendFile(file, Uri.parse(uploadUrl), headers, size);

      if (mounted) setState(() => _stage = 'Confirming upload…');
      await _request('POST', 'media/uploads/' + Uri.encodeComponent(id) + '/complete', token);
      await _waitReady(id, token);

      if (mounted) setState(() => _stage = _publishAs == 'STORY'
          ? 'Publishing Story…' : 'Publishing Post…');
      final caption = _caption.text.trim();
      if (_publishAs == 'STORY') {
        await _request('POST', 'stories', token, {
          'mediaAssetId': id,
          if (caption.isNotEmpty) 'caption': caption,
          'expiry': _storyExpiry,
        });
      } else {
        await _request('POST', 'content', token, {
          'type': _isVideo(selected) ? 'VIDEO' : 'POST',
          'visibility': _visibility,
          if (caption.isNotEmpty) 'body': caption,
          'mediaObjectKey': objectKey,
          'allowComments': true,
          'publish': true,
        });
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() => _stage = 'Upload did not finish');
        _message('Could not publish media: ' + error.toString());
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  void dispose() {
    _previewController?.dispose();
    _caption.dispose();
    _client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        title: Text(_publishAs == 'STORY'
            ? 'Create Story'
            : (_showPostDetails ? 'Post Details' : 'Media Editor')),
        leading: _showPostDetails
            ? IconButton(
                tooltip: 'Back to editor',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: _busy ? null : () => setState(() => _showPostDetails = false),
              )
            : null,
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF14243A),
        elevation: 0,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            InkWell(
              onTap: _busy ? null : _pick,
              borderRadius: BorderRadius.circular(18),
              child: Container(
                height: 180,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFDCE5ED)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(_file == null ? Icons.add_photo_alternate_outlined :
                      (_isVideo(_file!) ? Icons.video_library_outlined : Icons.image_outlined),
                      size: 48, color: _blue),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(file?.name ?? 'Choose a photo or video',
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(height: 6),
                    Text(file == null ? 'Photo or video • Up to 500 MB'
                        : (file.size / (1024 * 1024)).toStringAsFixed(1) + ' MB • Tap to change',
                      style: const TextStyle(color: Colors.black54, fontSize: 12)),
                  ],
                ),
              ),
            ),
            if (file != null && !_isVideo(file)) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 360),
                  color: const Color(0xFFE8EDF3),
                  child: Image.file(
                    File(file.path!),
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const SizedBox(
                      height: 180,
                      child: Center(child: Text('Image preview unavailable')),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: OutlinedButton.icon(
                    onPressed: _busy || _imageBusy
                        ? null : () => _transformImage(cropSquare: true),
                    icon: const Icon(Icons.crop_square_rounded),
                    label: const Text('Crop 1:1'),
                  )),
                  const SizedBox(width: 10),
                  Expanded(child: OutlinedButton.icon(
                    onPressed: _busy || _imageBusy
                        ? null : () => _transformImage(cropSquare: false),
                    icon: const Icon(Icons.rotate_right_rounded),
                    label: const Text('Rotate 90°'),
                  )),
                ],
              ),
              if (_imageBusy)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: LinearProgressIndicator(color: _blue),
                ),
            ],
            if (file != null && _isVideo(file)) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 320),
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(16),
                ),
                clipBehavior: Clip.antiAlias,
                child: _previewController != null &&
                        _previewController!.value.isInitialized
                    ? AspectRatio(
                        aspectRatio: _previewController!.value.aspectRatio,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            VideoPlayer(_previewController!),
                            ValueListenableBuilder<VideoPlayerValue>(
                              valueListenable: _previewController!,
                              builder: (context, value, child) => Stack(
                                children: [
                                  Center(
                                    child: AnimatedOpacity(
                                      opacity: value.isPlaying ? 0.0 : 1.0,
                                      duration: const Duration(milliseconds: 180),
                                      child: IconButton.filled(
                                        onPressed: _busy
                                            ? null
                                            : () => _previewController!.play(),
                                        style: IconButton.styleFrom(
                                          backgroundColor: Colors.black54,
                                          foregroundColor: Colors.white,
                                        ),
                                        iconSize: 38,
                                        icon: const Icon(Icons.play_arrow_rounded),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: 0,
                                    right: 0,
                                    bottom: 0,
                                    child: Container(
                                      padding: const EdgeInsets.fromLTRB(10, 18, 8, 5),
                                      decoration: const BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [Colors.transparent, Colors.black87],
                                        ),
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          VideoProgressIndicator(
                                            _previewController!,
                                            allowScrubbing: !_busy,
                                            colors: const VideoProgressColors(
                                              playedColor: _blue,
                                              bufferedColor: Colors.white38,
                                              backgroundColor: Colors.white24,
                                            ),
                                            padding: const EdgeInsets.symmetric(vertical: 5),
                                          ),
                                          Row(
                                            children: [
                                              Text(
                                                _formatPreviewTime(value.position),
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11,
                                                  fontFeatures: [FontFeature.tabularFigures()],
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              const Text(
                                                '/',
                                                style: TextStyle(color: Colors.white60, fontSize: 11),
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                _formatPreviewTime(value.duration),
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11,
                                                  fontFeatures: [FontFeature.tabularFigures()],
                                                ),
                                              ),
                                              const Spacer(),
                                              IconButton(
                                                visualDensity: VisualDensity.compact,
                                                constraints: const BoxConstraints(
                                                  minWidth: 36, minHeight: 36,
                                                ),
                                                padding: EdgeInsets.zero,
                                                onPressed: _busy ? null : _togglePreviewSound,
                                                color: Colors.white,
                                                icon: Icon(_previewMuted
                                                    ? Icons.volume_off_rounded
                                                    : Icons.volume_up_rounded),
                                                tooltip: _previewMuted ? 'Turn sound on' : 'Mute preview',
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      )
                    : SizedBox(
                        height: 120,
                        child: Center(
                          child: Text(
                            _previewError ?? 'Preparing video preview…',
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ),
                      ),
              ),
            ],
            if (file != null && _isVideo(file) &&
                _previewController?.value.isInitialized == true) ...[
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFDCE5ED)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.content_cut_rounded, color: _blue),
                        SizedBox(width: 8),
                        Text('Trim video', style: TextStyle(
                          color: Color(0xFF14243A), fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Choose the section to publish. The server will export this exact range.',
                      style: TextStyle(color: Colors.black54, fontSize: 12),
                    ),
                    if (_previewController!.value.duration.inSeconds >= 1) ...[
                      RangeSlider(
                        values: RangeValues(
                          _trimStartSeconds.clamp(0.0, _trimEndSeconds - 1).toDouble(),
                          _trimEndSeconds.clamp(_trimStartSeconds + 1,
                            _previewController!.value.duration.inMilliseconds / 1000).toDouble(),
                        ),
                        min: 0,
                        max: _previewController!.value.duration.inMilliseconds / 1000,
                        divisions: _previewController!.value.duration.inSeconds,
                        activeColor: _blue,
                        labels: RangeLabels(
                          _formatPreviewTime(Duration(
                            milliseconds: (_trimStartSeconds * 1000).round())),
                          _formatPreviewTime(Duration(
                            milliseconds: (_trimEndSeconds * 1000).round())),
                        ),
                        onChanged: _busy ? null : (range) {
                          final previousStart = _trimStartSeconds;
                          setState(() {
                            if (range.end - range.start < 1) {
                              if ((range.start - previousStart).abs() > 0.001) {
                                _trimStartSeconds = (range.end - 1).clamp(0.0, range.end).toDouble();
                                _trimEndSeconds = range.end;
                              } else {
                                _trimStartSeconds = range.start;
                                _trimEndSeconds = (range.start + 1).clamp(
                                  range.start, _previewController!.value.duration.inMilliseconds / 1000,
                                ).toDouble();
                              }
                            } else {
                              _trimStartSeconds = range.start;
                              _trimEndSeconds = range.end;
                            }
                          });
                        },
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Start: ${_formatPreviewTime(Duration(milliseconds: (_trimStartSeconds * 1000).round()))}',
                            style: const TextStyle(fontSize: 12, color: Colors.black54)),
                          Text('End: ${_formatPreviewTime(Duration(milliseconds: (_trimEndSeconds * 1000).round()))}',
                            style: const TextStyle(fontSize: 12, color: Colors.black54)),
                        ],
                      ),
                      TextButton.icon(
                        onPressed: _busy ? null : () => setState(() {
                          _trimStartSeconds = 0;
                          _trimEndSeconds =
                              _previewController!.value.duration.inMilliseconds / 1000;
                        }),
                        icon: const Icon(Icons.restart_alt_rounded, size: 18),
                        label: const Text('Reset trim'),
                      ),
                    ] else
                      const Text('This video is shorter than one second and cannot be trimmed.',
                        style: TextStyle(fontSize: 12, color: Colors.black54)),
                  ],
                ),
              ),
            ],
            if (!_showPostDetails) ...[
            const Text('Publish as', style: TextStyle(
              color: Color(0xFF14243A), fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'WATCH',
                  icon: Icon(Icons.play_circle_outline),
                  label: Text('Watch Post'),
                ),
                ButtonSegment(
                  value: 'STORY',
                  icon: Icon(Icons.circle_outlined),
                  label: Text('Story'),
                ),
              ],
              selected: {_publishAs},
              onSelectionChanged: _busy
                  ? null
                  : (selection) {
                      setState(() {
                        _publishAs = selection.first;
                        if (_publishAs == 'STORY' && _caption.text.length > 500) {
                          _caption.text = _caption.text.substring(0, 500);
                          _caption.selection = TextSelection.collapsed(
                            offset: _caption.text.length,
                          );
                        }
                      });
                    },
              style: SegmentedButton.styleFrom(
                foregroundColor: Colors.black87,
                selectedForegroundColor: Colors.white,
                selectedBackgroundColor: _blue,
              ),
            ),
            ],
            if (_publishAs == 'STORY') ...[
              const SizedBox(height: 14),
              const Text('Story expiry', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _storyExpiry,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                items: const [
                  DropdownMenuItem(value: 'ONE_DAY', child: Text('1 day')),
                  DropdownMenuItem(value: 'THREE_DAYS', child: Text('3 days')),
                  DropdownMenuItem(value: 'ONE_WEEK', child: Text('1 week')),
                ],
                onChanged: _busy
                    ? null
                    : (value) {
                        if (value != null) setState(() => _storyExpiry = value);
                      },
              ),
            ],
            if (_publishAs == 'STORY' || _showPostDetails) ...[
            const SizedBox(height: 20),
            const Text('Caption', style: TextStyle(
              color: Color(0xFF14243A), fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            TextField(
              controller: _caption, enabled: !_busy, maxLength: _publishAs == 'STORY' ? 500 : 50000, maxLines: 4,
              decoration: InputDecoration(
                hintText: 'Write a caption…',
                filled: true, fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            ],
            if (_publishAs == 'WATCH' && _showPostDetails) ...[
            const SizedBox(height: 12),
            const Text('Who can watch?', style: TextStyle(
              color: Color(0xFF14243A), fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _visibility,
              decoration: InputDecoration(
                filled: true, fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
              items: const [
                DropdownMenuItem(value: 'PUBLIC', child: Text('Everyone')),
                DropdownMenuItem(value: 'FOLLOWERS', child: Text('Followers')),
                DropdownMenuItem(value: 'PRIVATE', child: Text('Only me')),
              ],
              onChanged: _busy ? null : (value) {
                if (value != null) setState(() => _visibility = value);
              },
            ),
            ],
            const SizedBox(height: 18),
            if (_busy) const LinearProgressIndicator(color: _blue),
            const SizedBox(height: 10),
            Text(_stage, style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 18),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: _busy || file == null
                    ? null
                    : (_publishAs == 'WATCH' && !_showPostDetails
                        ? () => setState(() => _showPostDetails = true)
                        : _publish),
                style: FilledButton.styleFrom(
                  backgroundColor: _blue, foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                ),
                icon: _busy
                    ? const SizedBox(width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Icon(_publishAs == 'WATCH' && !_showPostDetails
                        ? Icons.arrow_forward_rounded : Icons.cloud_upload_outlined),
                label: Text(_busy ? 'Please wait…'
                    : _publishAs == 'STORY' ? 'Share Story'
                    : (_showPostDetails ? 'Post' : 'Next')),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _publishAs == 'WATCH' && !_showPostDetails
                ? 'Review your media, then continue to add post details.'
                : 'Photos and videos are checked and processed securely before publishing.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black45, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
), '');
      final outputFile = File('${directory.path}/${name}_edited.jpg');
      await outputFile.writeAsBytes(output, flush: true);
      final next = PlatformFile(name: '${name}_edited.jpg',
        path: outputFile.path, size: output.length);
      if (!mounted) return;
      setState(() {
        _file = next;
        _stage = cropSquare ? 'Square crop applied' : 'Image rotated 90°';
      });
      _message(cropSquare ? 'Square crop applied.' : 'Image rotated.');
    } catch (error) {
      if (mounted) _message('Could not edit image: ${error.toString()}');
    } finally {
      if (mounted) setState(() => _imageBusy = false);
    }
  }

  bool _isVideo(PlatformFile file) =>
      const ['mp4', 'webm'].contains(file.extension?.toLowerCase());

  String _mimeType(PlatformFile file) {
    switch (file.extension?.toLowerCase()) {
      case 'webm': return 'video/webm';
      case 'jpg':
      case 'jpeg': return 'image/jpeg';
      case 'png': return 'image/png';
      case 'webp': return 'image/webp';
      default: return 'video/mp4';
    }
  }

  Future<void> _loadPreview(PlatformFile file) async {
    final previous = _previewController;
    _previewController = null;
    if (previous != null) await previous.dispose();
    if (!mounted || file.path == null) return;

    final controller = VideoPlayerController.file(File(file.path!));
    _previewController = controller;
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(_previewMuted ? 0 : 1);
      await controller.pause();
      if (mounted && identical(_previewController, controller)) {
        setState(() => _previewError = null);
      }
    } catch (_) {
      await controller.dispose();
      if (identical(_previewController, controller)) {
        _previewController = null;
      }
      if (mounted) setState(() => _previewError = 'Preview is unavailable for this video.');
    }
  }

  String _formatPreviewTime(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = duration.inHours;
    return hours > 0
        ? '$hours:$minutes:$seconds'
        : '$minutes:$seconds';
  }

  Future<void> _togglePreviewSound() async {
    final controller = _previewController;
    if (controller == null || !controller.value.isInitialized || _busy) return;
    final nextMuted = !_previewMuted;
    await controller.setVolume(nextMuted ? 0 : 1);
    if (mounted) setState(() => _previewMuted = nextMuted);
  }

  Map<String, dynamic> _decode(String body) {
    final value = body.isEmpty ? <String, dynamic>{} : jsonDecode(body);
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid server response.');
    }
    return value;
  }

  String _error(Map<String, dynamic> value) {
    final message = value['message'];
    return message is List ? message.join(', ') : (message?.toString() ?? 'Request failed.');
  }

  Future<Map<String, dynamic>> _request(
    String method, String path, String token, [Map<String, dynamic>? body]
  ) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      'Authorization': 'Bearer ' + token,
      if (body != null) 'Content-Type': 'application/json',
    };
    final uri = _uri(path);
    final response = method == 'GET'
        ? await _client.get(uri, headers: headers).timeout(const Duration(seconds: 25))
        : await _client.post(uri, headers: headers,
            body: body == null ? null : jsonEncode(body))
            .timeout(const Duration(seconds: 30));
    final data = _decode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_error(data));
    }
    return data;
  }

  Future<void> _sendFile(File file, Uri uri, Map<String, String> headers, int size) async {
    final request = http.StreamedRequest('PUT', uri)
      ..headers.addAll(headers)
      ..contentLength = size;
    final responseFuture = _client.send(request).timeout(const Duration(minutes: 15));
    await request.sink.addStream(file.openRead());
    await request.sink.close();
    final response = await responseFuture;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Storage upload failed (HTTP ' + response.statusCode.toString() + ').');
    }
  }

  Future<void> _waitReady(String id, String token) async {
    for (var i = 0; i < 180; i++) {
      await Future<void>.delayed(const Duration(seconds: 5));
      if (!mounted) throw Exception('Upload screen was closed.');
      final status = await _request('GET', 'media/' + Uri.encodeComponent(id), token);
      final value = status['status']?.toString().toUpperCase();
      if (value == 'READY') return;
      if (value == 'REJECTED' || value == 'FAILED') {
        throw Exception('Video processing was not approved. Please choose another video.');
      }
      if (mounted) setState(() => _stage = value == 'PROCESSING'
          ? 'Checking and processing video…'
          : 'Waiting for secure video processing…');
    }
    throw Exception('Video processing is taking longer than expected.');
  }

  Future<void> _publish() async {
    final selected = _file;
    if (_busy || selected == null) return;
    if (_base.isEmpty) {
      _message('WINNA server is not connected yet.');
      return;
    }
    setState(() {
      _busy = true;
      _stage = 'Preparing secure upload…';
    });
    try {
      final token = await _storage.read(key: 'winna_access_token');
      if (token == null || token.isEmpty) throw Exception('Please sign in again.');
      final file = File(selected.path!);
      if (!await file.exists()) throw Exception('The selected video is unavailable.');
      final size = await file.length();
      final mime = _mimeType(selected);

      final created = await _request('POST', 'media/uploads', token, {
        'purpose': 'CONTENT',
        'mimeType': mime,
        'sizeBytes': size,
        'filename': selected.name,
      });
      final asset = created['asset'];
      final rawHeaders = created['requiredHeaders'];
      if (asset is! Map || rawHeaders is! Map) {
        throw const FormatException('Upload instructions are incomplete.');
      }
      final id = asset['id']?.toString() ?? '';
      final objectKey = asset['objectKey']?.toString() ?? '';
      final uploadUrl = created['uploadUrl']?.toString() ?? '';
      if (id.isEmpty || objectKey.isEmpty || uploadUrl.isEmpty) {
        throw const FormatException('The server did not return the upload object key.');
      }
      final headers = rawHeaders.map((key, value) =>
          MapEntry(key.toString(), value.toString()));
      if (mounted) setState(() => _stage = 'Uploading media securely…');
      await _sendFile(file, Uri.parse(uploadUrl), headers, size);

      if (mounted) setState(() => _stage = 'Confirming upload…');
      await _request('POST', 'media/uploads/' + Uri.encodeComponent(id) + '/complete', token);
      await _waitReady(id, token);

      if (mounted) setState(() => _stage = _publishAs == 'STORY'
          ? 'Publishing Story…' : 'Publishing Post…');
      final caption = _caption.text.trim();
      if (_publishAs == 'STORY') {
        await _request('POST', 'stories', token, {
          'mediaAssetId': id,
          if (caption.isNotEmpty) 'caption': caption,
          'expiry': _storyExpiry,
        });
      } else {
        await _request('POST', 'content', token, {
          'type': _isVideo(selected) ? 'VIDEO' : 'POST',
          'visibility': _visibility,
          if (caption.isNotEmpty) 'body': caption,
          'mediaObjectKey': objectKey,
          'allowComments': true,
          'publish': true,
        });
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() => _stage = 'Upload did not finish');
        _message('Could not publish media: ' + error.toString());
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  void dispose() {
    _previewController?.dispose();
    _caption.dispose();
    _client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        title: Text(_publishAs == 'STORY'
            ? 'Create Story'
            : (_showPostDetails ? 'Post Details' : 'Media Editor')),
        leading: _showPostDetails
            ? IconButton(
                tooltip: 'Back to editor',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: _busy ? null : () => setState(() => _showPostDetails = false),
              )
            : null,
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF14243A),
        elevation: 0,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            InkWell(
              onTap: _busy ? null : _pick,
              borderRadius: BorderRadius.circular(18),
              child: Container(
                height: 180,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFDCE5ED)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(_file == null ? Icons.add_photo_alternate_outlined :
                      (_isVideo(_file!) ? Icons.video_library_outlined : Icons.image_outlined),
                      size: 48, color: _blue),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(file?.name ?? 'Choose a photo or video',
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(height: 6),
                    Text(file == null ? 'Photo or video • Up to 500 MB'
                        : (file.size / (1024 * 1024)).toStringAsFixed(1) + ' MB • Tap to change',
                      style: const TextStyle(color: Colors.black54, fontSize: 12)),
                  ],
                ),
              ),
            ),
            if (file != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 320),
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(16),
                ),
                clipBehavior: Clip.antiAlias,
                child: _previewController != null &&
                        _previewController!.value.isInitialized
                    ? AspectRatio(
                        aspectRatio: _previewController!.value.aspectRatio,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            VideoPlayer(_previewController!),
                            ValueListenableBuilder<VideoPlayerValue>(
                              valueListenable: _previewController!,
                              builder: (context, value, child) => Stack(
                                children: [
                                  Center(
                                    child: AnimatedOpacity(
                                      opacity: value.isPlaying ? 0.0 : 1.0,
                                      duration: const Duration(milliseconds: 180),
                                      child: IconButton.filled(
                                        onPressed: _busy
                                            ? null
                                            : () => _previewController!.play(),
                                        style: IconButton.styleFrom(
                                          backgroundColor: Colors.black54,
                                          foregroundColor: Colors.white,
                                        ),
                                        iconSize: 38,
                                        icon: const Icon(Icons.play_arrow_rounded),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: 0,
                                    right: 0,
                                    bottom: 0,
                                    child: Container(
                                      padding: const EdgeInsets.fromLTRB(10, 18, 8, 5),
                                      decoration: const BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [Colors.transparent, Colors.black87],
                                        ),
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          VideoProgressIndicator(
                                            _previewController!,
                                            allowScrubbing: !_busy,
                                            colors: const VideoProgressColors(
                                              playedColor: _blue,
                                              bufferedColor: Colors.white38,
                                              backgroundColor: Colors.white24,
                                            ),
                                            padding: const EdgeInsets.symmetric(vertical: 5),
                                          ),
                                          Row(
                                            children: [
                                              Text(
                                                _formatPreviewTime(value.position),
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11,
                                                  fontFeatures: [FontFeature.tabularFigures()],
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              const Text(
                                                '/',
                                                style: TextStyle(color: Colors.white60, fontSize: 11),
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                _formatPreviewTime(value.duration),
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11,
                                                  fontFeatures: [FontFeature.tabularFigures()],
                                                ),
                                              ),
                                              const Spacer(),
                                              IconButton(
                                                visualDensity: VisualDensity.compact,
                                                constraints: const BoxConstraints(
                                                  minWidth: 36, minHeight: 36,
                                                ),
                                                padding: EdgeInsets.zero,
                                                onPressed: _busy ? null : _togglePreviewSound,
                                                color: Colors.white,
                                                icon: Icon(_previewMuted
                                                    ? Icons.volume_off_rounded
                                                    : Icons.volume_up_rounded),
                                                tooltip: _previewMuted ? 'Turn sound on' : 'Mute preview',
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      )
                    : SizedBox(
                        height: 120,
                        child: Center(
                          child: Text(
                            _previewError ?? 'Preparing video preview…',
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ),
                      ),
              ),
            ],
            if (!_showPostDetails) ...[
            const Text('Publish as', style: TextStyle(
              color: Color(0xFF14243A), fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'WATCH',
                  icon: Icon(Icons.play_circle_outline),
                  label: Text('Watch Post'),
                ),
                ButtonSegment(
                  value: 'STORY',
                  icon: Icon(Icons.circle_outlined),
                  label: Text('Story'),
                ),
              ],
              selected: {_publishAs},
              onSelectionChanged: _busy
                  ? null
                  : (selection) {
                      setState(() {
                        _publishAs = selection.first;
                        if (_publishAs == 'STORY' && _caption.text.length > 500) {
                          _caption.text = _caption.text.substring(0, 500);
                          _caption.selection = TextSelection.collapsed(
                            offset: _caption.text.length,
                          );
                        }
                      });
                    },
              style: SegmentedButton.styleFrom(
                foregroundColor: Colors.black87,
                selectedForegroundColor: Colors.white,
                selectedBackgroundColor: _blue,
              ),
            ),
            ],
            if (_publishAs == 'STORY') ...[
              const SizedBox(height: 14),
              const Text('Story expiry', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _storyExpiry,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                items: const [
                  DropdownMenuItem(value: 'ONE_DAY', child: Text('1 day')),
                  DropdownMenuItem(value: 'THREE_DAYS', child: Text('3 days')),
                  DropdownMenuItem(value: 'ONE_WEEK', child: Text('1 week')),
                ],
                onChanged: _busy
                    ? null
                    : (value) {
                        if (value != null) setState(() => _storyExpiry = value);
                      },
              ),
            ],
            if (_publishAs == 'STORY' || _showPostDetails) ...[
            const SizedBox(height: 20),
            const Text('Caption', style: TextStyle(
              color: Color(0xFF14243A), fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            TextField(
              controller: _caption, enabled: !_busy, maxLength: _publishAs == 'STORY' ? 500 : 50000, maxLines: 4,
              decoration: InputDecoration(
                hintText: 'Write a caption…',
                filled: true, fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            ],
            if (_publishAs == 'WATCH' && _showPostDetails) ...[
            const SizedBox(height: 12),
            const Text('Who can watch?', style: TextStyle(
              color: Color(0xFF14243A), fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _visibility,
              decoration: InputDecoration(
                filled: true, fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
              items: const [
                DropdownMenuItem(value: 'PUBLIC', child: Text('Everyone')),
                DropdownMenuItem(value: 'FOLLOWERS', child: Text('Followers')),
                DropdownMenuItem(value: 'PRIVATE', child: Text('Only me')),
              ],
              onChanged: _busy ? null : (value) {
                if (value != null) setState(() => _visibility = value);
              },
            ),
            ],
            const SizedBox(height: 18),
            if (_busy) const LinearProgressIndicator(color: _blue),
            const SizedBox(height: 10),
            Text(_stage, style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 18),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: _busy || file == null
                    ? null
                    : (_publishAs == 'WATCH' && !_showPostDetails
                        ? () => setState(() => _showPostDetails = true)
                        : _publish),
                style: FilledButton.styleFrom(
                  backgroundColor: _blue, foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                ),
                icon: _busy
                    ? const SizedBox(width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Icon(_publishAs == 'WATCH' && !_showPostDetails
                        ? Icons.arrow_forward_rounded : Icons.cloud_upload_outlined),
                label: Text(_busy ? 'Please wait…'
                    : _publishAs == 'STORY' ? 'Share Story'
                    : (_showPostDetails ? 'Post' : 'Next')),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _publishAs == 'WATCH' && !_showPostDetails
                ? 'Review your media, then continue to add post details.'
                : 'Photos and videos are checked and processed securely before publishing.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black45, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
