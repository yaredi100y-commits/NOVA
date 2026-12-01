import 'dart:async';
import 'package:flutter/material.dart';
import '../data/winna_messages_service.dart';

const _winnaBlue = Color(0xFF20BFFF);
const _winnaPanel = Color(0xFFF3F6FA);

class WinnaInboxScreen extends StatefulWidget {
  const WinnaInboxScreen({super.key});
  @override
  State<WinnaInboxScreen> createState() => _WinnaInboxScreenState();
}

class _WinnaInboxScreenState extends State<WinnaInboxScreen> {
  final _service = WinnaMessagesService();
  late Future<List<WinnaConversation>> _future;

  @override
  void initState() {
    super.initState();
    _future = _service.fetchConversations();
  }

  void _refresh() => setState(() => _future = _service.fetchConversations());

  Future<void> _newChat() async {
    final controller = TextEditingController();
    final username = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Start a conversation'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(
            labelText: 'WINNA username',
            prefixText: '@',
            hintText: 'username',
          ),
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Continue')),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || username == null || username.trim().isEmpty) return;
    try {
      final id = await _service.startConversation(username);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => WinnaChatScreen(conversationId: id, title: '@${username.trim().replaceFirst(RegExp(r'^@'), '')}'),
      ));
      _refresh();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  void dispose() {
    _service.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Inbox', style: TextStyle(fontWeight: FontWeight.bold)),
      actions: [
        IconButton(tooltip: 'New message', onPressed: _newChat, icon: const Icon(Icons.edit_square, color: _winnaBlue)),
      ],
    ),
    body: RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: FutureBuilder<List<WinnaConversation>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: _winnaBlue));
          }
          if (snapshot.hasError) {
            return ListView(children: [
              const SizedBox(height: 110),
              const Icon(Icons.wifi_off_outlined, size: 48, color: _winnaBlue),
              const SizedBox(height: 12),
              const Center(child: Text('Could not load your conversations')),
              Center(child: TextButton.icon(onPressed: _refresh, icon: const Icon(Icons.refresh), label: const Text('Try again'))),
            ]);
          }
          final conversations = snapshot.data ?? const <WinnaConversation>[];
          if (conversations.isEmpty) {
            return ListView(children: const [
              SizedBox(height: 120),
              Icon(Icons.forum_outlined, size: 58, color: _winnaBlue),
              SizedBox(height: 16),
              Center(child: Text('Your Inbox is empty', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold))),
              SizedBox(height: 8),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 36),
                child: Text('Start a private conversation with another WINNA user. Your messages stay inside WINNA.', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
              ),
            ]);
          }
          return ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: conversations.length,
            separatorBuilder: (_, __) => const Divider(height: 1, indent: 76),
            itemBuilder: (context, index) {
              final item = conversations[index];
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                leading: CircleAvatar(
                  radius: 25,
                  backgroundColor: _winnaBlue.withValues(alpha: 0.14),
                  child: Text(item.title.isNotEmpty ? item.title[0].toUpperCase() : 'W', style: const TextStyle(color: Color(0xFF075985), fontWeight: FontWeight.bold)),
                ),
                title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(item.lastMessage.isEmpty ? item.subtitle : item.lastMessage, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: item.unreadCount > 0
                    ? CircleAvatar(radius: 11, backgroundColor: _winnaBlue, child: Text('${item.unreadCount}', style: const TextStyle(color: Colors.white, fontSize: 11)))
                    : const Icon(Icons.chevron_right, color: Colors.black38),
                onTap: () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => WinnaChatScreen(conversationId: item.id, title: item.title),
                  ));
                  if (mounted) _refresh();
                },
              );
            },
          );
        },
      ),
    ),
    floatingActionButton: FloatingActionButton(
      onPressed: _newChat,
      backgroundColor: _winnaBlue,
      foregroundColor: Colors.white,
      tooltip: 'New message',
      child: const Icon(Icons.message),
    ),
  );
}

class WinnaChatScreen extends StatefulWidget {
  const WinnaChatScreen({super.key, required this.conversationId, required this.title});
  final String conversationId;
  final String title;
  @override
  State<WinnaChatScreen> createState() => _WinnaChatScreenState();
}

class _WinnaChatScreenState extends State<WinnaChatScreen> {
  final _service = WinnaMessagesService();
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _refreshTimer;
  List<WinnaChatMessage> _messages = const [];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _refreshTimer = Timer.periodic(const Duration(seconds: 8), (_) => _load(silent: true));
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() { _loading = true; _error = null; });
    try {
      final messages = await _service.fetchMessages(widget.conversationId);
      await _service.markRead(widget.conversationId);
      if (!mounted) return;
      setState(() { _messages = messages; _loading = false; _error = null; });
      if (_scrollController.hasClients) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scrollController.hasClients) _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() { _loading = false; if (!silent) _error = error.toString(); });
    }
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await _service.sendMessage(widget.conversationId, text);
      _controller.clear();
      await _load(silent: true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _controller.dispose();
    _scrollController.dispose();
    _service.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.bold))),
    body: Column(children: [
      Expanded(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: _winnaBlue))
            : _error != null
                ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.cloud_off_outlined, color: _winnaBlue, size: 42),
                    const SizedBox(height: 8),
                    const Text('Messages could not be loaded'),
                    TextButton(onPressed: _load, child: const Text('Retry')),
                  ]))
                : _messages.isEmpty
                    ? const Center(child: Text('Say hello to start the conversation.', style: TextStyle(color: Colors.black54)))
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(14),
                        itemCount: _messages.length,
                        itemBuilder: (context, index) {
                          final message = _messages[index];
                          return Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
                              margin: const EdgeInsets.only(bottom: 9),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(color: _winnaPanel, borderRadius: BorderRadius.circular(17)),
                              child: Text(message.body, style: const TextStyle(color: Color(0xFF111827))),
                            ),
                          );
                        },
                      ),
      ),
      SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFE5E7EB)))),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _controller,
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'Message...',
                  filled: true,
                  fillColor: _winnaPanel,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                ),
                onSubmitted: (_) => _send(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _sending ? null : _send,
              style: IconButton.styleFrom(backgroundColor: _winnaBlue, foregroundColor: Colors.white),
              icon: _sending
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.send_rounded),
            ),
          ]),
        ),
      ),
    ]),
  );
}
