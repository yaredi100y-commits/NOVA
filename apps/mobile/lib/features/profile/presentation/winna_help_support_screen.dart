import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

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
            decoration: BoxDecoration(
              color: _helpPanel,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Still need help?',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 6),
                const Text(
                  'Send feedback using your device share options. You choose where to send it; WINNA does not create a support ticket from this action.',
                  style: TextStyle(color: Colors.black54, height: 1.4),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _shareFeedback,
                    icon: const Icon(Icons.feedback_outlined),
                    label: const Text('Share feedback'),
                  ),
                ),
              ],
            ),
          ),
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

  Future<void> _shareFeedback() async {
    await Share.share(
      'WINNA Help & Support feedback\n\n'
      'Please describe the issue or suggestion:\n',
      subject: 'WINNA feedback',
    );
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
