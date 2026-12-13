import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../store/presentation/shams_badge.dart';

class ChatListScreen extends StatefulWidget {
  const ChatListScreen({super.key});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  final SupabaseClient _client = Supabase.instance.client;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = [];
  final Map<String, bool> _playerShams = {};
  RealtimeChannel? _channel;

  String get _userId => _client.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    _load();
    _channel = _client
        .channel('chat-list:$_userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          callback: (_) => _load(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'conversation_members',
          callback: (_) => _load(),
        )
        .subscribe();
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) _client.removeChannel(channel);
    super.dispose();
  }

  String _preview(Map<String, dynamic> message) {
    if (message['message_type'] == 'sticker') return 'استیکر';
    if (message['message_type'] == 'image') return 'تصویر';
    if (message['message_type'] == 'system') return 'پیام سیستمی';
    return message['body']?.toString() ?? '';
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final conversationRows = await _client
          .from('conversations')
          .select('id, created_at')
          .eq('kind', 'direct')
          .order('created_at', ascending: false)
          .limit(100);
      final conversations =
          List<Map<String, dynamic>>.from(conversationRows);
      if (conversations.isEmpty) {
        if (mounted) setState(() { _items = []; _loading = false; });
        return;
      }

      final ids = conversations.map((c) => c['id'] as String).toList();
      final memberRows = await _client
          .from('conversation_members')
          .select('conversation_id, user_id, last_read_at')
          .inFilter('conversation_id', ids);
      final members = List<Map<String, dynamic>>.from(memberRows);

      final otherIds = <String>{};
      for (final member in members) {
        if (member['user_id'] != _userId) {
          otherIds.add(member['user_id'] as String);
        }
      }
      final profilesRows = otherIds.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(await _client
              .from('profiles')
              .select('user_id, username, display_name, avatar_path')
              .inFilter('user_id', otherIds.toList()));
      final profiles = {
        for (final profile in profilesRows)
          profile['user_id'] as String: profile
      };
      final shams = await Future.wait(otherIds.map((id) async {
        try {
          final cosmetics = await _client.rpc('get_public_player_cosmetics', params: {'p_user_id': id});
          return MapEntry(id, (cosmetics as Map)['shams_badge_key']?.toString() == 'badge_shams');
        } catch (_) { return MapEntry<String, bool>(id, false); }
      }));
      _playerShams..clear()..addEntries(shams);

      final messageRows = await _client
          .from('messages')
          .select('id, conversation_id, sender_id, body, message_type, created_at')
          .inFilter('conversation_id', ids)
          .order('created_at', ascending: false)
          .limit(1000);
      final messages = List<Map<String, dynamic>>.from(messageRows);

      final items = <Map<String, dynamic>>[];
      for (final conversation in conversations) {
        final id = conversation['id'] as String;
        final conversationMembers =
            members.where((m) => m['conversation_id'] == id).toList();
        final me = conversationMembers.where((m) => m['user_id'] == _userId);
        final other = conversationMembers.where((m) => m['user_id'] != _userId);
        if (me.isEmpty || other.isEmpty) continue;
        final otherId = other.first['user_id'] as String;
        final conversationMessages =
            messages.where((m) => m['conversation_id'] == id).toList();
        final latest = conversationMessages.isEmpty
            ? null
            : conversationMessages.first;
        final lastReadRaw = me.first['last_read_at'];
        final lastRead = lastReadRaw == null
            ? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)
            : DateTime.parse(lastReadRaw.toString()).toUtc();
        final unread = conversationMessages.where((m) {
          if (m['sender_id'] == _userId) return false;
          return DateTime.parse(m['created_at'].toString())
              .toUtc()
              .isAfter(lastRead);
        }).length;
        items.add({
          'id': id,
          'player': profiles[otherId],
          'latest': latest,
          'unread': unread,
          'created_at': conversation['created_at'],
        });
      }
      items.sort((a, b) {
        final aa = a['latest']?['created_at'] ?? a['created_at'];
        final bb = b['latest']?['created_at'] ?? b['created_at'];
        return DateTime.parse(bb.toString())
            .compareTo(DateTime.parse(aa.toString()));
      });
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'دریافت گفتگوها انجام نشد. دوباره تلاش کن.';
        _loading = false;
      });
    }
  }

  String _time(Object? value) {
    if (value == null) return '';
    final date = DateTime.parse(value.toString()).toLocal();
    final now = DateTime.now();
    if (date.year == now.year && date.month == now.month && date.day == now.day) {
      return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    }
    return '${date.month}/${date.day}';
  }

  Widget _avatar(Map<String, dynamic>? profile) {
    final path = profile?['avatar_path']?.toString();
    final url = path == null || path.isEmpty
        ? null
        : path.startsWith('http')
            ? path
            : _client.storage.from('avatars').getPublicUrl(path);
    return CircleAvatar(
      radius: 27,
      backgroundColor: AppTheme.primary.withValues(alpha: .2),
      backgroundImage: url == null ? null : NetworkImage(url),
      child: url == null ? const Icon(Icons.person_rounded) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('پیام‌ها'),
        actions: [
          IconButton(
            tooltip: 'به‌روزرسانی',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!),
                      TextButton(onPressed: _load, child: const Text('تلاش دوباره')),
                    ],
                  ),
                )
              : _items.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.forum_outlined, size: 52, color: AppTheme.textMuted),
                            SizedBox(height: 14),
                            Text('هنوز گفت‌وگویی نداری.'),
                            SizedBox(height: 6),
                            Text(
                              'از بخش دوستان، گفت‌وگو با یکی از دوستانت را شروع کن.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppTheme.textMuted, height: 1.7),
                            ),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: _items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (context, index) {
                          final item = _items[index];
                          final player = item['player'] as Map<String, dynamic>?;
                          final latest = item['latest'] as Map<String, dynamic>?;
                          final unread = item['unread'] as int;
                          return Card(
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              leading: _avatar(player),
                              title: ShamsName(
                                name: player?['display_name']?.toString() ?? 'بازیکن',
                                equipped: _playerShams[player?['user_id']?.toString()] == true,
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text(
                                latest == null ? 'شروع گفت‌وگوی خصوصی' : _preview(latest),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(_time(latest?['created_at']),
                                      style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                                  const SizedBox(height: 5),
                                  if (unread > 0)
                                    CircleAvatar(
                                      radius: 11,
                                      backgroundColor: AppTheme.primary,
                                      child: Text(unread > 99 ? '۹۹+' : '$unread',
                                          style: const TextStyle(fontSize: 9, color: Colors.white)),
                                    ),
                                ],
                              ),
                              onTap: () => context.push('/chat/${item['id']}'),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
