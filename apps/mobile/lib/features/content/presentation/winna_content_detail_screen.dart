import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:winna_mobile/features/feed/data/public_feed_service.dart';
import '../data/winna_content_detail_service.dart';

const _detailBlue = Color(0xFF20BFFF);

class WinnaContentDetailScreen extends StatefulWidget {
  const WinnaContentDetailScreen({super.key, required this.contentId});
  final String contentId;
  @override
  State<WinnaContentDetailScreen> createState() => _WinnaContentDetailScreenState();
}
class _WinnaContentDetailScreenState extends State<WinnaContentDetailScreen> {
  final _service = WinnaContentDetailService();
  late Future<PublicContentItem> _future;
  VideoPlayerController? _video;
  final AudioPlayer _audio = AudioPlayer();
  bool _audioPlaying = false;
  String? _mediaError;

  @override
  void initState() { super.initState(); _future = _service.fetch(widget.contentId); }
  Future<void> _prepareVideo(String url) async {
    if (_video != null) return;
    try {
      final controller = VideoPlayerController.networkUrl(Uri.parse(url));
      _video = controller;
      await controller.initialize();
      if (mounted) setState(() {});
    } catch (_) { if (mounted) setState(() => _mediaError = 'Video could not be played.'); }
  }
  Future<void> _toggleAudio(String url) async {
    try {
      if (_audioPlaying) { await _audio.pause(); }
      else { await _audio.play(UrlSource(url)); }
      if (mounted) setState(() => _audioPlaying = !_audioPlaying);
    } catch (_) { if (mounted) setState(() => _mediaError = 'Audio could not be played.'); }
  }
  @override
  void dispose() {
    _video?.dispose();
    _audio.dispose();
    _service.close();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Post', style: TextStyle(fontWeight: FontWeight.bold))),
    body: FutureBuilder<PublicContentItem>(future:_future, builder:(context,s) {
      if(s.connectionState==ConnectionState.waiting) return const Center(child:CircularProgressIndicator());
      if(s.hasError) return Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(
        mainAxisSize:MainAxisSize.min,children:[
          const Icon(Icons.info_outline,color:_detailBlue,size:46),
          const SizedBox(height:12),Text(s.error.toString(),textAlign:TextAlign.center),
          TextButton.icon(onPressed:()=>setState(()=>_future=_service.fetch(widget.contentId)),
            icon:const Icon(Icons.refresh),label:const Text('Retry')),
        ])));
      final item=s.data!;
      final url=item.mediaUrl;
      if(item.type=='VIDEO' && url!=null) _prepareVideo(url);
      return ListView(padding:const EdgeInsets.all(18),children:[
        Row(children:[
          const CircleAvatar(backgroundColor:Color(0xFFEAF8FF),child:Icon(Icons.person_outline,color:_detailBlue)),
          const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(item.authorName ?? 'WINNA user',style:const TextStyle(fontWeight:FontWeight.bold)),
            if(item.username!=null) Text('@${item.username}',style:const TextStyle(color:Colors.black54)),
          ])),
          Text(item.type,style:const TextStyle(color:_detailBlue,fontWeight:FontWeight.w600)),
        ]),
        const SizedBox(height:20),
        if(item.title?.isNotEmpty==true) Text(item.title!,style:Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.bold)),
        if(item.body?.isNotEmpty==true) ...[
          const SizedBox(height:10),Text(item.body!,style:const TextStyle(fontSize:16,height:1.5)),
        ],
        if(url!=null && item.type=='VIDEO') ...[
          const SizedBox(height:18),
          if(_video?.value.isInitialized==true) AspectRatio(aspectRatio:_video!.value.aspectRatio,
            child:Stack(alignment:Alignment.center,children:[
              VideoPlayer(_video!),
              IconButton.filled(onPressed:()=>setState(()=>_video!.value.isPlaying?_video!.pause():_video!.play()),
                icon:Icon(_video!.value.isPlaying?Icons.pause:Icons.play_arrow)),
            ]))
          else const Center(child:CircularProgressIndicator()),
        ],
        if(url!=null && item.type=='AUDIO') ...[
          const SizedBox(height:18),
          Card(color:const Color(0xFFF3F6FA),child:ListTile(
            leading:const Icon(Icons.headphones,color:_detailBlue),
            title:const Text('Audio content'),
            trailing:IconButton(onPressed:()=>_toggleAudio(url),
              icon:Icon(_audioPlaying?Icons.pause_circle:Icons.play_circle,color:_detailBlue,size:34)),
          )),
        ],
        if(_mediaError!=null) Padding(padding:const EdgeInsets.only(top:10),child:Text(_mediaError!,style:const TextStyle(color:Colors.red))),
      ]);
    }),
  );
}