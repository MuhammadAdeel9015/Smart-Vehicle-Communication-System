import 'package:flutter/material.dart';

import '../constants/app_theme.dart';
import '../models/app_models.dart';
import '../services/api/api_exception.dart';
import '../services/api/message_api_service.dart';
import '../widgets/app_widgets.dart';

enum _MessageFilter { all, normal, urgent, spam }

extension _MessageFilterLabel on _MessageFilter {
  String get label => switch (this) {
        _MessageFilter.all => 'All',
        _MessageFilter.normal => 'Normal',
        _MessageFilter.urgent => 'Urgent',
        _MessageFilter.spam => 'Spam',
      };

  MessageClassification? get classification => switch (this) {
        _MessageFilter.all => null,
        _MessageFilter.normal => MessageClassification.normal,
        _MessageFilter.urgent => MessageClassification.urgent,
        _MessageFilter.spam => MessageClassification.spam,
      };
}

class MessagesScreen extends StatelessWidget {
  const MessagesScreen({
    super.key,
    required this.ownerMode,
    required this.api,
  });

  final bool ownerMode;
  final MessageApiService api;

  @override
  Widget build(BuildContext context) => _MessageListScreen(
        api: api,
        ownerMode: ownerMode,
        title: ownerMode ? 'Received messages' : 'Sent message history',
        subtitle: ownerMode
            ? 'Read anonymous messages sent to your vehicle QR codes.'
            : 'Review messages you sent to vehicle owners.',
        showHistoryLink: ownerMode,
      );
}

class MessageHistoryScreen extends StatelessWidget {
  const MessageHistoryScreen({super.key, required this.api});

  final MessageApiService api;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Message history')),
        body: _MessageListScreen(
          api: api,
          ownerMode: true,
          title: 'All received messages',
          subtitle: 'A complete history of messages for your vehicles.',
        ),
      );
}

class _MessageListScreen extends StatefulWidget {
  const _MessageListScreen({
    required this.api,
    required this.ownerMode,
    required this.title,
    required this.subtitle,
    this.showHistoryLink = false,
  });

  final MessageApiService api;
  final bool ownerMode;
  final String title;
  final String subtitle;
  final bool showHistoryLink;

  @override
  State<_MessageListScreen> createState() => _MessageListScreenState();
}

class _MessageListScreenState extends State<_MessageListScreen> {
  late Future<List<AppMessage>> _messages;
  _MessageFilter _filter = _MessageFilter.all;

  @override
  void initState() {
    super.initState();
    _loadMessages();
  }

  void _loadMessages() {
    _messages = widget.api.history(
      role: widget.ownerMode ? AppRole.owner : AppRole.publicUser,
    );
  }

  @override
  Widget build(BuildContext context) => PageBody(
        children: [
          Greeting(name: widget.title, subtitle: widget.subtitle),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 4,
              children: [
                TextButton.icon(
                  onPressed: () => setState(_loadMessages),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Refresh'),
                ),
                if (widget.showHistoryLink)
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => MessageHistoryScreen(api: widget.api),
                      ),
                    ),
                    icon: const Icon(Icons.history_rounded),
                    label: const Text('Message history'),
                  ),
              ],
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: Wrap(
              spacing: 8,
              children: _MessageFilter.values
                  .map(
                    (filter) => ChoiceChip(
                      label: Text(filter.label),
                      selected: _filter == filter,
                      onSelected: (_) => setState(() => _filter = filter),
                    ),
                  )
                  .toList(),
            ),
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<AppMessage>>(
            future: _messages,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              if (snapshot.hasError) {
                return Column(
                  children: [
                    EmptyState(
                      title: 'Could not load messages',
                      message: _errorMessage(snapshot.error!),
                      icon: Icons.error_outline_rounded,
                    ),
                    TextButton.icon(
                      onPressed: () => setState(_loadMessages),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Try again'),
                    ),
                  ],
                );
              }
              final messages = snapshot.data ?? const <AppMessage>[];
              if (messages.isEmpty) {
                return EmptyState(
                  title: widget.ownerMode
                      ? 'No messages yet'
                      : 'No sent messages yet',
                  message: widget.ownerMode
                      ? 'Messages sent through your vehicle QR codes will appear here.'
                      : 'Messages you send through a vehicle QR code will appear here.',
                  icon: Icons.mark_chat_unread_outlined,
                );
              }
              final selectedClassification = _filter.classification;
              final filteredMessages = selectedClassification == null
                  ? messages
                  : messages
                      .where((message) =>
                          message.classification == selectedClassification)
                      .toList();
              if (filteredMessages.isEmpty) {
                return EmptyState(
                  title: 'No ${_filter.label.toLowerCase()} messages',
                  message: 'Choose All to view every message.',
                  icon: Icons.filter_list_off_rounded,
                );
              }
              return Column(
                children: filteredMessages
                    .map(
                      (message) => _ApiMessageTile(
                        message: message,
                        ownerView: widget.ownerMode,
                        onTap: () => _openMessage(context, message),
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ],
      );

  Future<void> _openMessage(
    BuildContext context,
    AppMessage message,
  ) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MessageDetailsScreen(
          api: widget.api,
          message: message,
          ownerView: widget.ownerMode,
        ),
      ),
    );
    if (mounted) setState(_loadMessages);
  }

  String _errorMessage(Object error) =>
      error is ApiException ? error.message : error.toString();
}

class _ApiMessageTile extends StatelessWidget {
  const _ApiMessageTile({
    required this.message,
    required this.ownerView,
    required this.onTap,
  });

  final AppMessage message;
  final bool ownerView;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final date = message.createdAt;
    final senderLabel = ownerView
        ? message.sentByPublic
            ? 'Anonymous sender'
            : 'Your reply'
        : message.sentByPublic
            ? 'Your sent message'
            : 'Vehicle owner reply';
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: Color(0xFFF1F5F9),
                    child: Icon(
                      Icons.mark_chat_unread_outlined,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      senderLabel,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Text(
                    '${date.day}/${date.month}',
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(message.content,
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [
                  Chip(
                    label: Text(message.category.label),
                    visualDensity: VisualDensity.compact,
                  ),
                  Chip(
                    label: Text(message.classification.label),
                    visualDensity: VisualDensity.compact,
                  ),
                  if (ownerView && !message.isRead)
                    const Chip(
                      label: Text('Unread'),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MessageDetailsScreen extends StatefulWidget {
  const MessageDetailsScreen({
    super.key,
    required this.api,
    required this.message,
    this.ownerView = false,
  });

  final MessageApiService api;
  final AppMessage message;
  final bool ownerView;

  @override
  State<MessageDetailsScreen> createState() => _MessageDetailsScreenState();
}

class _MessageDetailsScreenState extends State<MessageDetailsScreen> {
  late AppMessage _message;
  late final TextEditingController _replyController;
  bool _isMarkingRead = false;
  bool _isSubmittingReply = false;
  String? _readError;
  String? _replyError;
  bool _replySent = false;

  @override
  void initState() {
    super.initState();
    _message = widget.message;
    _replyController = TextEditingController();
    if (widget.ownerView && !_message.isRead) _markRead();
  }

  @override
  void dispose() {
    _replyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _buildApiDetails(context);

  Widget _buildApiDetails(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Message details')),
        body: PageBody(
          children: [
            if (_isMarkingRead) const LinearProgressIndicator(),
            if (_readError != null) ...[
              InfoBanner(text: _readError!, warning: true),
              const SizedBox(height: 12),
            ],
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(
                          backgroundColor: Color(0xFFEFF6FF),
                          child:
                              Icon(Icons.person_outline, color: AppColors.blue),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _messageSenderLabel,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800),
                              ),
                              Text(
                                _formatDate(_message.createdAt),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 28),
                    Text(
                      _message.content,
                      style: const TextStyle(fontSize: 16, height: 1.5),
                    ),
                    const SizedBox(height: 18),
                    _DetailRow(
                      label: 'Category',
                      value: _message.category.label,
                    ),
                    const SizedBox(height: 10),
                    _DetailRow(
                      label: 'Classification',
                      value: _message.classification.label,
                    ),
                    if (_message.classificationConfidence != null) ...[
                      const SizedBox(height: 10),
                      _DetailRow(
                        label: 'Confidence',
                        value:
                            '${(_message.classificationConfidence! * 100).round()}%',
                      ),
                    ],
                    if (_message.classificationReason != null) ...[
                      const SizedBox(height: 10),
                      _DetailRow(
                        label: 'Reason',
                        value: _message.classificationReason!,
                      ),
                    ],
                    if (widget.ownerView) ...[
                      const SizedBox(height: 10),
                      _DetailRow(
                        label: 'Status',
                        value: _message.isRead ? 'Read' : 'Unread',
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (widget.ownerView && _message.sentByPublic) ...[
              const SizedBox(height: 14),
              _buildReplyComposer(),
            ],
            if (!widget.ownerView) ...[
              const SizedBox(height: 14),
              FilledButton.tonalIcon(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_rounded),
                label: const Text('Back to message history'),
              ),
            ],
          ],
        ),
      );

  String get _messageSenderLabel => widget.ownerView
      ? _message.sentByPublic
          ? 'Anonymous sender'
          : 'Your reply'
      : _message.sentByPublic
          ? 'Your sent message'
          : 'Vehicle owner reply';

  Widget _buildReplyComposer() => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Reply to public user',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _replyController,
                minLines: 2,
                maxLines: 5,
                maxLength: 500,
                enabled: !_isSubmittingReply && !_replySent,
                decoration: const InputDecoration(
                  hintText: 'Write a reply...',
                  border: OutlineInputBorder(),
                ),
              ),
              if (_replyError != null) ...[
                const SizedBox(height: 8),
                InfoBanner(text: _replyError!, warning: true),
              ],
              if (_replySent) ...[
                const SizedBox(height: 8),
                const InfoBanner(text: 'Your reply was sent.'),
              ],
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed:
                    _isSubmittingReply || _replySent ? null : _submitReply,
                icon: _isSubmittingReply
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.reply_rounded),
                label: Text(_isSubmittingReply ? 'Sending...' : 'Send reply'),
              ),
            ],
          ),
        ),
      );

  Future<void> _submitReply() async {
    final content = _replyController.text.trim();
    if (content.length < 8) {
      setState(() => _replyError = 'Please enter at least 8 characters.');
      return;
    }
    if (content.length > 500) {
      setState(() => _replyError = 'Replies can be up to 500 characters.');
      return;
    }
    setState(() {
      _isSubmittingReply = true;
      _replyError = null;
    });
    try {
      await widget.api.replyToMessage(_message.id, content: content);
      if (mounted) {
        setState(() {
          _replySent = true;
          _replyController.clear();
        });
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _replyError = error.message);
    } finally {
      if (mounted) setState(() => _isSubmittingReply = false);
    }
  }

  Future<void> _markRead() async {
    setState(() {
      _isMarkingRead = true;
      _readError = null;
    });
    try {
      final updated = await widget.api.markRead(_message.id);
      if (mounted) setState(() => _message = updated);
    } on ApiException catch (error) {
      if (mounted) setState(() => _readError = error.message);
    } finally {
      if (mounted) setState(() => _isMarkingRead = false);
    }
  }
}

class SendAnonymousMessageScreen extends StatefulWidget {
  const SendAnonymousMessageScreen({
    super.key,
    required this.vehicle,
    required this.vehicleToken,
    required this.api,
  });

  final Vehicle vehicle;
  final String vehicleToken;
  final MessageApiService api;

  @override
  State<SendAnonymousMessageScreen> createState() =>
      _SendAnonymousMessageScreenState();
}

class _SendAnonymousMessageScreenState
    extends State<SendAnonymousMessageScreen> {
  final _formKey = GlobalKey<FormState>();
  final _messageController = TextEditingController();
  MessageCategory _category = MessageCategory.parking;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Contact vehicle owner')),
        body: SafeArea(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  widget.vehicle.name,
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  widget.vehicle.description,
                  style: const TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 20),
                const Text(
                  'What is this about?',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: MessageCategory.values
                      .map(
                        (category) => ChoiceChip(
                          avatar: Icon(category.icon, size: 17),
                          label: Text(category.label),
                          selected: _category == category,
                          onSelected: (_) =>
                              setState(() => _category = category),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _messageController,
                  minLines: 4,
                  maxLines: 7,
                  maxLength: 500,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Your message',
                    hintText: 'Write a clear and respectful message...',
                    alignLabelWithHint: true,
                  ),
                  validator: (value) =>
                      (value == null || value.trim().length < 8)
                          ? 'Please enter at least 8 characters'
                          : null,
                ),
                const SizedBox(height: 12),
                const InfoBanner(
                  text:
                      'Your message is anonymous to the vehicle owner. Avoid sharing personal or sensitive information.',
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 12),
                  InfoBanner(text: _errorMessage!, warning: true),
                ],
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _isSubmitting ? null : _submit,
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded),
                  label: Text(_isSubmitting ? 'Sending...' : 'Send message'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final message = await widget.api.sendAnonymousMessage(
        vehicleToken: widget.vehicleToken,
        category: _category,
        content: _messageController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => MessageConfirmationScreen(message: message),
        ),
      );
    } on ApiException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }
}

class MessageConfirmationScreen extends StatelessWidget {
  const MessageConfirmationScreen({super.key, required this.message});

  final AppMessage message;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  children: [
                    Container(
                      width: 76,
                      height: 76,
                      decoration: const BoxDecoration(
                        color: Color(0xFFDCFCE7),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        color: AppColors.green,
                        size: 44,
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Message sent',
                      style: TextStyle(
                        color: AppColors.navy,
                        fontSize: 25,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Your anonymous message was submitted to the vehicle owner.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted, height: 1.4),
                    ),
                    const SizedBox(height: 22),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              message.category.label,
                              style: const TextStyle(
                                color: AppColors.blue,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(message.content),
                            const SizedBox(height: 8),
                            Text(
                              message.id,
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: () => Navigator.of(context).popUntil(
                        (route) => route.isFirst,
                      ),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                      ),
                      child: const Text('Back to dashboard'),
                    ),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: () => Navigator.of(context).popUntil(
                        (route) => route.isFirst,
                      ),
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

class SubmitComplaintScreen extends StatefulWidget {
  const SubmitComplaintScreen({
    super.key,
    required this.vehicle,
    required this.vehicleToken,
    required this.api,
  });

  final Vehicle vehicle;
  final String vehicleToken;
  final MessageApiService api;

  @override
  State<SubmitComplaintScreen> createState() => _SubmitComplaintScreenState();
}

class _SubmitComplaintScreenState extends State<SubmitComplaintScreen> {
  final _formKey = GlobalKey<FormState>();
  final _contentController = TextEditingController();
  MessageCategory _category = MessageCategory.other;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _contentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Report a vehicle issue')),
        body: SafeArea(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  widget.vehicle.name,
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  widget.vehicle.description,
                  style: const TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Issue category',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: MessageCategory.values
                      .map(
                        (category) => ChoiceChip(
                          avatar: Icon(category.icon, size: 17),
                          label: Text(category.label),
                          selected: _category == category,
                          onSelected: (_) =>
                              setState(() => _category = category),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _contentController,
                  minLines: 4,
                  maxLines: 7,
                  maxLength: 1000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Describe the issue',
                    alignLabelWithHint: true,
                  ),
                  validator: (value) => value == null || value.trim().length < 8
                      ? 'Please enter at least 8 characters'
                      : null,
                ),
                const SizedBox(height: 12),
                const InfoBanner(
                  text:
                      'Your report is anonymous. Do not include personal or sensitive information.',
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 12),
                  InfoBanner(text: _errorMessage!, warning: true),
                ],
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _isSubmitting ? null : _submit,
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.flag_outlined),
                  label: Text(
                    _isSubmitting ? 'Submitting...' : 'Submit report',
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Future<void> _submit() async {
    if (_isSubmitting || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      await widget.api.submitComplaint(
        vehicleToken: widget.vehicleToken,
        category: _category,
        content: _contentController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => const _ComplaintConfirmationScreen(),
        ),
      );
    } on ApiException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }
}

class _ComplaintConfirmationScreen extends StatelessWidget {
  const _ComplaintConfirmationScreen();

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    color: AppColors.green,
                    size: 64,
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Report submitted',
                    style: TextStyle(
                      color: AppColors.navy,
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Your anonymous report was received.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () => Navigator.of(context).popUntil(
                      (route) => route.isFirst,
                    ),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: AppColors.muted)),
          ),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      );
}

String _formatDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}  '
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
