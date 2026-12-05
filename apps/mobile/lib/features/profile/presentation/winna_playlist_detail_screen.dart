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

  Future<void> _editPlaylist() async {
    final playlist = _playlist;
    if (playlist == null || _busy) return;
    final name = TextEditingController(text: playlist['name']?.toString() ?? '');
    final description = TextEditingController(text: playlist['description']?.toString() ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit playlist'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, maxLength: 80,
            decoration: const InputDecoration(labelText: 'Playlist name')),
          TextField(controller: description, maxLength: 500, maxLines: 3,
            decoration: const InputDecoration(labelText: 'Description')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Save')),
        ],
      ),
    );
    final updatedName = name.text.trim();
    final updatedDescription = description.text.trim();
    name.dispose();
    description.dispose();
    if (saved != true || updatedName.isEmpty || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.profileService.updatePlaylist(
        widget.playlistId, name: updatedName, description: updatedDescription,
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

  Future<void> _reorderContent(int oldIndex, int newIndex) async {
    final items = _items;
    if (_busy || oldIndex == newIndex || items.isEmpty) return;
    if (newIndex > oldIndex) newIndex -= 1;
    final reordered = List<Map<String, dynamic>>.from(items);
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    final ids = reordered.map((entry) {
      final content = entry['content'];
      return content is Map ? content['id']?.toString() ?? '' : '';
    }).where((id) => id.isNotEmpty).toList();
    if (ids.length != reordered.length) return;
    setState(() => _busy = true);
    try {
      await widget.profileService.reorderPlaylistItems(widget.playlistId, ids);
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
      appBar: AppBar(
        title: Text(playlist?['name']?.toString() ?? 'Playlist'),
        actions: [
          IconButton(
            tooltip: 'Edit playlist',
            onPressed: playlist == null || _busy ? null : _editPlaylist,
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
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
                    ReorderableListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      buildDefaultDragHandles: false,
                      itemCount: _items.length,
                      onReorder: _reorderContent,
                      itemBuilder: (context, index) {
                        final entry = _items[index];
                        final item = entry['content'] is Map
                            ? Map<String, dynamic>.from(entry['content'] as Map)
                            : <String, dynamic>{};
                        final title = item['title']?.toString().trim().isNotEmpty == true
                            ? item['title'].toString() : item['body']?.toString() ?? 'Untitled content';
                        final id = item['id']?.toString() ?? '';
                        return Card(
                          key: ValueKey(id.isEmpty ? 'playlist-item-$index' : id),
                          color: _playlistPanel,
                          child: ListTile(
                            leading: ReorderableDragStartListener(
                              index: index,
                              child: const Icon(Icons.drag_handle, color: _playlistBlue),
                            ),
                            title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
                            subtitle: Text(item['type']?.toString() ?? 'CONTENT'),
                            trailing: IconButton(
                              tooltip: 'Remove from playlist',
                              onPressed: _busy || id.isEmpty ? null : () => _removeContent(id),
                              icon: const Icon(Icons.remove_circle_outline),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
    );
  }
}
