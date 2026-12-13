import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../store/presentation/shams_badge.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.conversationId});

  final String conversationId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with SingleTickerProviderStateMixin {
  final SupabaseClient _client = Supabase.instance.client;
  final TextEditingController _composer = TextEditingController();
  final ScrollController _scroll = ScrollController();
  RealtimeChannel? _channel;
  late final AnimationController _chatEffectController;
  List<Map<String, dynamic>> _messages = [];
  Map<String, dynamic>? _otherProfile;
  String? _myChatEffect;
  String? _otherChatEffect;
  bool _otherShamsEquipped = false;
  DateTime? _otherLastReadAt;
  bool _loading = true;
  bool _sending = false;
  String? _error;

  String get _userId => _client.auth.currentUser!.id;

  static const _stickers = ['😀', '😂', '🥳', '😎', '🤔', '🔥', '👏', '💯', '❤️', '🎯', '🏆', '🚀'];

  @override
  void initState() {
    super.initState();
    _chatEffectController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat();
    _loadConversation();
    _channel = _client
        .channel('messages:${widget.conversationId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: widget.conversationId,
          ),
          callback: (_) => _loadMessages(markRead: true),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'conversation_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: widget.conversationId,
          ),
          callback: (_) => _refreshOtherReadCursor(),
        )
        .subscribe();
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) _client.removeChannel(channel);
    _composer.dispose();
    _scroll.dispose();
    _chatEffectController.dispose();
    super.dispose();
  }

  Future<void> _loadConversation() async {
    try {
      final rows = await _client
          .from('conversation_members')
          .select('user_id, last_read_at')
          .eq('conversation_id', widget.conversationId);
      final members = List<Map<String, dynamic>>.from(rows);
      final other = members.where((m) => m['user_id'] != _userId).toList();
      final mine = members.where((m) => m['user_id'] == _userId).toList();
      if (other.isEmpty || mine.isEmpty) {
        throw Exception('Not a conversation member');
      }

      final profile = await _client
          .from('profiles')
          .select('user_id, username, display_name, avatar_path')
          .eq('user_id', other.first['user_id'])
          .maybeSingle();
      String? myEffect;
      String? otherEffect;
      try {
        final effects = await Future.wait([
          _client.rpc('get_public_player_cosmetics', params: {'p_user_id': _userId}),
          _client.rpc('get_public_player_cosmetics', params: {'p_user_id': other.first['user_id']}),
        ]);
        myEffect = (effects[0] as Map)['chat_effect_key']?.toString();
        otherEffect = (effects[1] as Map)['chat_effect_key']?.toString();
        _otherShamsEquipped = (effects[1] as Map)['shams_badge_key']?.toString() == 'badge_shams';
      } catch (error) {
        debugPrint('Chat cosmetics unavailable: $error');
      }

      if (!mounted) return;
      setState(() {
        _otherProfile = profile;
        _myChatEffect = myEffect;
        _otherChatEffect = otherEffect;
        _otherShamsEquipped = _otherShamsEquipped;
        _otherLastReadAt = other.first['last_read_at'] == null
            ? null
            : DateTime.parse(other.first['last_read_at'].toString()).toUtc();
      });
      await _loadMessages(markRead: true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'به این گفت‌وگو دسترسی نداری یا گفت‌وگو پیدا نشد.';
        _loading = false;
      });
    }
  }

  Future<void> _loadMessages({required bool markRead}) async {
    try {
      final rows = await _client
          .from('messages')
          .select('id, sender_id, body, message_type, sticker_key, created_at')
          .eq('conversation_id', widget.conversationId)
          .order('created_at', ascending: true)
          .limit(200);
      if (!mounted) return;
      setState(() {
        _messages = List<Map<String, dynamic>>.from(rows);
        _loading = false;
        _error = null;
      });
      if (markRead) await _markRead();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'دریافت پیام‌ها انجام نشد. اتصال را بررسی کن.';
        _loading = false;
      });
    }
  }

  Future<void> _refreshOtherReadCursor() async {
    try {
      final rows = await _client
          .from('conversation_members')
          .select('last_read_at')
          .eq('conversation_id', widget.conversationId)
          .neq('user_id', _userId)
          .limit(1);
      if (!mounted || rows.isEmpty) return;
      final raw = rows.first['last_read_at'];
      setState(() {
        _otherLastReadAt =
            raw == null ? null : DateTime.parse(raw.toString()).toUtc();
      });
    } catch (_) {
      // Keep the last known read receipt when a refresh fails.
    }
  }

  Future<void> _markRead() async {
    try {
      final now = DateTime.now().toUtc();
      await _client
          .from('conversation_members')
          .update({'last_read_at': now.toIso8601String()})
          .eq('conversation_id', widget.conversationId)
          .eq('user_id', _userId);
    } catch (_) {
      // The chat remains usable if updating the read cursor is temporarily unavailable.
    }
  }

  Future<void> _sendText() async {
    final text = _composer.text.trim();
    if (text.isEmpty || _sending) return;
    if (text.length > 2000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('حداکثر طول پیام ۲۰۰۰ نویسه است.')),
      );
      return;
    }
    _composer.clear();
    await _sendMessage(body: text, type: 'text');
  }

  Future<void> _pickAndSendImage() async {
    if (_sending) return;
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 82,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (file == null || !mounted) return;
      final extension = file.path.split('.').last.toLowerCase();
      final mime = switch (extension) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'jpg' || 'jpeg' => 'image/jpeg',
        _ => null,
      };
      if (mime == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('فرمت تصویر پشتیبانی نمی‌شود.')),
        );
        return;
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('حجم تصویر باید کمتر از ۵ مگابایت باشد.')),
        );
        return;
      }

      setState(() => _sending = true);
      final objectPath =
          '${widget.conversationId}/$_userId/${DateTime.now().microsecondsSinceEpoch}.$extension';
      await _client.storage.from('chat-attachments').uploadBinary(
            objectPath,
            bytes,
            fileOptions: FileOptions(contentType: mime, upsert: false),
          );
      try {
        await _client.from('messages').insert({
          'conversation_id': widget.conversationId,
          'sender_id': _userId,
          'body': objectPath,
          'message_type': 'image',
        });
      } catch (_) {
        await _client.storage.from('chat-attachments').remove([objectPath]);
        rethrow;
      }
      await _loadMessages(markRead: true);
    } on PostgrestException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ارسال تصویر انجام نشد.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('بارگذاری تصویر ناموفق بود.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<String> _signedImageUrl(String path) {
    return _client.storage.from('chat-attachments').createSignedUrl(path, 3600);
  }

  Future<void> _sendSticker(String sticker) async {
    await _sendMessage(body: sticker, type: 'sticker', stickerKey: sticker);
  }

  Future<void> _sendMessage({
    required String body,
    required String type,
    String? stickerKey,
  }) async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      await _client.from('messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': _userId,
        'body': body,
        'message_type': type,
        if (stickerKey != null) 'sticker_key': stickerKey,
      });
      await _loadMessages(markRead: true);
    } on PostgrestException catch (error) {
      if (!mounted) return;
      final message = error.code == '42501'
          ? 'اجازه ارسال پیام در این گفت‌وگو را نداری.'
          : 'ارسال پیام انجام نشد. دوباره تلاش کن.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اتصال برقرار نشد.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _showStickers() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surface,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('استیکرها', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
              const SizedBox(height: 16),
              GridView.builder(
                shrinkWrap: true,
                itemCount: _stickers.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                ),
                itemBuilder: (context, index) => InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    Navigator.of(context).pop();
                    _sendSticker(_stickers[index]);
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppTheme.background,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    alignment: Alignment.center,
                    child: Text(_stickers[index], style: const TextStyle(fontSize: 32)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _clock(Object? raw) {
    if (raw == null) return '';
    final date = DateTime.parse(raw.toString()).toLocal();
    return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  Widget _avatar() {
    final path = _otherProfile?['avatar_path']?.toString();
    final url = path == null || path.isEmpty
        ? null
        : path.startsWith('http')
            ? path
            : _client.storage.from('avatars').getPublicUrl(path);
    return CircleAvatar(
      radius: 19,
      backgroundColor: AppTheme.primary.withValues(alpha: .2),
      backgroundImage: url == null ? null : NetworkImage(url),
      child: url == null ? const Icon(Icons.person_rounded, size: 20) : null,
    );
  }

  Widget _imageContent(String path) {
    return FutureBuilder<String>(
      future: _signedImageUrl(path),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Container(
            width: 190,
            height: 150,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppTheme.background,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const CircularProgressIndicator(strokeWidth: 2),
          );
        }
        if (!snapshot.hasData) {
          return const SizedBox(
            width: 190,
            height: 90,
            child: Center(child: Icon(Icons.broken_image_outlined)),
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.network(
            snapshot.data!,
            width: 220,
            height: 190,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox(
              width: 190,
              height: 90,
              child: Center(child: Icon(Icons.broken_image_outlined)),
            ),
          ),
        );
      },
    );
  }

  Color? _chatEffectColor(String? effect) {
    if (effect == null || effect.isEmpty) return null;
    if (effect.contains('golden')) return const Color(0xFFFFC857);
    if (effect.contains('plasma')) return const Color(0xFF6D8CFF);
    if (effect.contains('nebula')) return const Color(0xFFBD83FF);
    if (effect.contains('royal')) return const Color(0xFFE6B85C);
    return null;
  }

  Widget _messageBubble(Map<String, dynamic> message) {
    final mine = message['sender_id'] == _userId;
    final sticker = message['message_type'] == 'sticker';
    final image = message['message_type'] == 'image';
    final created = DateTime.parse(message['created_at'].toString()).toUtc();
    final effectKey = mine ? _myChatEffect : _otherChatEffect;
    final effectColor = _chatEffectColor(effectKey);
    final read = mine &&
        _otherLastReadAt != null &&
        !_otherLastReadAt!.isBefore(created);

    final baseColor = mine
        ? AppTheme.primary.withValues(alpha: .25)
        : AppTheme.surface;
    final radius = effectKey == null ? BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(mine ? 18 : 5),
      bottomRight: Radius.circular(mine ? 5 : 18),
    ) : effectKey.contains('golden')
      ? const BorderRadius.only(topLeft: Radius.circular(6), topRight: Radius.circular(22), bottomLeft: Radius.circular(22), bottomRight: Radius.circular(22))
      : effectKey.contains('plasma')
        ? const BorderRadius.only(topLeft: Radius.circular(22), topRight: Radius.circular(6), bottomLeft: Radius.circular(22), bottomRight: Radius.circular(22))
        : effectKey.contains('nebula')
          ? const BorderRadius.all(Radius.circular(28))
          : const BorderRadius.only(topLeft: Radius.circular(22), topRight: Radius.circular(22), bottomLeft: Radius.circular(6), bottomRight: Radius.circular(22));

    return Align(
      alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
      child: AnimatedBuilder(
        animation: _chatEffectController,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (image)
              _imageContent(message['body'].toString())
            else if (sticker)
              Text(
                (message['sticker_key'] ?? message['body']).toString(),
                style: const TextStyle(fontSize: 48),
              )
            else
              Text(
                message['body']?.toString() ?? '',
                style: const TextStyle(height: 1.55, fontSize: 14),
                textDirection: TextDirection.rtl,
              ),
            const SizedBox(height: 3),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _clock(message['created_at']),
                  style: const TextStyle(fontSize: 10, color: AppTheme.textMuted),
                ),
                if (mine) ...[
                  const SizedBox(width: 4),
                  Icon(
                    read ? Icons.done_all_rounded : Icons.done_rounded,
                    size: 14,
                    color: read ? const Color(0xFF61C7F2) : AppTheme.textMuted,
                  ),
                ],
              ],
            ),
          ],
        ),
        builder: (context, child) {
          final phase = _chatEffectController.value;
          final shimmerShift = -1.6 + (phase * 3.2);
          final glow = .12 + ((1 + math.sin(phase * math.pi * 2)) * .07);
          return Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * .78,
            ),
            margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 10),
            padding: sticker
                ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
                : const EdgeInsets.fromLTRB(13, 9, 13, 7),
            decoration: BoxDecoration(
              color: effectColor == null ? baseColor : null,
              gradient: effectColor == null
                  ? null
                  : LinearGradient(
                      begin: Alignment(shimmerShift, -1),
                      end: Alignment(shimmerShift + 1.8, 1),
                      colors: [
                        baseColor,
                        effectColor.withValues(alpha: .18),
                        effectColor.withValues(alpha: .34),
                        baseColor,
                      ],
                      stops: const [0, .38, .58, 1],
                    ),
              borderRadius: radius,
              border: Border.all(
                color: effectColor ?? (mine
                    ? AppTheme.primary.withValues(alpha: .28)
                    : Colors.white.withValues(alpha: .05)),
                width: effectColor == null ? 1 : 1.6,
              ),
              boxShadow: effectColor == null
                  ? const []
                  : [
                      BoxShadow(
                        color: effectColor.withValues(alpha: glow),
                        blurRadius: 12 + glow * 18,
                        spreadRadius: .5 + glow * 3,
                      ),
                    ],
            ),
            child: effectKey == null ? child : CustomPaint(
              foregroundPainter: _ChatEffectPainter(effectKey: effectKey, phase: phase),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = _otherProfile?['display_name']?.toString() ?? 'گفت‌وگوی خصوصی';
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            _avatar(),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShamsName(name:title,equipped:_otherShamsEquipped,style:const TextStyle(fontSize:15,fontWeight:FontWeight.bold)),
                  Text(
                    '@${_otherProfile?['username'] ?? ''}',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: 10, color: AppTheme.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'به‌روزرسانی پیام‌ها',
            onPressed: () => _loadMessages(markRead: true),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!, textAlign: TextAlign.center),
                            TextButton(onPressed: _loadConversation, child: const Text('تلاش دوباره')),
                          ],
                        ),
                      )
                    : _messages.isEmpty
                        ? const Center(
                            child: Padding(
                              padding: EdgeInsets.all(28),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.waving_hand_rounded, size: 42, color: AppTheme.accent),
                                  SizedBox(height: 12),
                                  Text('این شروع یک گفت‌وگوی تازه است.'),
                                  SizedBox(height: 6),
                                  Text('اولین پیام را بفرست!',
                                      style: TextStyle(color: AppTheme.textMuted)),
                                ],
                              ),
                            ),
                          )
                        : ListView.builder(
                            controller: _scroll,
                            reverse: true,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            itemCount: _messages.length,
                            itemBuilder: (context, index) =>
                                _messageBubble(_messages[_messages.length - 1 - index]),
                          ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                border: Border(
                  top: BorderSide(color: Colors.white.withValues(alpha: .06)),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: 'ارسال تصویر',
                    onPressed: _sending ? null : _pickAndSendImage,
                    icon: const Icon(Icons.image_outlined, color: AppTheme.accent),
                  ),
                  IconButton(
                    tooltip: 'استیکرها',
                    onPressed: _sending ? null : _showStickers,
                    icon: const Icon(Icons.emoji_emotions_outlined, color: AppTheme.accent),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _composer,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: 2000,
                      textDirection: TextDirection.rtl,
                      textInputAction: TextInputAction.newline,
                      decoration: const InputDecoration(
                        hintText: 'پیامت را بنویس...',
                        counterText: '',
                        contentPadding: EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.all(Radius.circular(22)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  IconButton.filled(
                    tooltip: 'ارسال پیام',
                    onPressed: _sending ? null : _sendText,
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}


class _ChatEffectPainter extends CustomPainter {
  const _ChatEffectPainter({required this.effectKey, required this.phase});
  final String effectKey;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final white = Paint()..style = PaintingStyle.stroke..strokeWidth = 1.15
      ..color = Colors.white.withValues(alpha: .34);
    if (effectKey.contains('golden')) {
      final path = Path()
        ..moveTo(8, 8)..lineTo(8, size.height - 8)
        ..quadraticBezierTo(8, size.height - 3, 15, size.height - 3)
        ..lineTo(size.width - 16, size.height - 3);
      canvas.drawPath(path, white);
      canvas.drawCircle(Offset(size.width - 12, 12), 3.2,
        Paint()..color = const Color(0xFFFFE7A8));
      canvas.drawLine(Offset(size.width - 28, 8), Offset(size.width - 13, 8), white);
    } else if (effectKey.contains('plasma')) {
      final y = size.height * (.22 + .10 * math.sin(phase * math.pi * 2));
      final path = Path()..moveTo(12, y)
        ..lineTo(size.width * .28, y + 4)
        ..lineTo(size.width * .43, y - 3)
        ..lineTo(size.width * .68, y + 3)
        ..lineTo(size.width - 12, y - 2);
      canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.7
        ..strokeCap = StrokeCap.round..color = const Color(0xFFBDFBFF).withValues(alpha: .8));
    } else if (effectKey.contains('nebula')) {
      for (var i = 0; i < 7; i++) {
        final x = (i * 41.0 + phase * size.width) % size.width;
        final y = 7.0 + (i % 3) * 7.0;
        canvas.drawCircle(Offset(x, y), i.isEven ? 1.8 : 1.1,
          Paint()..color = const Color(0xFFE7C8FF).withValues(alpha: .85));
      }
      canvas.drawArc(Rect.fromLTWH(7, 5, size.width - 14, size.height - 10),
        math.pi, math.pi * .78, false, white);
    } else {
      final rect = Rect.fromLTWH(7, 7, size.width - 14, size.height - 14);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(14)), white);
      final center = Offset(size.width - 16, 16);
      canvas.drawCircle(center, 4, Paint()..color = const Color(0xFFFFE6A0));
      canvas.drawCircle(center, 7, Paint()..style = PaintingStyle.stroke
        ..strokeWidth = 1..color = const Color(0xFFFFE6A0).withValues(alpha: .5));
    }
  }

  @override
  bool shouldRepaint(covariant _ChatEffectPainter oldDelegate) =>
      oldDelegate.effectKey != effectKey || oldDelegate.phase != phase;
}
