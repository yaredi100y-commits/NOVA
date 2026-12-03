import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:nova_mobile/features/feed/data/public_feed_service.dart';
import '../data/winna_content_detail_service.dart';
import 'package:nova_mobile/features/auth/data/winna_auth_service.dart';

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
  bool _videoLoading = false;
  final PublicFeedService _playbackService = PublicFeedService();
  final WinnaAuthService _authService = WinnaAuthService();
  final AudioPlayer _audio = AudioPlayer();
  bool _audioPlaying = false;
  String? _mediaError;
  Timer? _playbackRenewalTimer;
  DateTime? _playbackExpiresAt;
  bool _renewingPlayback = false;
  int _playbackGeneration = 0;

  @override
  void initState() { super.initState(); _future = _service.fetch(widget.contentId); }
  Future<void> _prepareVideo() async {
    if (_video != null || _videoLoading) return;
    _videoLoading = true;
    try {
      final accessToken = await _authService.accessToken();
      final playback = await _playbackService.createAuthorizedPlayback(
        contentId: widget.contentId,
        accessToken: accessToken,
      );
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(playback.url),
        httpHeaders: playback.headers,
      );
      await controller.initialize();
      if (!mounted) { await controller.dispose(); return; }
      _video = controller;
      _playbackExpiresAt = playback.expiresAt ??
          DateTime.now().add(Duration(seconds: playback.expiresInSeconds));
      if (mounted) setState(() => _videoLoading = false);
      else await controller.dispose();
    } catch (_) {
      _videoLoading = false;
      if (mounted) setState(() => _mediaError = 'Video could not be played.');
    }
  }
  Future<void> _toggleVideo() async {
    final controller = _video;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isPlaying) {
      _playbackGeneration++;
      _playbackRenewalTimer?.cancel();
      await controller.pause();
    } else {
      final expiry = _playbackExpiresAt;
      if (expiry != null &&
          !expiry.isAfter(DateTime.now().add(const Duration(seconds: 45)))) {
        await _renewPlaybackAuthorization(resumeAfterRenewal: true);
      } else {
        await controller.play();
        _schedulePlaybackRenewal();
      }
    }
    if (mounted) setState(() {});
  }

  void _schedulePlaybackRenewal() {
    _playbackRenewalTimer?.cancel();
    final expiry = _playbackExpiresAt;
    if (expiry == null || !mounted || _video?.value.isPlaying != true) return;
    final seconds = expiry.difference(DateTime.now()).inSeconds - 45;
    _playbackRenewalTimer = Timer(
      Duration(seconds: seconds < 5 ? 5 : seconds),
      () {
        if (mounted && _video?.value.isPlaying == true) {
          _renewPlaybackAuthorization(resumeAfterRenewal: true);
        }
      },
    );
  }

  Future<void> _renewPlaybackAuthorization({
    required bool resumeAfterRenewal,
  }) async {
    if (_renewingPlayback || !mounted) return;
    final oldController = _video;
    if (oldController == null || !oldController.value.isInitialized) return;
    _renewingPlayback = true;
    final generation = _playbackGeneration;
    final position = oldController.value.position;
    final wasPlaying = oldController.value.isPlaying;
    VideoPlayerController? replacement;
    try {
      final accessToken = await _authService.accessToken();
      final playback = await _playbackService.createAuthorizedPlayback(
        contentId: widget.contentId,
        accessToken: accessToken,
      );
      replacement = VideoPlayerController.networkUrl(
        Uri.parse(playback.url),
        httpHeaders: playback.headers,
      );
      await replacement.initialize();
      final duration = replacement.value.duration;
      final resumeAt = position < duration ? position : duration;
      if (resumeAt > Duration.zero) await replacement.seekTo(resumeAt);
      if (!mounted || generation != _playbackGeneration) {
        await replacement.dispose();
        return;
      }
      final shouldPlay = resumeAfterRenewal;
      if (shouldPlay) await replacement.play();
      _video = replacement;
      _playbackExpiresAt = playback.expiresAt ??
          DateTime.now().add(Duration(seconds: playback.expiresInSeconds));
      await oldController.dispose();
      if (shouldPlay) _schedulePlaybackRenewal();
      if (mounted) setState(() {});
    } catch (error) {
      if (replacement != null && !identical(replacement, _video)) {
        await replacement.dispose();
      }
      if (mounted && generation == _playbackGeneration) {
        if (error is PublicFeedException && error.message == 'You do not have permission to watch this video.') {
          _playbackRenewalTimer?.cancel();
          await oldController.pause();
          setState(() => _mediaError = 'You do not have permission to watch this video.');
        } else if (wasPlaying) {
          _playbackRenewalTimer?.cancel();
          _playbackRenewalTimer = Timer(const Duration(seconds: 10), () {
            if (mounted && _video?.value.isPlaying == true) {
              _renewPlaybackAuthorization(resumeAfterRenewal: true);
            }
          });
        }
      }
    } finally {
      _renewingPlayback = false;
    }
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
    _playbackGeneration++;
    _playbackRenewalTimer?.cancel();
    _video?.dispose();
    _playbackService.close();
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
      if(item.type=='VIDEO') _prepareVideo();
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
              IconButton.filled(onPressed:_toggleVideo,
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