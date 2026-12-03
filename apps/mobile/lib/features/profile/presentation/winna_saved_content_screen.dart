import 'package:flutter/material.dart';

import '../data/winna_profile_service.dart';
import 'winna_content_detail_screen.dart';

const _savedBlue = Color(0xFF20BFFF);

class WinnaSavedContentScreen extends StatefulWidget {
  const WinnaSavedContentScreen({super.key, required this.profileService, required this.onRequireAuth});
  final WinnaProfileService profileService;
  final Future<bool> Function() onRequireAuth;

  @override
  State<WinnaSavedContentScreen> createState() => _WinnaSavedContentScreenState();
}

class _WinnaSavedContentScreenState extends State<WinnaSavedContentScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final items = await widget.profileService.fetchSavedContent();
      if (!mounted) return;
      setState(() { _items = items; _loading = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = error.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Saved')),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _savedBlue))
          : _error != null
              ? Center(child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, textAlign: TextAlign.center),
                    TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Retry')),
                  ]),
                ))
              : _items.isEmpty
                  ? const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.bookmark_border, size: 48, color: _savedBlue),
                      SizedBox(height: 10),
                      Text('Nothing saved yet'),
                      SizedBox(height: 4),
                      Text('Save posts and clips to find them here.', style: TextStyle(color: Colors.black54)),
                    ]))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final saved = _items[index];
                          final item = saved['content'] is Map
                              ? Map<String, dynamic>.from(saved['content'] as Map)
                              : <String, dynamic>{};
                          final id = item['id']?.toString() ?? saved['contentId']?.toString() ?? '';
                          final type = item['type']?.toString() ?? 'POST';
                          final title = item['title']?.toString() ?? '';
                          final body = item['body']?.toString() ?? '';
                          return Card(
                            color: const Color(0xFFF7FBFD),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFFE1F5FE),
                                child: Icon(type == 'VIDEO' ? Icons.play_arrow : Icons.article_outlined, color: _savedBlue),
                              ),
                              title: Text(title.isNotEmpty ? title : type, maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(body.isNotEmpty ? body : 'Saved $type', maxLines: 2, overflow: TextOverflow.ellipsis),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: id.isEmpty ? null : () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => WinnaContentDetailScreen(
                                    profileService: widget.profileService,
                                    contentId: id,
                                    onRequireAuth: widget.onRequireAuth,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
