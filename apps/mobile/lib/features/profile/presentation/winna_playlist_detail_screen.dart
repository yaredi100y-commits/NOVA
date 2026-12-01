import 'package:flutter/material.dart';

import '../data/winna_profile_service.dart';

const _playlistBlue = Color(0xFF20BFFF);
const _playlistPanel = Color(0xFFF3F6FA);

class WinnaPlaylistDetailScreen extends StatefulWidget {
  const WinnaPlaylistDetailScreen({
    super.key,
    required this.playlistId,
    required this.profileService,
    required this.ownContent,
  });

  final String playlistId;
  final WinnaProfileService profileService;
  final List<Map<String, dynamic>> ownContent;

  @override
  State<WinnaPlaylistDetailScreen> createState() => _WinnaPlaylistDetailScreenState();
}

class _WinnaPlaylistDetailScreenState extends State<WinnaPlaylistDetailScreen> {
  Map<String, dynamic>? _playlist;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final value = await widget.profileService.fetchPlaylist(widget.playlistId);
      if (mounted) setState(() { _playlist = value; _loading = false; });
    } catch (error) {
      if (mounted) setState(() { _error = error.toString(); _loading = false; });
    }
  }

  List<Map<String, dynamic>> get _items {
    final raw = _playlist?['items'];
    if (raw is! List) return [];
    return raw.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<void> _addContent() async {
    final currentIds = _items.map((item) {
      final content = item['content'];
      return content is Map ? content['id']?.toString() : null;
    }).whereType<String>().toSet();
    final available = widget.ownContent.where((item) =>
      item['id'] != null && !currentIds.contains(item['id'].toString())).toList();
    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('There is no other content available to add.')),
      );
      return;
    }
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.65,
          child: Column(children: [
            const Padding(
              padding: EdgeInsets.all(18),
              child: Text('Add your content', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            Expanded(child: ListView.separated(
              itemCount: available.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final item = available[index];
                final title = item['title']?.toString().trim().isNotEmpty == true
                    ? item['title'].toString() : item['body']?.toString() ?? 'Untitled content';
                return ListTile(
                  leading: const Icon(Icons.article_outlined, color: _playlistBlue),
                  title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text(item['type']?.toString() ?? 'CONTENT'),
                  onTap: () => Navigator.pop(context, item),
                );
              },
            )),
          ]),
        ),
      ),
    );
    if (selected == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.profileService.addContentToPlaylist(
        widget.playlistId, selected['id'].toString(),
      );
      await _load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeContent(String contentId) async {
    setState(() => _busy = true);
    try {
      await widget.profileService.removeContentFromPlaylist(widget.playlistId, contentId);
      await _load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final playlist = _playlist;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: Text(playlist?['name']?.toString() ?? 'Playlist')),
      floatingActionButton: playlist == null ? null : FloatingActionButton.extended(
        onPressed: _busy ? null : _addContent,
        backgroundColor: _playlistBlue,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add content'),
      ),
      body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
          ? Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_error!, textAlign: TextAlign.center),
                TextButton(onPressed: _load, child: const Text('Retry')),
              ]),
            ))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(color: _playlistPanel, borderRadius: BorderRadius.circular(16)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(playlist?['description']?.toString().isNotEmpty == true
                          ? playlist!['description'].toString() : 'No description',
                        style: const TextStyle(color: Colors.black54)),
                      const SizedBox(height: 8),
                      Text('${_items.length} items · ${playlist?['visibility'] ?? 'PRIVATE'}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  if (_items.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Column(children: [
                        Icon(Icons.queue_music_outlined, size: 44, color: _playlistBlue),
                        SizedBox(height: 10),
                        Text('This playlist is empty', style: TextStyle(fontWeight: FontWeight.bold)),
                        SizedBox(height: 4),
                        Text('Add your posts, videos or audio to organise them here.',
                          textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
                      ]),
                    )
                  else
                    ..._items.map((entry) {
                      final item = entry['content'] is Map
                          ? Map<String, dynamic>.from(entry['content'] as Map)
                          : <String, dynamic>{};
                      final title = item['title']?.toString().trim().isNotEmpty == true
                          ? item['title'].toString() : item['body']?.toString() ?? 'Untitled content';
                      final id = item['id']?.toString() ?? '';
                      return Card(
                        color: _playlistPanel,
                        child: ListTile(
                          leading: const Icon(Icons.playlist_play, color: _playlistBlue),
                          title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
                          subtitle: Text(item['type']?.toString() ?? 'CONTENT'),
                          trailing: IconButton(
                            tooltip: 'Remove from playlist',
                            onPressed: _busy || id.isEmpty ? null : () => _removeContent(id),
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
    );
  }
}
