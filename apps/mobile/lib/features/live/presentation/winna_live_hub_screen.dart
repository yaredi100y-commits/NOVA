import 'dart:async';
import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';
import '../data/winna_live_service.dart';

const _liveBlue = Color(0xFF20BFFF);
const _livePurple = Color(0xFF8B5CF6);
const _liveNavy = Color(0xFF14243A);

class WinnaLiveHubScreen extends StatefulWidget {
  const WinnaLiveHubScreen({super.key});
  @override
  State<WinnaLiveHubScreen> createState() => _WinnaLiveHubScreenState();
}
class _WinnaLiveHubScreenState extends State<WinnaLiveHubScreen> {
  late final WinnaLiveService _service;
  final TextEditingController _title = TextEditingController();
  List<Map<String,dynamic>> _sessions = [];
  bool _loading = true, _starting = false;
  String? _error;

  @override
  void initState() { super.initState(); _service = WinnaLiveService(); _load(); }
  Future<void> _load() async {
    if (!mounted) return;
    setState(() { _loading = true; _error = null; });
    try { final value = await _service.fetchActive(); if (mounted) setState(() => _sessions = value); }
    catch (error) { if (mounted) setState(() => _error = error.toString()); }
    finally { if (mounted) setState(() => _loading = false); }
  }
  Future<void> _startLive() async {
    if (_starting) return;
    setState(() { _starting = true; _error = null; });
    try {
      final result = await _service.start(title: _title.text);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
        WinnaLiveRoomScreen(connection: result, isHost: true, onEnd: _service.end)));
      if (mounted) _load();
    } catch (error) { if (mounted) setState(() => _error = error.toString()); }
    finally { if (mounted) setState(() => _starting = false); }
  }
  Future<void> _join(Map<String,dynamic> session) async {
    try {
      final result = await _service.join(session['id'].toString());
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
        WinnaLiveRoomScreen(connection: result, isHost: false)));
      if (mounted) _load();
    } catch (error) { if (mounted) setState(() => _error = error.toString()); }
  }
  @override
  void dispose() { _title.dispose(); _service.close(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF5F8FC),
    appBar: AppBar(title: const Text('WINNA Live',style: TextStyle(fontWeight: FontWeight.w800)),
      backgroundColor: Colors.white,foregroundColor: _liveNavy,
      actions:[IconButton(onPressed:_load,icon:const Icon(Icons.refresh))]),
    body: RefreshIndicator(onRefresh:_load,child:ListView(padding:const EdgeInsets.all(16),children:[
      Container(padding:const EdgeInsets.all(18),decoration:BoxDecoration(
        gradient:const LinearGradient(colors:[_liveBlue,_livePurple]),borderRadius:BorderRadius.circular(20)),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Row(children:[Icon(Icons.sensors_rounded,color:Colors.white,size:28),SizedBox(width:9),
            Text('Go Live',style:TextStyle(color:Colors.white,fontSize:22,fontWeight:FontWeight.w800))]),
          const SizedBox(height:8),
          const Text('Share a live video with your community.',style:TextStyle(color:Colors.white)),
          const SizedBox(height:14),
          TextField(controller:_title,maxLength:120,decoration:InputDecoration(
            hintText:'Add a live title (optional)',counterText:'',filled:true,fillColor:Colors.white,
            border:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:BorderSide.none))),
          const SizedBox(height:10),
          SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:_starting?null:_startLive,
            style:FilledButton.styleFrom(backgroundColor:_liveNavy,foregroundColor:Colors.white),
            icon:_starting?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2,color:Colors.white)):
              const Icon(Icons.videocam_rounded),label:Text(_starting?'Starting…':'Start Live'))),
        ])),
      const SizedBox(height:24),
      const Text('Live now',style:TextStyle(color:_liveNavy,fontSize:19,fontWeight:FontWeight.w800)),
      const SizedBox(height:10),
      if(_error!=null) Padding(padding:const EdgeInsets.only(bottom:12),child:Text(_error!,style:const TextStyle(color:Colors.red))),
      if(_loading) const Padding(padding:EdgeInsets.all(28),child:Center(child:CircularProgressIndicator(color:_liveBlue)))
      else if(_sessions.isEmpty) const Padding(padding:EdgeInsets.symmetric(vertical:28),
        child:Center(child:Text('No one is live right now.',style:TextStyle(color:Colors.black54))))
      else ..._sessions.map((session)=>Card(color:Colors.white,margin:const EdgeInsets.only(bottom:10),
        child:ListTile(leading:Container(width:46,height:46,
          decoration:const BoxDecoration(shape:BoxShape.circle,gradient:LinearGradient(colors:[_liveBlue,_livePurple])),
          child:const Icon(Icons.person,color:Colors.white)),
          title:Text(session['displayName']?.toString()??'WINNA creator',style:const TextStyle(fontWeight:FontWeight.w700)),
          subtitle:Text(session['title']?.toString().trim().isNotEmpty==true?session['title'].toString():'Live broadcast'),
          trailing:FilledButton(onPressed:()=>_join(session),style:FilledButton.styleFrom(backgroundColor:_liveNavy),child:const Text('Watch'))))),
    ])),
  );
}

class WinnaLiveRoomScreen extends StatefulWidget {
  const WinnaLiveRoomScreen({super.key,required this.connection,required this.isHost,this.onEnd});
  final Map<String,dynamic> connection;
  final bool isHost;
  final Future<void> Function()? onEnd;
  @override
  State<WinnaLiveRoomScreen> createState()=>_WinnaLiveRoomScreenState();
}
class _WinnaLiveRoomScreenState extends State<WinnaLiveRoomScreen> {
  late final Room _room;
  bool _connecting=true,_connected=false,_cameraOn=true,_micOn=true,_ending=false;
  String? _error;
  @override
  void initState(){super.initState();_room=Room();_room.addListener(_roomChanged);_connect();}
  Future<void> _connect() async {
    try {
      final url=widget.connection['serverUrl']?.toString()??'';
      final token=widget.connection['token']?.toString()??'';
      if(url.isEmpty||token.isEmpty) throw StateError('Live credentials are missing.');
      await _room.connect(url,token,roomOptions:const RoomOptions(adaptiveStream:true,dynacast:true));
      if(widget.isHost){await _room.localParticipant?.setCameraEnabled(true);await _room.localParticipant?.setMicrophoneEnabled(true);}
      if (mounted) setState(() { _connected = true; _connecting = false; });
    } catch (error) {
      // A camera/microphone permission failure can happen after the room
      // connects. Tear down any partial connection before offering retry.
      try {
        await _room.disconnect();
      } catch (_) {
        // Preserve the original connection/permission error for the user.
      }
      if (mounted) {
        setState(() {
          _connected = false;
          _error = error.toString();
          _connecting = false;
        });
      }
    }
  }
  void _roomChanged(){if(mounted)setState((){});}
  Future<void> _toggleCamera() async {
    final next = !_cameraOn;
    try {
      await _room.localParticipant?.setCameraEnabled(next);
      if (mounted) setState(() => _cameraOn = next);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Camera could not be ${next ? 'enabled' : 'disabled'}: $error')),
      );
    }
  }
  Future<void> _toggleMic() async {
    final next = !_micOn;
    try {
      await _room.localParticipant?.setMicrophoneEnabled(next);
      if (mounted) setState(() => _micOn = next);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Microphone could not be ${next ? 'enabled' : 'disabled'}: $error')),
      );
    }
  }
  Future<void> _confirmLeave() async {
    if (_ending) return;
    if (!widget.isHost) {
      await _leave();
      return;
    }
    final shouldEnd = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('End your Live?'),
        content: const Text('Your broadcast will end for everyone watching.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Continue Live')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('End Live'),
          ),
        ],
      ),
    );
    if (shouldEnd == true && mounted) await _leave();
  }
  VideoTrack? _videoFor(Participant participant, {bool isLocal = false}) {
    for (final publication in participant.trackPublications.values) {
      if (publication.kind != TrackType.VIDEO || publication.muted) continue;
      // Local publications are not remote subscriptions; requiring
      // "subscribed" for them can hide the host's own camera preview.
      if (!isLocal && !publication.subscribed) continue;
      final track = publication.track;
      if (track is VideoTrack) return track;
    }
    return null;
  }

  Widget _videoSurface() {
    if (widget.isHost) {
      final local = _room.localParticipant;
      final track = local == null ? null : _videoFor(local, isLocal: true);
      if (track != null) {
        return VideoTrackRenderer(track, fit: VideoViewFit.cover);
      }
    } else {
      for (final participant in _room.remoteParticipants.values) {
        final track = _videoFor(participant);
        if (track != null) {
          return VideoTrackRenderer(track, fit: VideoViewFit.cover);
        }
      }
    }

    final message = widget.isHost
        ? 'Your camera is off'
        : 'Waiting for the creator’s video';
    return Container(
      color: const Color(0xFF101827),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            widget.isHost ? Icons.videocam_off : Icons.live_tv,
            color: Colors.white54,
            size: 70,
          ),
          const SizedBox(height: 12),
          Text(
            message,
            style: const TextStyle(color: Colors.white70, fontSize: 15),
          ),
        ],
      ),
    );
  }
  Future<void> _leave() async {
    if (_ending || !mounted) return;
    setState(() => _ending = true);
    try {
      // End the server session before disconnecting the host. If the API
      // request fails, keep the room connected so the host can retry.
      if (widget.isHost) {
        await widget.onEnd?.call();
      }
    } catch (error) {
      if (mounted) {
        setState(() => _ending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not end Live. Please try again: $error'),
            duration: const Duration(seconds: 5),
          ),
        );
      }
      return;
    }

    try {
      await _room.disconnect();
    } catch (error) {
      // The server session is already ended for hosts; still leave the room.
      if (mounted && !widget.isHost) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not disconnect cleanly: $error')),
        );
      }
    }
    if (mounted) Navigator.of(context).pop();
  }
  @override
  void dispose(){_room.removeListener(_roomChanged);unawaited(_room.dispose());super.dispose();}
  @override
  Widget build(BuildContext context)=>Scaffold(backgroundColor:Colors.black,
    body:Stack(fit:StackFit.expand,children:[
      if(_connected)_videoSurface(),
      if(_connecting)const Center(child:CircularProgressIndicator(color:_liveBlue)),
      if(_error!=null)Center(child:Padding(padding:const EdgeInsets.all(24),
        child:Column(mainAxisSize:MainAxisSize.min,children:[
          const Icon(Icons.wifi_off_rounded,color:Colors.white70,size:42),
          const SizedBox(height:12),
          Text('Live connection failed\n$_error',textAlign:TextAlign.center,style:const TextStyle(color:Colors.white)),
          const SizedBox(height:14),
          OutlinedButton.icon(
            onPressed:_ending||_connecting?null:(){setState((){_connecting=true;_error=null;});_connect();},
            icon:const Icon(Icons.refresh),label:const Text('Retry connection'),
            style:OutlinedButton.styleFrom(foregroundColor:Colors.white,side:const BorderSide(color:Colors.white70)),
          ),
        ]))),
      Positioned(top:0,left:0,right:0,child:SafeArea(child:Padding(padding:const EdgeInsets.all(14),
        child:Row(children:[
          Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:6),
            decoration:BoxDecoration(color:Colors.red,borderRadius:BorderRadius.circular(7)),
            child:const Text('LIVE',style:TextStyle(color:Colors.white,fontWeight:FontWeight.w800))),
          const SizedBox(width:10),
          Expanded(child:Text(widget.connection['session'] is Map?
            (widget.connection['session']['title']?.toString()??'WINNA Live'):'WINNA Live',
            maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w700))),
          IconButton(onPressed:_confirmLeave,icon:const Icon(Icons.close,color:Colors.white)),
        ])))),
      if(_connected&&widget.isHost)Positioned(left:0,right:0,bottom:0,
        child:SafeArea(child:Padding(padding:const EdgeInsets.all(22),
          child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
            _LiveControl(icon:_micOn?Icons.mic:Icons.mic_off,label:'Mic',onTap:_toggleMic),
            const SizedBox(width:24),
            _LiveControl(icon:_cameraOn?Icons.videocam:Icons.videocam_off,label:'Camera',onTap:_toggleCamera),
            const SizedBox(width:24),
            _LiveControl(icon:Icons.stop_circle,label:'End',danger:true,onTap:_confirmLeave),
          ])))),
      if(_connected&&!widget.isHost)const Positioned(bottom:24,left:0,right:0,
        child:SafeArea(child:Center(child:Text('You are watching live',style:TextStyle(color:Colors.white70))))),
    ]));
}
class _LiveControl extends StatelessWidget {
  const _LiveControl({required this.icon,required this.label,required this.onTap,this.danger=false});
  final IconData icon;final String label;final VoidCallback onTap;final bool danger;
  @override
  Widget build(BuildContext context)=>Column(mainAxisSize:MainAxisSize.min,children:[
    Material(color:danger?Colors.red:Colors.white24,shape:const CircleBorder(),
      child:IconButton(onPressed:onTap,icon:Icon(icon,color:Colors.white),iconSize:25)),
    const SizedBox(height:5),Text(label,style:const TextStyle(color:Colors.white,fontSize:12)),
  ]);
}
