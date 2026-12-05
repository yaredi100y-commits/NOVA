import 'package:flutter/material.dart';
import '../data/winna_support_service.dart';

const _helpBlue = Color(0xFF20BFFF);
const _helpPanel = Color(0xFFF3F6FA);

class WinnaHelpSupportScreen extends StatefulWidget {
  const WinnaHelpSupportScreen({super.key});

  @override
  State<WinnaHelpSupportScreen> createState() => _WinnaHelpSupportScreenState();
}

class _WinnaHelpSupportScreenState extends State<WinnaHelpSupportScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  final WinnaSupportService _support = WinnaSupportService();
  List<Map<String, dynamic>> _tickets = [];
  bool _loadingTickets = true;
  String? _ticketError;

  @override
  void initState() {
    super.initState();
    _loadTickets();
  }

  Future<void> _loadTickets() async {
    setState(() { _loadingTickets = true; _ticketError = null; });
    try {
      final tickets = await _support.listTickets();
      if (!mounted) return;
      setState(() { _tickets = tickets; _loadingTickets = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() { _ticketError = error.toString().replaceFirst('Exception: ', ''); _loadingTickets = false; });
    }
  }

  static const _topics = <_HelpTopic>[
    _HelpTopic('Account & sign in', [
      _HelpArticle('How do I create a WINNA account?',
        'Open your Profile and choose the sign-in or create-account option. Follow the on-screen steps to register and verify the contact details requested.'),
      _HelpArticle('Can I browse without signing in?',
        'Yes. Public content can be browsed as a guest. Some actions and account areas require you to sign in.'),
      _HelpArticle('How do I secure my account?',
        'Open Settings, then Account Security. Review signed-in devices, sign out sessions you do not recognise, and use a strong unique password.'),
    ]),
    _HelpTopic('Privacy & safety', [
      _HelpArticle('How do I make my profile private?',
        'Open Settings, choose Privacy, and turn on Private Profile. Review the audience controls shown on that screen.'),
      _HelpArticle('How do I manage blocked accounts?',
        'Open Settings and choose Blocked Accounts to review accounts you have blocked and unblock them if you choose.'),
      _HelpArticle('How do I report content or an account?',
        'Open the content or account options menu and choose Report when that option is available. Include accurate information in your report.'),
    ]),
    _HelpTopic('Posts & playback', [
      _HelpArticle('Why is a video not playing smoothly?',
        'Check your internet connection, update WINNA, and review Settings > Content & playback. You can turn autoplay off to reduce automatic video loading.'),
      _HelpArticle('Where can I manage playback preferences?',
        'Open Settings and choose Content & playback to manage autoplay and whether videos start muted.'),
    ]),
    _HelpTopic('Wallet & Coins', [
      _HelpArticle('Where can I see my Coins balance?',
        'Open Settings > Wallet & Coins. The screen shows your available balance and recorded transactions.'),
      _HelpArticle('Why is my transaction history empty?',
        'Only recorded wallet transactions appear there. If you expected a transaction to appear, share feedback from this Help & Support page.'),
    ]),
    _HelpTopic('Notifications & messages', [
      _HelpArticle('How do I control push notifications?',
        'Open Settings > Notifications to manage supported social, message and system push alerts. Important account-security alerts may still be delivered.'),
      _HelpArticle('Where are my messages?',
        'Open Inbox. WINNA keeps in-app conversations and notifications together in that area.'),
    ]),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final visibleTopics = _topics.map((topic) {
      final articles = topic.articles.where((article) =>
        query.isEmpty ||
        topic.title.toLowerCase().contains(query) ||
        article.question.toLowerCase().contains(query) ||
        article.answer.toLowerCase().contains(query)).toList();
      return (topic: topic, articles: articles);
    }).where((item) => item.articles.isNotEmpty).toList();

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Help & Support')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF8FF),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.support_agent, color: _helpBlue, size: 32),
                SizedBox(height: 10),
                Text('How can we help?',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                SizedBox(height: 5),
                Text('Find answers to common questions about using WINNA.',
                  style: TextStyle(color: Colors.black54)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Search help articles',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.isEmpty ? null : IconButton(
                tooltip: 'Clear search',
                onPressed: () {
                  _searchController.clear();
                  setState(() => _query = '');
                },
                icon: const Icon(Icons.close),
              ),
              filled: true,
              fillColor: _helpPanel,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 18),
          if (visibleTopics.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: Text('No help articles match your search.')),
            )
          else
            ...visibleTopics.map((item) => _topicCard(item.topic, item.articles)),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: _helpPanel, borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Still need help?', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 6),
              const Text('Send a support request directly to the WINNA team and track its progress here.',
                style: TextStyle(color: Colors.black54, height: 1.4)),
              const SizedBox(height: 12),
              SizedBox(width: double.infinity, child: FilledButton.icon(
                onPressed: _showCreateTicketDialog,
                icon: const Icon(Icons.add_comment_outlined),
                label: const Text('Create support ticket'),
              )),
            ]),
          ),
          const SizedBox(height: 18),
          Row(children: [
            const Expanded(child: Text('My support requests',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17))),
            IconButton(onPressed: _loadTickets, tooltip: 'Refresh', icon: const Icon(Icons.refresh)),
          ]),
          if (_loadingTickets) const Center(child: Padding(
            padding: EdgeInsets.all(18), child: CircularProgressIndicator())),
          if (!_loadingTickets && _ticketError != null)
            ListTile(leading: const Icon(Icons.info_outline), title: Text(_ticketError!),
              trailing: TextButton(onPressed: _loadTickets, child: const Text('Retry'))),
          if (!_loadingTickets && _ticketError == null && _tickets.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(child: Text('You have not created a support request yet.'))),
          ..._tickets.map(_ticketCard),
        ],
      ),
    );
  }

  Widget _topicCard(_HelpTopic topic, List<_HelpArticle> articles) =>
    Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: _helpPanel,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          leading: const Icon(Icons.help_outline, color: _helpBlue),
          title: Text(topic.title,
            style: const TextStyle(fontWeight: FontWeight.w700)),
          children: articles.map((article) => ExpansionTile(
            tilePadding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            title: Text(article.question,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            children: [Align(
              alignment: Alignment.centerLeft,
              child: Text(article.answer,
                style: const TextStyle(color: Colors.black54, height: 1.5)),
            )],
          )).toList(),
        ),
      ),
    );

  Widget _ticketCard(Map<String, dynamic> ticket) {
    final status = ticket['status']?.toString() ?? 'OPEN';
    final number = ticket['ticketNumber']?.toString() ?? '';
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      child: ListTile(
        leading: const Icon(Icons.confirmation_number_outlined, color: _helpBlue),
        title: Text(ticket['subject']?.toString() ?? 'Support request',
          maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text('$number • ${status.replaceAll('_', ' ')}'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openTicket(ticket['id']?.toString() ?? ''),
      ),
    );
  }

  Future<void> _showCreateTicketDialog() async {
    final subject = TextEditingController();
    final message = TextEditingController();
    String category = 'OTHER';
    final formKey = GlobalKey<FormState>();
    final submit = await showDialog<bool>(context: context, builder: (dialogContext) =>
      StatefulBuilder(builder: (context, refresh) => AlertDialog(
        title: const Text('New support request'),
        content: Form(key: formKey, child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: category,
              decoration: const InputDecoration(labelText: 'Category'),
              items: const [
                DropdownMenuItem(value: 'ACCOUNT', child: Text('Account')),
                DropdownMenuItem(value: 'LOGIN', child: Text('Sign in')),
                DropdownMenuItem(value: 'PAYMENTS', child: Text('Payments')),
                DropdownMenuItem(value: 'CONTENT', child: Text('Content')),
                DropdownMenuItem(value: 'SAFETY', child: Text('Safety')),
                DropdownMenuItem(value: 'BUG', child: Text('Technical issue')),
                DropdownMenuItem(value: 'OTHER', child: Text('Other')),
              ],
              onChanged: (value) => refresh(() => category = value ?? 'OTHER'),
            ),
            TextFormField(controller: subject, maxLength: 120,
              decoration: const InputDecoration(labelText: 'Subject'),
              validator: (value) => (value == null || value.trim().length < 4)
                ? 'Enter at least 4 characters' : null),
            TextFormField(controller: message, minLines: 3, maxLines: 6, maxLength: 4000,
              decoration: const InputDecoration(labelText: 'Describe the issue'),
              validator: (value) => (value == null || value.trim().length < 10)
                ? 'Enter at least 10 characters' : null),
          ],
        ))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            if (formKey.currentState?.validate() ?? false) Navigator.pop(dialogContext, true);
          }, child: const Text('Submit')),
        ],
      )));
    if (submit == true) {
      try {
        await _support.createTicket(category: category, subject: subject.text, message: message.text);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Support request submitted.')));
        await _loadTickets();
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', ''))));
      }
    }
    subject.dispose();
    message.dispose();
  }

  Future<void> _openTicket(String id) async {
    if (id.isEmpty) return;
    final replyController = TextEditingController();
    try {
      final ticket = await _support.getTicket(id);
      if (!mounted) return;
      final messages = ticket['messages'] is List
        ? (ticket['messages'] as List).whereType<Map>().toList() : <Map>[];
      await showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(
        title: Text(ticket['ticketNumber']?.toString() ?? 'Support request'),
        content: SizedBox(width: double.maxFinite, child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min,
            children: [
              Text(ticket['subject']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text('Status: ${(ticket['status']?.toString() ?? '').replaceAll('_', ' ')}',
                style: const TextStyle(color: Colors.black54)),
              const Divider(height: 24),
              ...messages.map((item) => Container(
                width: double.infinity, margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: _helpPanel, borderRadius: BorderRadius.circular(10)),
                child: Text(item['body']?.toString() ?? ''),
              )),
              const SizedBox(height: 8),
              TextField(controller: replyController, minLines: 2, maxLines: 4, maxLength: 4000,
                decoration: const InputDecoration(
                  labelText: 'Reply to support',
                  border: OutlineInputBorder(),
                )),
            ],
          ),
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close')),
          FilledButton(
            onPressed: () async {
              final reply = replyController.text.trim();
              if (reply.length < 2) return;
              try {
                await _support.sendMessage(id, reply);
                if (!mounted) return;
                Navigator.pop(dialogContext);
                await _loadTickets();
              } catch (error) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(error.toString().replaceFirst('Exception: ', ''))));
              }
            },
            child: const Text('Send reply'),
          ),
        ],
      ));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(error.toString().replaceFirst('Exception: ', ''))));
    } finally {
      replyController.dispose();
    }
  }
}

class _HelpTopic {
  const _HelpTopic(this.title, this.articles);
  final String title;
  final List<_HelpArticle> articles;
}

class _HelpArticle {
  const _HelpArticle(this.question, this.answer);
  final String question;
  final String answer;
}
