import 'package:flutter/material.dart';
import '../../feed/data/winna_playback_preferences.dart';

const _playbackBlue = Color(0xFF20BFFF);
const _playbackPanel = Color(0xFFF3F6FA);

class WinnaContentPlaybackSettingsScreen extends StatefulWidget {
  const WinnaContentPlaybackSettingsScreen({
    super.key,
    required this.preferences,
  });

  final WinnaPlaybackPreferences preferences;

  @override
  State<WinnaContentPlaybackSettingsScreen> createState() =>
      _WinnaContentPlaybackSettingsScreenState();
}

class _WinnaContentPlaybackSettingsScreenState
    extends State<WinnaContentPlaybackSettingsScreen> {
  bool _autoplay = true;
  bool _startMuted = false;
  bool _savedAutoplay = true;
  bool _savedMuted = false;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  bool get _hasChanges =>
      _autoplay != _savedAutoplay || _startMuted != _savedMuted;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final autoplay = await widget.preferences.autoplay;
      final muted = await widget.preferences.startMuted;
      if (!mounted) return;
      setState(() {
        _autoplay = _savedAutoplay = autoplay;
        _startMuted = _savedMuted = muted;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Playback preferences could not be loaded on this device.';
      });
    }
  }

  Future<void> _save() async {
    if (_saving || !_hasChanges) return;
    setState(() => _saving = true);
    try {
      await widget.preferences.setAutoplay(_autoplay);
      await widget.preferences.setStartMuted(_startMuted);
      if (!mounted) return;
      setState(() {
        _savedAutoplay = _autoplay;
        _savedMuted = _startMuted;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Playback settings saved on this device.')),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save playback settings.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    appBar: AppBar(
      title: const Text('Content & playback'),
      actions: [
        TextButton(
          onPressed: _loading || _saving || !_hasChanges ? null : _save,
          child: _saving
              ? const SizedBox(width: 18, height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Save'),
        ),
        const SizedBox(width: 8),
      ],
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
            ? _errorView()
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _playbackPanel,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.play_circle_outline,
                            color: _playbackBlue, size: 24),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Set how videos behave while you browse WINNA. '
                            'These preferences are saved on this device.',
                            style: TextStyle(height: 1.45),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Text('VIDEO PLAYBACK',
                    style: TextStyle(
                      color: Colors.black54, fontSize: 11,
                      fontWeight: FontWeight.w700, letterSpacing: 1.1,
                    )),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: _playbackPanel,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(children: [
                      SwitchListTile.adaptive(
                        value: _autoplay,
                        onChanged: _saving
                            ? null : (value) => setState(() => _autoplay = value),
                        activeColor: _playbackBlue,
                        secondary: const Icon(Icons.play_arrow,
                            color: _playbackBlue),
                        title: const Text('Autoplay videos',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: const Text(
                          'Automatically play videos when they are visible in the feed. '
                          'You can still start a video manually when this is off.',
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 4),
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      SwitchListTile.adaptive(
                        value: _startMuted,
                        onChanged: _saving
                            ? null : (value) => setState(() => _startMuted = value),
                        activeColor: _playbackBlue,
                        secondary: const Icon(Icons.volume_off_outlined,
                            color: _playbackBlue),
                        title: const Text('Start videos muted',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: const Text(
                          'Videos begin without sound. Turn sound on whenever you want.',
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 4),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Changing these settings affects new feed playback sessions. '
                    'Your mobile network data usage may vary.',
                    style: TextStyle(color: Colors.black54, fontSize: 12, height: 1.4),
                  ),
                  if (_hasChanges) ...[
                    const SizedBox(height: 22),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      style: FilledButton.styleFrom(
                        backgroundColor: _playbackBlue,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: Text(_saving ? 'Saving…' : 'Save changes'),
                    ),
                  ],
                ],
              ),
  );

  Widget _errorView() => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.settings_backup_restore_outlined,
              size: 42, color: Colors.black45),
          const SizedBox(height: 12),
          Text(_error!, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh),
            label: const Text('Try again'),
          ),
        ],
      ),
    ),
  );
}
