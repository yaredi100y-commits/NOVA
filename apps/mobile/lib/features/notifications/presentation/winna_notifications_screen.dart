import 'dart:async';
import 'package:flutter/material.dart';
import '../../messages/data/winna_messages_service.dart';
import '../data/winna_notifications_service.dart';
import '../../messages/presentation/winna_inbox_screen.dart';
import '../../profile/data/winna_profile_service.dart';
import '../../profile/presentation/winna_content_detail_screen.dart';

const _blue = Color(0xFF20BFFF);
const _panel = Color(0xFFF3F6FA);

Future<void> showWinnaNotificationPreferences(BuildContext context) async {
    final service = WinnaNotificationsService();
  Map<String, bool> values;
    try {
      values = await service.fetchPreferences();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())));
      service.close();
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          Future<void> change(String key, bool enabled) async {
            final previous = Map<String, bool>.from(values);
            setSheetState(() => values[key] = enabled);
            try {
              values = await service.updatePreferences({key: enabled});
              setSheetState(() {});
            } catch (e) {
              setSheetState(() => values = previous);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(e.toString())));
            }
          }
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Notification preferences',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  const Text('Choose which push alerts WINNA sends to this device.'),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Social activity'),
                    subtitle: const Text('Follows, likes, comments and replies'),
                    value: values['pushSocial'] ?? true,
                    onChanged: (v) => change('pushSocial', v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Messages'),
                    subtitle: const Text('New direct and group messages'),
                    value: values['pushMessages'] ?? true,
                    onChanged: (v) => change('pushMessages', v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('System updates'),
                    subtitle: const Text('Announcements and account updates'),
                    value: values['pushSystem'] ?? true,
                    onChanged: (v) => change('pushSystem', v),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Important security alerts cannot be turned off. In-app notifications remain available in your Inbox.',
                    style: TextStyle(color: Colors.black54, fontSize: 12),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  service.close();
}


class WinnaNotificationsScreen extends StatefulWidget {
  const WinnaNotificationsScreen({super.key, this.onOpenContent, this.onOpenFollowRequests, required this.onRequireAuth, this.embedded = false});
  final bool embedded;
  final ValueChanged<String>? onOpenContent;
  final VoidCallback? onOpenFollowRequests;
  final Future<bool> Function() onRequireAuth;
  @override
  State<WinnaNotificationsScreen> createState() => _WinnaNotificationsScreenState();
}
class _WinnaNotificationsScreenState extends State<WinnaNotificationsScreen> {
  final _service = WinnaNotificationsService();
  final _eventsService = WinnaMessagesService();
  final _profileService = WinnaProfileService();
  StreamSubscription<Map<String, dynamic>>? _eventSubscription;
  Timer? _fallbackRefresh;
  late Future<List<WinnaNotification>> _future;
  String _filter = 'All';
  @override
  void initState() {
    super.initState();
    _future = _service.fetchNotifications();
    _eventSubscription = _eventsService.messageEvents().listen((event) {
      final type = event['event']?.toString();
      if (type == 'notification' || type == 'notification_read' ||
          type == 'notifications_read_all' || type == 'message') {
        _reload();
      }
    }, onError: (_) {
      // Periodic refresh is retained as a fallback.
    });
    _fallbackRefresh = Timer.periodic(const Duration(seconds: 45), (_) => _reload());
  }
  @override
  void dispose() {
    _fallbackRefresh?.cancel();
    _eventSubscription?.cancel();
    _eventsService.close();
    _service.close();
    _profileService.close();
    super.dispose();
  }
  Future<void> _reload() async { final f = _service.fetchNotifications(); setState(() => _future = f); await f; }
  String _category(WinnaNotification n) {
    if (n.resourceType == 'MESSAGE') return 'Messages';
    if (n.type == 'SYSTEM') return 'System';
    if (n.type.contains('MESSAGE')) return 'Messages';
    if (n.type == 'FOLLOWED' || n.type.startsWith('FOLLOW_') || n.type.contains('COMMENT') || n.type == 'REPLY' || n.type.contains('REACTION')) return 'Social';
    return 'Other';
  }
  IconData _icon(WinnaNotification n) {
    if (n.resourceType == 'MESSAGE') return Icons.chat_bubble_outline;
    if (n.type.startsWith('FOLLOW')) return Icons.person_add_alt_1_outlined;
    if (n.type == 'COMMENT' || n.type == 'REPLY') return Icons.mode_comment_outlined;
    if (n.type.contains('REACTION')) return Icons.favorite_border;
    if (n.type == 'SYSTEM') return Icons.info_outline;
    return Icons.notifications_none;
  }
  String _time(DateTime d) {
    final age = DateTime.now().difference(d);
    if (age.inMinutes < 1) return 'Just now';
    if (age.inHours < 1) return '${age.inMinutes}m ago';
    if (age.inDays < 1) return '${age.inHours}h ago';
    if (age.inDays < 7) return '${age.inDays}d ago';
    return '${d.day}/${d.month}/${d.year}';
  }
  Future<void> _openPreferences() => showWinnaNotificationPreferences(context);

  Future<void> _markAll() async {
    try { await _service.markAllRead(); await _reload(); }
    catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()))); }
  }
  Future<void> _open(WinnaNotification n) async {
    if (!n.isRead) {
      try { await _service.markRead(n.id); await _reload(); }
      catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()))); }
    }
    if (!mounted) return;
    if (n.resourceType == 'COMMENT' && n.resourceId != null) {
      try {
        final target = await _profileService.fetchCommentContext(n.resourceId!);
        if (!mounted) return;
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => WinnaContentDetailScreen(
            profileService: _profileService,
            contentId: target['contentId'].toString(),
            onRequireAuth: widget.onRequireAuth,
            openCommentsOnLoad: true,
            focusCommentId: target['rootCommentId']?.toString(),
          ),
        ));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('This comment is unavailable: $e')));
      }
    } else if (n.resourceType == 'CONTENT' && n.resourceId != null) {
      if (widget.onOpenContent != null) {
        widget.onOpenContent!(n.resourceId!);
      } else {
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => WinnaContentDetailScreen(
            profileService: _profileService,
            contentId: n.resourceId!,
            onRequireAuth: widget.onRequireAuth,
          ),
        ));
      }
    } else if (n.resourceType == 'MESSAGE' && n.resourceId != null) {
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => WinnaChatScreen(conversationId: n.resourceId!, title: 'WINNA conversation'),
      ));
    } else if ((n.resourceType ?? '').toLowerCase() == 'follow_request' ||
        (n.resourceType ?? '').toLowerCase() == 'follow-request') {
      widget.onOpenFollowRequests?.call();
    } else if (n.resourceType == 'COMMENT') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This comment is no longer available.')));
    }
  }
  @override
  Widget build(BuildContext context) {
    const filters = ['All','Social','Messages','System'];
    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: !widget.embedded, toolbarHeight: widget.embedded ? 48 : null, title: widget.embedded ? const Text('Activity', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)) : const Text('Notifications', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [IconButton(tooltip: 'Notification preferences', onPressed: _openPreferences, icon: const Icon(Icons.tune)), TextButton(onPressed: _markAll, child: const Text('Mark all read'))]),
      body: SafeArea(child: Column(children: [
        SizedBox(height: 54, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal:16, vertical:8),
          children: filters.map((f) => Padding(padding: const EdgeInsets.only(right:8), child: ChoiceChip(
            label: Text(f), selected: _filter == f, selectedColor: _blue.withValues(alpha:.18),
            onSelected: (_) => setState(() => _filter = f)))).toList())),
        Expanded(child: FutureBuilder<List<WinnaNotification>>(future:_future, builder:(context,s) {
          if (s.connectionState == ConnectionState.waiting) return const Center(child:CircularProgressIndicator());
          if (s.hasError) return Center(child:Padding(padding:const EdgeInsets.all(28), child:Column(mainAxisSize:MainAxisSize.min, children:[
            const Icon(Icons.notifications_off_outlined,size:48,color:_blue), const SizedBox(height:12),
            const Text('Could not load notifications',style:TextStyle(fontWeight:FontWeight.bold)),
            const SizedBox(height:8), const Text('Check your connection and sign-in session.',textAlign:TextAlign.center,style:TextStyle(color:Colors.black54)),
            TextButton.icon(onPressed:_reload,icon:const Icon(Icons.refresh),label:const Text('Retry'))])));
          final items=(s.data ?? const <WinnaNotification>[]).where((n)=>_filter=='All'||_category(n)==_filter).toList();
          if(items.isEmpty) return RefreshIndicator(onRefresh:_reload,child:ListView(physics:const AlwaysScrollableScrollPhysics(),children:const[
            SizedBox(height:110),Icon(Icons.notifications_none,size:54,color:_blue),
            SizedBox(height:14),Center(child:Text('You are all caught up',style:TextStyle(fontWeight:FontWeight.bold))),
            SizedBox(height:6),Center(child:Text('New activity will appear here.',style:TextStyle(color:Colors.black54)))]));
          return RefreshIndicator(onRefresh:_reload,child:ListView.separated(padding:const EdgeInsets.fromLTRB(14,6,14,24),
            physics:const AlwaysScrollableScrollPhysics(),itemCount:items.length,separatorBuilder:(_,__)=>const SizedBox(height:7),
            itemBuilder:(context,i){final n=items[i];final actor=n.actorName?.trim();
              return Material(color:n.isRead?Colors.white:_panel,borderRadius:BorderRadius.circular(14),child:InkWell(
                borderRadius:BorderRadius.circular(14),onTap:()=>_open(n),child:Padding(padding:const EdgeInsets.all(13),
                  child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    CircleAvatar(backgroundColor:_blue.withValues(alpha:.14),child:Icon(_icon(n),color:_blue)),
                    const SizedBox(width:12),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                      Text(n.title,style:const TextStyle(fontWeight:FontWeight.w700)),const SizedBox(height:4),
                      Text(n.body),const SizedBox(height:5),
                      Text([if(actor!=null&&actor.isNotEmpty)actor,_time(n.createdAt)].join(' · '),style:const TextStyle(color:Colors.black54,fontSize:11))])),
                    if(!n.isRead) Container(width:9,height:9,margin:const EdgeInsets.only(top:5),decoration:const BoxDecoration(color:_blue,shape:BoxShape.circle))
                  ]))));
            }));
        }))
      ])),
    );
  }
}