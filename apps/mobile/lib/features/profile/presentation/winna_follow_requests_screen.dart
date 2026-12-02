import 'package:flutter/material.dart';
import '../data/winna_profile_service.dart';

const _requestBlue = Color(0xFF20BFFF);

class WinnaFollowRequestsScreen extends StatefulWidget {
  const WinnaFollowRequestsScreen({super.key, required this.profileService});
  final WinnaProfileService profileService;

  @override
  State<WinnaFollowRequestsScreen> createState() => _WinnaFollowRequestsScreenState();
}

class _WinnaFollowRequestsScreenState extends State<WinnaFollowRequestsScreen> {
  late Future<List<Map<String, dynamic>>> _future;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _future = widget.profileService.fetchFollowRequests();
  }

  Future<void> _refresh() async {
    final next = widget.profileService.fetchFollowRequests();
    setState(() => _future = next);
    await next;
  }

  Future<void> _respond(String id, bool accept) async {
    if (_busy.contains(id)) return;
    setState(() => _busy.add(id));
    try {
      await widget.profileService.respondToFollowRequest(id, accept: accept);
      if (!mounted) return;
      setState(() {
        _busy.remove(id);
        _future = widget.profileService.fetchFollowRequests();
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(accept ? 'Follow request accepted' : 'Follow request declined'),
      ));
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy.remove(id));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    appBar: AppBar(title: const Text('Follow requests')),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: _requestBlue));
        }
        if (snapshot.hasError) {
          return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(snapshot.error.toString(), textAlign: TextAlign.center),
            const SizedBox(height: 10),
            OutlinedButton.icon(onPressed: () => setState(
              () => _future = widget.profileService.fetchFollowRequests()),
              icon: const Icon(Icons.refresh), label: const Text('Try again')),
          ]));
        }
        final requests = snapshot.data ?? const <Map<String, dynamic>>[];
        if (requests.isEmpty) {
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: const [
              SizedBox(height: 150),
              Icon(Icons.person_add_alt_1_outlined, size: 48, color: _requestBlue),
              SizedBox(height: 12),
              Center(child: Text('No pending follow requests')),
            ]),
          );
        }
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: requests.length,
            separatorBuilder: (_, __) => const Divider(height: 1, indent: 76),
            itemBuilder: (context, index) {
              final request = requests[index];
              final sender = request['sender'] is Map
                  ? Map<String, dynamic>.from(request['sender'] as Map) : <String, dynamic>{};
              final profile = sender['profile'] is Map
                  ? Map<String, dynamic>.from(sender['profile'] as Map) : <String, dynamic>{};
              final name = profile['displayName']?.toString() ?? 'WINNA user';
              final username = profile['username']?.toString() ?? '';
              final id = request['id']?.toString() ?? '';
              final busy = _busy.contains(id);
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: const Color(0xFFE1F5FE),
                  child: Text(name.isEmpty ? 'W' : name.substring(0, 1).toUpperCase(),
                    style: const TextStyle(color: Color(0xFF075985), fontWeight: FontWeight.bold)),
                ),
                title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: username.isEmpty ? const Text('Requested to follow you') : Text('@$username requested to follow you'),
                trailing: busy ? const SizedBox(width: 22, height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2))
                  : Wrap(spacing: 2, children: [
                    IconButton(tooltip: 'Accept', onPressed: id.isEmpty ? null : () => _respond(id, true),
                      icon: const Icon(Icons.check_circle, color: _requestBlue)),
                    IconButton(tooltip: 'Decline', onPressed: id.isEmpty ? null : () => _respond(id, false),
                      icon: const Icon(Icons.cancel_outlined, color: Colors.black45)),
                  ]),
              );
            },
          ),
        );
      },
    ),
  );
}
