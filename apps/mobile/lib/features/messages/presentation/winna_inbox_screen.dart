import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:video_player/video_player.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/material.dart';
import '../data/winna_messages_service.dart';

const _winnaBlue = Color(0xFF20BFFF);
const _winnaPanel = Color(0xFFF3F6FA);

class WinnaInboxScreen extends StatefulWidget {
  const WinnaInboxScreen({super.key, this.embedded = false, this.initialConversationId});
  final bool embedded;
  final String? initialConversationId;
  @override
  State<WinnaInboxScreen> createState() => _WinnaInboxScreenState();
}

class _WinnaInboxScreenState extends State<WinnaInboxScreen> {
  final _service = WinnaMessagesService();
  late Future<List<WinnaConversation>> _future;
  StreamSubscription<Map<String, dynamic>>? _eventSubscription;
  Timer? _fallbackRefresh;

  @override
  void initState() {
    super.initState();
    _future = _service.fetchConversations();
    _listenForInboxEvents();
    if (widget.initialConversationId != null && widget.initialConversationId!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openInitialConversation());
    }
    _fallbackRefresh = Timer.periodic(const Duration(seconds: 45), (_) => _refresh());
  }

  Future<void> _openInitialConversation() async {
    final targetId = widget.initialConversationId;
    if (targetId == null || targetId.isEmpty || !mounted) return;
    try {
      final conversations = await _service.fetchConversations();
      if (!mounted) return;
      WinnaConversation? target;
      for (final item in conversations) {
        if (item.id == targetId) {
          target = item;
          break;
        }
      }
      if (target == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This conversation is unavailable.')),
        );
        return;
      }
      final conversation = target;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => WinnaChatScreen(
          conversationId: conversation.id,
          title: conversation.title,
          isGroup: conversation.isGroup,
          canManageGroup: conversation.canManageGroup,
          membersCanSendMessages: conversation.membersCanSendMessages,
          membersCanAddMembers: conversation.membersCanAddMembers,
          memberCount: conversation.memberCount,
          groupMembers: conversation.members,
        ),
      ));
      if (mounted) _refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open conversation: $error')),
        );
      }
    }
  }

  void _listenForInboxEvents() {
    _eventSubscription = _service.messageEvents().listen((event) {
      final type = event['event']?.toString();
      if (type == 'message' || type == 'notification') _refresh();
    }, onError: (_) {
      // The periodic refresh remains available if the live connection is unavailable.
    });
  }

  void _refresh() {
    if (mounted) setState(() => _future = _service.fetchConversations());
  }

  Future<void> _newGroup() async {
    final title = TextEditingController();
    final members = TextEditingController();
    final result = await showDialog<List<String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create group chat'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: title, decoration: const InputDecoration(labelText: 'Group name', hintText: 'e.g. Music team')),
          const SizedBox(height: 10),
          TextField(controller: members, maxLines: 3, decoration: const InputDecoration(labelText: 'Member usernames', hintText: 'alex, sam, maria', helperText: 'Enter at least two usernames separated by commas.')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(context, [title.text, members.text]), child: const Text('Create'))],
      ),
    );
    final groupTitle = title.text.trim();
    final usernames = members.text.split(',').map((e) => e.trim().replaceFirst(RegExp(r'^@'), '')).where((e) => e.isNotEmpty).toList();
    title.dispose(); members.dispose();
    if (!mounted || result == null) return;
    try {
      final id = await _service.createGroup(groupTitle, usernames);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WinnaChatScreen(conversationId: id, title: groupTitle, isGroup: true, canManageGroup: true, memberCount: usernames.length + 1)));
      _refresh();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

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
    _fallbackRefresh?.cancel();
    _eventSubscription?.cancel();
    _service.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: !widget.embedded,
      toolbarHeight: widget.embedded ? 48 : null,
      title: widget.embedded ? const Text('Messages', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)) : const Text('Inbox', style: TextStyle(fontWeight: FontWeight.bold)),
      actions: [
        IconButton(tooltip: 'Create group', onPressed: _newGroup, icon: const Icon(Icons.group_add_outlined, color: _winnaBlue)),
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
                trailing: item.isGroup
                    ? const Icon(Icons.groups_outlined, color: _winnaBlue)
                    : item.unreadCount > 0
                    ? CircleAvatar(radius: 11, backgroundColor: _winnaBlue, child: Text('${item.unreadCount}', style: const TextStyle(color: Colors.white, fontSize: 11)))
                    : const Icon(Icons.chevron_right, color: Colors.black38),
                onTap: () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => WinnaChatScreen(conversationId: item.id, title: item.title, isGroup: item.isGroup, canManageGroup: item.canManageGroup, membersCanSendMessages: item.membersCanSendMessages, membersCanAddMembers: item.membersCanAddMembers, memberCount: item.memberCount, groupMembers: item.members),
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
  const WinnaChatScreen({super.key, required this.conversationId, required this.title, this.isGroup = false, this.canManageGroup = false, this.membersCanSendMessages = true, this.membersCanAddMembers = false, this.memberCount = 0, this.groupMembers = const []});
  final String conversationId;
  final String title;
  final bool isGroup, canManageGroup;
  final bool membersCanSendMessages, membersCanAddMembers;
  final int memberCount;
  final List<Map<String, dynamic>> groupMembers;
  @override
  State<WinnaChatScreen> createState() => _WinnaChatScreenState();
}

class _WinnaChatScreenState extends State<WinnaChatScreen> {
  bool get _canSendMessages => !widget.isGroup || _membersCanSendMessages || _canManageGroup;
  final _service = WinnaMessagesService();
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _recorder = AudioRecorder();
  bool _recording = false;
  Timer? _refreshTimer;
  StreamSubscription<Map<String, dynamic>>? _eventSubscription;
  Timer? _presenceTimer;
  Timer? _heartbeatTimer;
  Timer? _typingStopTimer;
  String _presenceLabel = 'Checking status...';
  String _typingLabel = '';
  List<WinnaChatMessage> _messages = const [];
  bool _loading = true;
  bool _sending = false;
  bool _uploadingMedia = false;
  double? _uploadProgress;
  String _uploadStage = 'Preparing upload…';
  late bool _membersCanSendMessages;
  late bool _membersCanAddMembers;
  late bool _canManageGroup;
  late List<Map<String, dynamic>> _groupMembers;
  late int _groupMemberCount;
  late String _groupTitle;
  String? _error;

  @override
  void initState() {
    super.initState();
    _membersCanSendMessages = widget.membersCanSendMessages;
    _membersCanAddMembers = widget.membersCanAddMembers;
    _canManageGroup = widget.canManageGroup;
    _groupMembers = List<Map<String, dynamic>>.from(widget.groupMembers);
    _groupMemberCount = widget.memberCount > 0 ? widget.memberCount : widget.groupMembers.length;
    _groupTitle = widget.title;
    _load();
    _refreshTimer = Timer.periodic(const Duration(seconds: 45), (_) => _load(silent: true));
    _listenForMessageEvents();
    _presenceTimer = Timer.periodic(const Duration(seconds: 3), (_) => _loadPresence());
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 20), (_) => _sendHeartbeat());
    _sendHeartbeat();
    _loadPresence();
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

  void _listenForMessageEvents() {
    _eventSubscription?.cancel();
    _eventSubscription = _service.messageEvents().listen((event) {
      if (event['event'] != 'message') return;
      final data = event['data'];
      if (data is Map && data['conversationId']?.toString() == widget.conversationId) {
        _load(silent: true);
      }
    }, onError: (_) {
      // The slower refresh timer remains as a reliable fallback if SSE disconnects.
    });
  }

  Future<void> _sendHeartbeat() async {
    try { await _service.heartbeat(); } catch (_) {}
  }

  Future<void> _loadPresence() async {
    try {
      final data = await _service.fetchPresence(widget.conversationId);
      final members = data['members'] is List ? data['members'] as List : const [];
      final typing = data['typing'] is List ? data['typing'] as List : const [];
      final names = typing.whereType<Map>().map((item) => item['displayName']?.toString() ?? 'Someone').toList();
      String label = 'Offline';
      if (members.isNotEmpty && members.first is Map) {
        final member = Map<String, dynamic>.from(members.first as Map);
        if (member['online'] == true) {
          label = 'Online';
        } else {
          final lastSeen = DateTime.tryParse(member['lastSeenAt']?.toString() ?? '');
          if (lastSeen != null) {
            final minutes = DateTime.now().difference(lastSeen.toLocal()).inMinutes;
            label = minutes < 1 ? 'Last seen just now' : 'Last seen $minutes min ago';
          } else {
            label = 'Offline';
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _presenceLabel = label;
        _typingLabel = names.isEmpty ? '' : names.length == 1 ? '${names.first} is typing...' : 'Several people are typing...';
      });
    } catch (_) {}
  }

  Future<void> _updateTyping(bool value) async {
    try { await _service.setTyping(widget.conversationId, value); } catch (_) {}
  }

  void _onTypingChanged(String value) {
    if (!_canSendMessages) return;
    if (value.trim().isEmpty) {
      _typingStopTimer?.cancel();
      _updateTyping(false);
      return;
    }
    _updateTyping(true);
    _typingStopTimer?.cancel();
    _typingStopTimer = Timer(const Duration(seconds: 3), () {
      _service.setTyping(widget.conversationId, false);
    });
  }

  Future<void> _refreshGroupDetails() async {
    try {
      final conversations = await _service.fetchConversations();
      WinnaConversation? group;
      for (final item in conversations) {
        if (item.id == widget.conversationId) {
          group = item;
          break;
        }
      }
      if (group == null || !mounted) return;
      final selectedGroup = group;
      setState(() {
        _groupMembers = List<Map<String, dynamic>>.from(selectedGroup.members);
        _groupMemberCount = selectedGroup.memberCount;
        _membersCanSendMessages = selectedGroup.membersCanSendMessages;
        _membersCanAddMembers = selectedGroup.membersCanAddMembers;
        _canManageGroup = selectedGroup.canManageGroup;
        _groupTitle = selectedGroup.title;
      });
    } catch (_) {}
  }

  Future<void> _showGroupInfo() async {
    if (!widget.isGroup) return;
    await _refreshGroupDetails();
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(width: 42, height: 4, decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(8)))),
              const SizedBox(height: 16),
              Text(_groupTitle, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('${_groupMemberCount} members', style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 16),
              const Text('Members', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (_groupMembers.isEmpty)
                const Padding(padding: EdgeInsets.all(16), child: Text('Member details are not available yet.')),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _groupMembers.length,
                  itemBuilder: (context, index) {
                    final member = _groupMembers[index];
                    final profile = member['profile'] is Map ? Map<String, dynamic>.from(member['profile'] as Map) : <String, dynamic>{};
                    final name = profile['displayName']?.toString().trim().isNotEmpty == true
                        ? profile['displayName'].toString() : (profile['username']?.toString() ?? 'WINNA member');
                    final username = profile['username']?.toString() ?? '';
                    final role = member['role']?.toString() ?? 'MEMBER';
                    final initials = name.trim().isEmpty ? 'W' : name.trim().substring(0, 1).toUpperCase();
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        radius: 23,
                        backgroundColor: const Color(0xFFE2F4FF),
                        backgroundImage: (profile['avatarUrl']?.toString().isNotEmpty == true)
                            ? NetworkImage(profile['avatarUrl'].toString()) : null,
                        child: profile['avatarUrl']?.toString().isNotEmpty == true
                            ? null
                            : Text(initials, style: const TextStyle(color: _winnaBlue, fontWeight: FontWeight.bold)),
                      ),
                      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: username.isEmpty ? null : Text('@$username'),
                      trailing: Text(role == 'ADMIN' ? 'Admin' : 'Member',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: role == 'ADMIN' ? _winnaBlue : Colors.black54)),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _manageGroup(String action) async {
    if (!widget.isGroup) return;
    if (action != 'add' && !_canManageGroup) return;
    if (action == 'add' && !_canManageGroup && !_membersCanAddMembers) return;
    final controller = TextEditingController();
    final isRename = action == 'rename';
    final isAdd = action == 'add';
    final isPromote = action == 'promote';
    final title = isRename ? 'Rename group'
        : isAdd ? 'Add members'
        : action == 'remove' ? 'Remove member'
        : isPromote ? 'Make administrator' : action == 'transfer' ? 'Transfer admin ownership' : 'Remove administrator';
    final hint = isRename ? 'New group name'
        : isAdd ? 'Usernames separated by commas' : 'Member username';
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
          textCapitalization: isRename ? TextCapitalization.words : TextCapitalization.none,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    final input = value?.trim() ?? '';
    controller.dispose();
    if (input.isEmpty || !mounted) return;
    try {
      if (isRename) {
        await _service.renameGroup(widget.conversationId, input);
        if (mounted) setState(() => _groupTitle = input);
      } else if (isAdd) {
        final names = input.split(',').map((name) => name.trim()).where((name) => name.isNotEmpty).toList();
        await _service.addGroupMembers(widget.conversationId, names);
      } else if (action == 'remove') {
        await _service.removeGroupMember(widget.conversationId, input);
      } else if (action == 'transfer') {
        await _service.transferGroupAdmin(widget.conversationId, input);
      } else {
        await _service.setGroupAdmin(widget.conversationId, input, isPromote);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$title successful.')));
      await _load();
      await _loadPresence();
      await _refreshGroupDetails();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _editGroupPermissions() async {
    if (!widget.isGroup || !_canManageGroup) return;
    var allowMessages = _membersCanSendMessages;
    var allowAdding = _membersCanAddMembers;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Group permissions'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('All members can send messages'),
                subtitle: const Text('Turn off to let admins send messages only.'),
                value: allowMessages,
                activeColor: _winnaBlue,
                onChanged: (value) => setDialogState(() => allowMessages = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('All members can add people'),
                subtitle: const Text('Turn off to restrict adding members to admins.'),
                value: allowAdding,
                activeColor: _winnaBlue,
                onChanged: (value) => setDialogState(() => allowAdding = value),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    try {
      await _service.updateGroupSettings(
        widget.conversationId,
        membersCanSendMessages: allowMessages,
        membersCanAddMembers: allowAdding,
      );
      if (!mounted) return;
      setState(() {
        _membersCanSendMessages = allowMessages;
        _membersCanAddMembers = allowAdding;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Group permissions updated.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _leaveGroup() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Leave group?'),
        content: const Text('You will no longer receive messages from this group.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Leave group')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _service.leaveGroup(widget.conversationId);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _pickAttachment() async {
    if (!_canSendMessages) return;
    var uploading = false;
    try {
      if (_sending) return;
      final result = await FilePicker.platform.pickFiles(type: FileType.any);
      if (result == null || result.files.single.path == null) return;
      final picked = result.files.single;
      final ext = (picked.extension ?? '').toLowerCase();
      const mimeByExtension = <String,String>{'jpg':'image/jpeg','jpeg':'image/jpeg','png':'image/png','webp':'image/webp','mp4':'video/mp4','webm':'video/webm','mp3':'audio/mpeg','m4a':'audio/mp4','ogg':'audio/ogg','wav':'audio/wav','pdf':'application/pdf'};
      final mime = mimeByExtension[ext];
      if (mime == null) throw const WinnaMessageException('This file format is not supported in WINNA chat yet.');
      setState(() {
        _sending = true;
        _uploadingMedia = true;
        _uploadProgress = 0;
        _uploadStage = 'Preparing upload…';
      });
      uploading = true;
      final assetId = await _service.uploadAttachment(
        File(picked.path!),
        fileName: picked.name,
        mimeType: mime,
        onProgress: (progress, stage) {
          if (!mounted) return;
          setState(() {
            _uploadProgress = progress;
            _uploadStage = stage;
          });
        },
      );
      await _service.sendMessage(widget.conversationId, '', attachmentAssetIds: [assetId]);
      await _load(silent: true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (uploading && mounted) setState(() { _sending = false; _uploadingMedia = false; _uploadProgress = null; });
    }
  }

  Future<void> _toggleVoiceRecording() async {
    if (_sending || !_canSendMessages) return;
    var uploading = false;
    try {
      if (!_recording) {
        if (!await _recorder.hasPermission()) throw const WinnaMessageException('Microphone permission is required to record a voice message.');
        final path = '${Directory.systemTemp.path}/winna_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
        if (mounted) setState(() => _recording = true);
        return;
      }
      final path = await _recorder.stop();
      if (mounted) setState(() { _recording = false; _sending = true; _uploadingMedia = true; _uploadProgress = 0; _uploadStage = 'Preparing upload…'; });
      uploading = true;
      if (path == null) return;
      final file = File(path);
      final assetId = await _service.uploadAttachment(
        file,
        fileName: 'Voice message.m4a',
        mimeType: 'audio/mp4',
        onProgress: (progress, stage) {
          if (!mounted) return;
          setState(() {
            _uploadProgress = progress;
            _uploadStage = stage;
          });
        },
      );
      await _service.sendMessage(widget.conversationId, '', attachmentAssetIds: [assetId]);
      await _load(silent: true);
    } catch (error) {
      if (mounted) {
        setState(() => _recording = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (uploading && mounted) setState(() => _sending = false);
    }
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending || !_canSendMessages) return;
    setState(() => _sending = true);
    try {
      _typingStopTimer?.cancel();
      await _updateTyping(false);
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
    _eventSubscription?.cancel();
    _presenceTimer?.cancel();
    _heartbeatTimer?.cancel();
    _typingStopTimer?.cancel();
    _controller.dispose();
    _scrollController.dispose();
    unawaited(_recorder.dispose());
    _service.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GestureDetector(onTap: widget.isGroup ? _showGroupInfo : null, child: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.bold))),
        Text(_typingLabel.isNotEmpty ? _typingLabel : _presenceLabel,
          style: TextStyle(fontSize: 11, color: _typingLabel.isNotEmpty ? _winnaBlue : Colors.black54)),
      ]),
      actions: [
        if (widget.isGroup)
          PopupMenuButton<String>(
            tooltip: 'Group settings',
            onSelected: (value) {
              if (value == 'leave') {
                _leaveGroup();
              } else if (value == 'transfer') {
                _manageGroup('transfer');
              } else if (value == 'permissions') {
                _editGroupPermissions();
              } else {
                _manageGroup(value);
              }
            },
            itemBuilder: (_) => [
              if (_canManageGroup) ...const [
                PopupMenuItem(value: 'rename', child: Text('Rename group')),
                PopupMenuItem(value: 'add', child: Text('Add members')),
                PopupMenuItem(value: 'remove', child: Text('Remove member')),
                PopupMenuItem(value: 'promote', child: Text('Make administrator')),
                PopupMenuItem(value: 'demote', child: Text('Remove administrator')),
                PopupMenuItem(value: 'transfer', child: Text('Transfer admin ownership')),
                PopupMenuItem(value: 'permissions', child: Text('Group permissions')),
              ] else if (_membersCanAddMembers)
                const PopupMenuItem(value: 'add', child: Text('Add members')),
              const PopupMenuItem(value: 'leave', child: Text('Leave group')),
            ],
          ),
      ],
    ),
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
                            alignment: message.isMine ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
                              margin: const EdgeInsets.only(bottom: 9),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: message.isMine ? const Color(0xFFE2F4FF) : _winnaPanel,
                                borderRadius: BorderRadius.circular(17),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (widget.isGroup && !message.isMine)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 4),
                                      child: Text(message.senderName, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF075985))),
                                    ),
                                  if (message.body.isNotEmpty) Text(message.body, style: const TextStyle(color: Color(0xFF111827))),
                                  ...message.attachments.map((attachment) => Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: _WinnaAttachmentView(attachment: attachment),
                                  )),
                                  if (message.isMine && message.receiptLabel.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 5),
                                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                                        Icon(
                                          message.readCount == message.receiptTotal && message.receiptTotal > 0
                                              ? Icons.done_all
                                              : message.deliveredCount > 0 ? Icons.done_all : Icons.done,
                                          size: 14,
                                          color: message.readCount == message.receiptTotal && message.receiptTotal > 0
                                              ? _winnaBlue : Colors.black45,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(message.receiptLabel, style: const TextStyle(fontSize: 11, color: Colors.black54)),
                                      ]),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
      ),
      if (!_canSendMessages)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          color: const Color(0xFFFFF7E6),
          child: const Text('Only group administrators can send messages in this group.', style: TextStyle(color: Color(0xFF8A5A00), fontSize: 12)),
        ),
      if (_uploadingMedia)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            children: [
              SizedBox(
                width: 38,
                height: 38,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: _uploadProgress,
                        strokeWidth: 4,
                        backgroundColor: const Color(0xFFE5E7EB),
                        valueColor: const AlwaysStoppedAnimation<Color>(_winnaBlue),
                      ),
                    ),
                    Text(
                      _uploadProgress == null
                          ? '…'
                          : '${(_uploadProgress! * 100).round()}%',
                      style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _uploadStage,
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ),
            ],
          ),
        ),
      SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFE5E7EB)))),
          child: Row(children: [
            IconButton(tooltip: 'Attach file', onPressed: _sending || !_canSendMessages ? null : _pickAttachment, icon: const Icon(Icons.attach_file, color: _winnaBlue)),
            IconButton(tooltip: _recording ? 'Stop and send voice message' : 'Record voice message', onPressed: _canSendMessages ? _toggleVoiceRecording : null, icon: Icon(_recording ? Icons.stop_circle : Icons.mic, color: _recording ? Colors.red : _winnaBlue)),
            Expanded(
              child: TextField(
                controller: _controller,
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: !_canSendMessages ? 'Messaging is restricted to admins' : _recording ? 'Recording voice message...' : 'Message...',
                  filled: true,
                  fillColor: _winnaPanel,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                ),
                enabled: _canSendMessages,
                onChanged: _onTypingChanged,
                onSubmitted: (_) => _send(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _sending || _recording || !_canSendMessages ? null : _send,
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


class _WinnaAttachmentView extends StatefulWidget {
  const _WinnaAttachmentView({required this.attachment});
  final WinnaMessageAttachment attachment;

  @override
  State<_WinnaAttachmentView> createState() => _WinnaAttachmentViewState();
}

class _WinnaAttachmentViewState extends State<_WinnaAttachmentView> {
  AudioPlayer? _audioPlayer;
  VideoPlayerController? _videoController;
  final WinnaMessagesService _playbackService = WinnaMessagesService();
  bool _audioPlaying = false;
  Future<void>? _videoInit;

  @override
  void initState() {
    super.initState();
    if (widget.attachment.kind == 'VIDEO') {
      _videoInit = _initializeAuthorizedVideo();
    }
  }

  Future<void> _initializeAuthorizedVideo() async {
    final playback = await _playbackService.createAuthorizedAttachmentPlayback(widget.attachment.id);
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(playback['url'] as String),
      httpHeaders: Map<String, String>.from(playback['headers'] as Map),
    );
    _videoController = controller;
    await controller.initialize();
  }

  Future<void> _toggleAudio() async {
    final url = widget.attachment.downloadUrl;
    if (url.isEmpty) return;
    _audioPlayer ??= AudioPlayer();
    if (_audioPlaying) {
      await _audioPlayer!.pause();
      if (mounted) setState(() => _audioPlaying = false);
    } else {
      await _audioPlayer!.play(UrlSource(url));
      if (mounted) setState(() => _audioPlaying = true);
      _audioPlayer!.onPlayerComplete.listen((_) {
        if (mounted) setState(() => _audioPlaying = false);
      });
    }
  }

  @override
  void dispose() {
    if (_audioPlayer != null) unawaited(_audioPlayer!.dispose());
    if (_videoController != null) unawaited(_videoController!.dispose());
    _playbackService.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.attachment;
    if (item.downloadUrl.isEmpty) return Text(item.fileName, style: const TextStyle(color: Colors.black54));
    if (item.kind == 'IMAGE') {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.network(item.downloadUrl, width: 220, height: 170, fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const SizedBox(width: 220, height: 70, child: Center(child: Icon(Icons.broken_image_outlined)))),
      );
    }
    if (item.kind == 'VIDEO') {
      return FutureBuilder<void>(
        future: _videoInit,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done || _videoController == null) {
            return const SizedBox(width: 220, height: 120, child: Center(child: CircularProgressIndicator()));
          }
          if (snapshot.hasError) return const Text('Video preview unavailable');
          return SizedBox(
            width: 220,
            child: Column(children: [
              AspectRatio(aspectRatio: _videoController!.value.aspectRatio, child: VideoPlayer(_videoController!)),
              IconButton(onPressed: () => setState(() {
                _videoController!.value.isPlaying ? _videoController!.pause() : _videoController!.play();
              }), icon: Icon(_videoController!.value.isPlaying ? Icons.pause_circle : Icons.play_circle, color: _winnaBlue, size: 34)),
            ]),
          );
        },
      );
    }
    if (item.kind == 'AUDIO') {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(onPressed: _toggleAudio, icon: Icon(_audioPlaying ? Icons.pause_circle : Icons.play_circle, color: _winnaBlue, size: 32)),
        Flexible(child: Text(item.fileName, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ]);
    }
    return InkWell(
      onTap: () => launchUrl(Uri.parse(item.downloadUrl), mode: LaunchMode.externalApplication),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.description_outlined, color: _winnaBlue),
        const SizedBox(width: 7),
        Flexible(child: Text(item.fileName, maxLines: 1, overflow: TextOverflow.ellipsis)),
        const Icon(Icons.open_in_new, size: 15),
      ]),
    );
  }
}
