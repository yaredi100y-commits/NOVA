import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../data/winna_profile_service.dart';

const _profileBlue = Color(0xFF20BFFF);

class WinnaEditProfileScreen extends StatefulWidget {
  const WinnaEditProfileScreen({
    super.key,
    required this.profileService,
    required this.profile,
  });

  final WinnaProfileService profileService;
  final Map<String, dynamic> profile;

  @override
  State<WinnaEditProfileScreen> createState() => _WinnaEditProfileScreenState();
}

class _WinnaEditProfileScreenState extends State<WinnaEditProfileScreen> {
  late final TextEditingController _name;
  late final TextEditingController _username;
  late final TextEditingController _bio;
  late Map<String, dynamic> _profile;
  bool _saving = false;
  bool _imageUploading = false;
  double? _uploadProgress;
  String? _uploadStage;
  String? _error;

  @override
  void initState() {
    super.initState();
    _profile = Map<String, dynamic>.from(widget.profile);
    _name = TextEditingController(text: _profile['displayName']?.toString() ?? '');
    _username = TextEditingController(text: _profile['username']?.toString() ?? '');
    _bio = TextEditingController(text: _profile['bio']?.toString() ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _pickImage(String purpose) async {
    if (_imageUploading || _saving) return;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
        withData: false,
      );
      if (result == null || result.files.isEmpty) return;
      final path = result.files.single.path;
      if (path == null || path.isEmpty) {
        throw const WinnaProfileException('Could not access the selected image.');
      }
      setState(() {
        _imageUploading = true;
        _uploadProgress = 0;
        _uploadStage = 'Preparing upload…';
        _error = null;
      });
      final updated = await widget.profileService.uploadProfileImage(
        File(path),
        purpose: purpose,
        onProgress: (progress, stage) {
          if (!mounted) return;
          setState(() {
            _uploadProgress = progress;
            _uploadStage = stage;
          });
        },
      );
      if (mounted) {
        setState(() {
          _profile = {..._profile, ...updated};
          _uploadStage = 'Image updated';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(purpose == 'AVATAR' ? 'Profile photo updated.' : 'Cover photo updated.')),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() {
          _imageUploading = false;
          _uploadProgress = null;
          _uploadStage = null;
        });
      }
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final username = _username.text.trim().replaceFirst(RegExp(r'^@'), '');
    if (name.length < 2 || username.length < 3) {
      setState(() => _error = 'Enter a name and a username with at least 3 characters.');
      return;
    }
    if (_imageUploading) return;
    setState(() { _saving = true; _error = null; });
    try {
      // Preserve account, language and privacy values; they are managed in Settings.
      final updated = await widget.profileService.updateMyProfile(
        displayName: name,
        username: username,
        bio: _bio.text,
        accountType: _profile['accountType']?.toString() ?? 'PERSONAL',
        preferredLanguage: _profile['preferredLanguage']?.toString() ?? 'en',
        isPrivate: _profile['isPrivate'] == true,
        isAgeRestricted: _profile['isAgeRestricted'] == true,
      );
      if (mounted) Navigator.of(context).pop({..._profile, ...updated});
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final avatar = _profile['avatarUrl']?.toString();
    final cover = _profile['coverUrl']?.toString();
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Edit profile'),
        actions: [
          TextButton(
            onPressed: _saving || _imageUploading ? null : _save,
            child: _saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Save', style: TextStyle(color: _profileBlue, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        children: [
          const Text('PROFILE APPEARANCE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black54, letterSpacing: .8)),
          const SizedBox(height: 12),
          _coverPicker(cover),
          const SizedBox(height: 16),
          _avatarPicker(avatar),
          if (_imageUploading) ...[
            const SizedBox(height: 14),
            Row(children: [
              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 10),
              Expanded(child: Text(_uploadStage ?? 'Uploading image…', style: const TextStyle(color: Colors.black54))),
              if (_uploadProgress != null) Text('${(_uploadProgress! * 100).round()}%'),
            ]),
            if (_uploadProgress != null) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(value: _uploadProgress, color: _profileBlue),
            ],
          ],
          const SizedBox(height: 24),
          const Text('PUBLIC PROFILE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black54, letterSpacing: .8)),
          const SizedBox(height: 12),
          _field('Display name', _name, maxLength: 120),
          const SizedBox(height: 16),
          _field('Username', _username, prefix: '@', maxLength: 30),
          const SizedBox(height: 16),
          _field('Bio', _bio, maxLength: 500, maxLines: 4),
          const SizedBox(height: 8),
          const Text(
            'These details are visible on your public WINNA profile. Private account details, privacy and language settings remain in Settings.',
            style: TextStyle(color: Colors.black54, fontSize: 12),
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving || _imageUploading ? null : _save,
            style: FilledButton.styleFrom(
              backgroundColor: _profileBlue,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(50),
            ),
            child: Text(_saving ? 'Saving…' : 'Save changes'),
          ),
        ],
      ),
    );
  }

  Widget _coverPicker(String? url) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(children: [
          Container(
            height: 132,
            width: double.infinity,
            color: const Color(0xFFEAF7FC),
            child: url != null && url.isNotEmpty
                ? Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.image_outlined, color: _profileBlue, size: 32)))
                : const Center(child: Icon(Icons.panorama_outlined, color: _profileBlue, size: 34)),
          ),
          Positioned(right: 10, bottom: 10, child: FilledButton.tonalIcon(
            onPressed: _imageUploading ? null : () => _pickImage('COVER'),
            icon: const Icon(Icons.camera_alt_outlined, size: 18),
            label: const Text('Change cover'),
          )),
        ]),
      ),
      const SizedBox(height: 5),
      const Text('Choose a JPG, PNG or WEBP image up to 10 MB.', style: TextStyle(color: Colors.black54, fontSize: 12)),
    ],
  );

  Widget _avatarPicker(String? url) => Row(children: [
    CircleAvatar(
      radius: 38,
      backgroundColor: const Color(0xFFEAF7FC),
      backgroundImage: url != null && url.isNotEmpty ? NetworkImage(url) : null,
      child: url == null || url.isEmpty ? const Icon(Icons.person_outline, color: _profileBlue, size: 34) : null,
    ),
    const SizedBox(width: 14),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Profile photo', style: TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 3),
      const Text('This photo represents you across WINNA.', style: TextStyle(color: Colors.black54, fontSize: 12)),
      TextButton.icon(
        onPressed: _imageUploading ? null : () => _pickImage('AVATAR'),
        icon: const Icon(Icons.edit_outlined, size: 18),
        label: const Text('Change photo'),
      ),
    ])),
  ]);

  Widget _field(String label, TextEditingController controller, {
    String? prefix,
    int maxLength = 120,
    int maxLines = 1,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      TextField(
        controller: controller,
        maxLength: maxLength,
        maxLines: maxLines,
        decoration: InputDecoration(
          prefixText: prefix,
          border: const OutlineInputBorder(),
          counterText: '',
        ),
      ),
    ],
  );
}
