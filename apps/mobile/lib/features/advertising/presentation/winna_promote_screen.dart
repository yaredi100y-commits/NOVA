import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../data/winna_advertising_service.dart';

const _promoteBlue = Color(0xFF20BFFF);
const _promotePanel = Color(0xFFF3F6FA);

class WinnaPromoteScreen extends StatefulWidget {
  const WinnaPromoteScreen({super.key, this.service});
  final WinnaAdvertisingService? service;
  @override
  State<WinnaPromoteScreen> createState() => _WinnaPromoteScreenState();
}

class _WinnaPromoteScreenState extends State<WinnaPromoteScreen> {
  late final WinnaAdvertisingService _service =
      widget.service ?? WinnaAdvertisingService();
  final _name = TextEditingController();
  final _budget = TextEditingController();
  final _headline = TextEditingController();
  final _body = TextEditingController();
  final _destination = TextEditingController();
  List<Map<String, dynamic>> _campaigns = [];
  bool _loading = true;
  bool _creating = false;
  String? _error;
  String _placement = 'FEED';
  String? _mediaAssetId;
  String? _mediaName;
  double _uploadProgress = 0;
  bool _uploadingMedia = false;
  String? _uploadStatus;

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() {
    _name.dispose(); _budget.dispose(); _headline.dispose();
    _body.dispose(); _destination.dispose();
    if (widget.service == null) _service.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final result = await _service.fetchCampaigns();
      if (!mounted) return;
      setState(() { _campaigns = result; _loading = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = error.toString(); _loading = false; });
    }
  }

  String _status(String value) => value.toLowerCase().replaceAll('_', ' ')
      .split(' ').map((word) => word.isEmpty ? word :
        word[0].toUpperCase() + word.substring(1)).join(' ');

  String _money(dynamic value, dynamic currency) {
    final minor = int.tryParse(value?.toString() ?? '');
    if (minor == null) return 'Budget unavailable';
    return '${currency?.toString() ?? 'TZS'} ${(minor / 100).toStringAsFixed(2)}';
  }


  Future<void> _pickAndUploadMedia() async {
    try {
      final result=await FilePicker.platform.pickFiles(type:FileType.custom,
        allowedExtensions:const ['jpg','jpeg','png','webp','mp4','webm'],
        allowMultiple:false,withData:false);
      if(result==null || result.files.isEmpty) return;
      final file=result.files.single;
      final path=file.path;
      if(path==null || path.isEmpty || file.size<1) throw Exception('Could not read selected file.');
      const types={'jpg':'image/jpeg','jpeg':'image/jpeg','png':'image/png',
        'webp':'image/webp','mp4':'video/mp4','webm':'video/webm'};
      final mime=types[(file.extension??'').toLowerCase()];
      if(mime==null) throw Exception('Unsupported file type.');
      final max=mime.startsWith('image/')?10*1024*1024:500*1024*1024;
      if(file.size>max) throw Exception(mime.startsWith('image/')?'Images must be 10 MB or smaller.':'Videos must be 500 MB or smaller.');
      setState((){_uploadingMedia=true;_uploadProgress=0;_uploadStatus='Preparing secure upload';_mediaAssetId=null;_mediaName=file.name;});
      final id=await _service.uploadCreativeMedia(fileStream:File(path).openRead(),sizeBytes:file.size,filename:file.name,mimeType:mime,
        onProgress:(progress,status){if(mounted)setState((){_uploadProgress=progress;_uploadStatus=status;});});
      if(!mounted)return;
      setState((){_mediaAssetId=id;_uploadingMedia=false;_uploadProgress=1;_uploadStatus='Media is ready';});
    } catch(error) {
      if(!mounted)return;
      setState((){_uploadingMedia=false;_mediaAssetId=null;_uploadStatus=null;});
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Media upload failed: $error')));
    }
  }

  Widget _mediaPicker()=>Container(
    padding:const EdgeInsets.all(12),
    decoration:BoxDecoration(color:Colors.white,border:Border.all(color:const Color(0xFFDCE3EA)),borderRadius:BorderRadius.circular(12)),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Ad image or video',style:TextStyle(fontWeight:FontWeight.w600)),
      const SizedBox(height:5),
      const Text('JPG, PNG, WebP up to 10 MB · MP4, WebM up to 500 MB',style:TextStyle(fontSize:12,color:Colors.black54)),
      if(_mediaName!=null) ...[
        const SizedBox(height:8),
        Row(children:[const Icon(Icons.attach_file,color:_promoteBlue),const SizedBox(width:6),
          Expanded(child:Text(_mediaName!,maxLines:1,overflow:TextOverflow.ellipsis)),
          if(_mediaAssetId!=null) const Icon(Icons.check_circle,color:Colors.green,size:20)]),
      ],
      if(_uploadingMedia) ...[
        const SizedBox(height:10),LinearProgressIndicator(value:_uploadProgress),
        const SizedBox(height:5),Text(_uploadStatus??'Uploading',style:const TextStyle(fontSize:12,color:Colors.black54)),
      ] else if(_uploadStatus!=null) ...[
        const SizedBox(height:5),Text(_uploadStatus!,style:const TextStyle(fontSize:12,color:Colors.green)),
      ],
      const SizedBox(height:8),
      OutlinedButton.icon(onPressed:_creating||_uploadingMedia?null:_pickAndUploadMedia,
        icon:const Icon(Icons.upload_file),label:Text(_mediaAssetId==null?'Choose image or video':'Replace media')),
    ]),
  );

  Future<void> _createAndSubmit() async {
    final name = _name.text.trim();
    final budgetTzs = int.tryParse(_budget.text.trim());
    final headline = _headline.text.trim();
    final url = _destination.text.trim();
    if (name.isEmpty || name.length > 160 || budgetTzs == null ||
        budgetTzs < 1 || budgetTzs > 90071992547409 || headline.isEmpty ||
        headline.length > 120 || _mediaAssetId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Check the campaign name, budget, headline and upload an ad image or video.')));
      return;
    }
    if (url.isNotEmpty && (!url.startsWith('https://') || Uri.tryParse(url) == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Destination link must be a valid HTTPS URL.')));
      return;
    }
    setState(() => _creating = true);
    try {
      final campaign = await _service.createCampaign(
        name: name, totalBudgetMinor: budgetTzs * 100);
      final id = campaign['id']?.toString();
      if (id == null || id.isEmpty) throw Exception('Campaign was created but no ID was returned.');
      await _service.createCreative(
        campaignId: id, name: name, placement: _placement,
        headline: headline, body: _body.text.trim(),
        destinationUrl: url.isEmpty ? null : url,
        mediaAssetId: _mediaAssetId);
      await _service.submitCampaign(id);
      if (!mounted) return;
      _name.clear(); _budget.clear(); _headline.clear();
      _body.clear(); _destination.clear();
      _mediaAssetId=null; _mediaName=null; _uploadStatus=null; _uploadProgress=0;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Campaign submitted for review.')));
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Campaign setup did not finish: $error. A draft may have been saved; refresh to check.')));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Widget _field(TextEditingController controller, String label, {
    String? hint, int maxLines = 1, TextInputType? keyboardType}) =>
      Padding(padding: const EdgeInsets.only(bottom: 12),
        child: TextField(controller: controller, maxLines: maxLines,
          keyboardType: keyboardType,
          decoration: InputDecoration(labelText: label, hintText: hint,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))));

  Widget _createForm() => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: _promotePanel,
      borderRadius: BorderRadius.circular(16)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Create a campaign', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      const SizedBox(height: 12),
      _field(_name, 'Campaign name'),
      _field(_budget, 'Total budget (TZS)', hint: 'Example: 10000',
        keyboardType: TextInputType.number),
      _field(_headline, 'Ad headline'),
      _field(_body, 'Ad description (optional)', maxLines: 3),
      _field(_destination, 'Destination link (optional)', hint: 'https://example.com'),
      _mediaPicker(),
      const SizedBox(height: 12),
      const Text('Ad placement', style: TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      DropdownButtonFormField<String>(
        value: _placement,
        decoration: const InputDecoration(border: OutlineInputBorder()),
        items: const [
          DropdownMenuItem(value: 'FEED', child: Text('Feed')),
          DropdownMenuItem(value: 'VIDEO', child: Text('Video')),
        ],
        onChanged: _creating || _uploadingMedia ? null : (value) {
          if (value != null) setState(() => _placement = value);
        },
      ),
      const SizedBox(height: 8),
      const Text('The budget is reserved for advertising and is separate from Coins. Submission sends the campaign for review; it does not start ad delivery.',
        style: TextStyle(fontSize: 12, color: Colors.black54)),
      const SizedBox(height: 12),
      SizedBox(width: double.infinity,
        child: FilledButton(
          onPressed: _creating ? null : _createAndSubmit,
          child: _creating
            ? const SizedBox(width: 18, height: 18,
                child: CircularProgressIndicator(strokeWidth: 2))
            : const Text('Create and submit for review'),
        )),
    ]),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    appBar: AppBar(title: const Text('Promote'),
      actions: [IconButton(onPressed: _loading || _creating ? null : _load,
        icon: const Icon(Icons.refresh))]),
    body: _loading
      ? const Center(child: CircularProgressIndicator())
      : _error != null
        ? Center(child: Padding(padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.cloud_off_outlined, size: 40, color: _promoteBlue),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              TextButton(onPressed: _load, child: const Text('Try again')),
            ])))
        : RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: _promotePanel,
                    borderRadius: BorderRadius.circular(16)),
                  child: const Column(crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.campaign_outlined, color: _promoteBlue, size: 30),
                      SizedBox(height: 8),
                      Text('Promote your content', style: TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w700)),
                      SizedBox(height: 6),
                      Text('Available to Personal, Artist, Creator and Business accounts. Advertising budget stays separate from Wallet & Coins.'),
                    ]),
                ),
                const SizedBox(height: 16),
                _createForm(),
                const SizedBox(height: 20),
                const Text('YOUR CAMPAIGNS', style: TextStyle(fontSize: 11,
                  letterSpacing: 1.1, color: Colors.black54, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                if (_campaigns.isEmpty)
                  const Padding(padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: Text('No campaigns yet.')))
                else
                  ..._campaigns.map((campaign) => Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(color: _promotePanel,
                      borderRadius: BorderRadius.circular(14)),
                    child: ListTile(
                      title: Text(campaign['name']?.toString() ?? 'Untitled campaign',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text('${_money(campaign['totalBudgetMinor'], campaign['currency'])} · ${campaign['_count'] is Map ? campaign['_count']['creatives'] ?? 0 : 0} creative(s)'),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                        decoration: BoxDecoration(color: Colors.white,
                          borderRadius: BorderRadius.circular(20)),
                        child: Text(_status(campaign['status']?.toString() ?? 'UNKNOWN'),
                          style: const TextStyle(fontSize: 11)),
                      ),
                    ),
                  )),
              ],
            ),
          ),
  );
}
