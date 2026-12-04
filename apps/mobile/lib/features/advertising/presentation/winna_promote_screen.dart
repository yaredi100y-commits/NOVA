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

  Future<void> _createAndSubmit() async {
    final name = _name.text.trim();
    final budgetTzs = int.tryParse(_budget.text.trim());
    final headline = _headline.text.trim();
    final url = _destination.text.trim();
    if (name.isEmpty || name.length > 160 || budgetTzs == null ||
        budgetTzs < 1 || budgetTzs > 90071992547409 || headline.isEmpty ||
        headline.length > 120) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Check the campaign name, budget and headline.')));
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
        destinationUrl: url.isEmpty ? null : url);
      await _service.submitCampaign(id);
      if (!mounted) return;
      _name.clear(); _budget.clear(); _headline.clear();
      _body.clear(); _destination.clear();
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
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))))));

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
      const Text('Ad placement', style: TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      DropdownButtonFormField<String>(
        value: _placement,
        decoration: const InputDecoration(border: OutlineInputBorder()),
        items: const [
          DropdownMenuItem(value: 'FEED', child: Text('Feed')),
          DropdownMenuItem(value: 'VIDEO', child: Text('Video')),
        ],
        onChanged: _creating ? null : (value) {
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
