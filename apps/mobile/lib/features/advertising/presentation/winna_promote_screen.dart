import 'package:flutter/material.dart';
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
  List<Map<String, dynamic>> _campaigns = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() {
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

  String _budget(dynamic value, dynamic currency) =>
      '${currency?.toString() ?? 'TZS'} · ${value?.toString() ?? '—'} minor units';

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    appBar: AppBar(title: const Text('Promote'),
      actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh))]),
    body: _loading
      ? const Center(child: CircularProgressIndicator())
      : _error != null
        ? Center(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.cloud_off_outlined, size: 40, color: _promoteBlue),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              TextButton(onPressed: _load, child: const Text('Try again')),
            ]),
          ))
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
                      Text('Promote your content',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      SizedBox(height: 6),
                      Text('Promote is available to Personal, Artist, Creator and Business accounts. Its advertising budget is separate from Wallet & Coins.'),
                      SizedBox(height: 8),
                      Text('Campaign creation, creative submission and payment activation are being completed separately.',
                        style: TextStyle(color: Colors.black54, fontSize: 12)),
                    ]),
                ),
                const SizedBox(height: 18),
                const Text('YOUR CAMPAIGNS', style: TextStyle(fontSize: 11,
                  letterSpacing: 1.1, color: Colors.black54, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                if (_campaigns.isEmpty)
                  const Padding(padding: EdgeInsets.symmetric(vertical: 42),
                    child: Column(children: [
                      Icon(Icons.campaign_outlined, size: 44, color: _promoteBlue),
                      SizedBox(height: 10),
                      Text('No campaigns yet', style: TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 16)),
                      SizedBox(height: 4),
                      Text('Your campaigns will appear here.',
                        style: TextStyle(color: Colors.black54)),
                    ]))
                else
                  ..._campaigns.map((campaign) => Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(color: _promotePanel,
                      borderRadius: BorderRadius.circular(14)),
                    child: ListTile(
                      title: Text(campaign['name']?.toString() ?? 'Untitled campaign',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Padding(padding: const EdgeInsets.only(top: 5),
                        child: Text(_budget(campaign['totalBudgetMinor'], campaign['currency']))),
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
