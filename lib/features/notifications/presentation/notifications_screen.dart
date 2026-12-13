import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../store/presentation/shams_badge.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final SupabaseClient _client = Supabase.instance.client;
  List<Map<String, dynamic>> _items = [];
  final Map<String, bool> _senderShams = {};
  final Map<String, String> _senderNames = {};
  bool _loading = true;
  String? _error;
  RealtimeChannel? _channel;

  String get _userId => _client.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    _load();
    _channel = _client
        .channel('notifications:$_userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: _userId,
          ),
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

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _client
          .from('notifications')
          .select('id, notification_type, title_fa, body_fa, payload, is_read, created_at')
          .order('created_at', ascending: false)
          .limit(100);
      final parsed = List<Map<String, dynamic>>.from(rows);
      final senderIds = parsed.map((item) {
        final payload = item['payload'];
        return payload is Map ? (payload['sender_user_id'] ?? payload['from_user_id'] ?? payload['user_id'])?.toString() ?? '' : '';
      }).where((id) => id.isNotEmpty).toSet().toList();
      final names = <String, String>{};
      if (senderIds.isNotEmpty) {
        final profiles = await _client.from('profiles').select('user_id,display_name,username').inFilter('user_id', senderIds);
        for (final profile in List<Map<String, dynamic>>.from(profiles)) {
          final name = (profile['display_name'] ?? profile['username'])?.toString();
          if (name != null && name.isNotEmpty) names[profile['user_id'].toString()] = name;
        }
      }
      final shams = await Future.wait(senderIds.map((id) async {
        try {
          final cosmetics = await _client.rpc('get_public_player_cosmetics', params: {'p_user_id': id});
          return MapEntry(id, (cosmetics as Map)['shams_badge_key']?.toString() == 'badge_shams');
        } catch (_) { return MapEntry<String, bool>(id, false); }
      }));
      if (!mounted) return;
      setState(() {
        _senderShams..clear()..addEntries(shams);
        _senderNames..clear()..addAll(names);
        _items = parsed;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'دریافت اعلان‌ها انجام نشد.';
        _loading = false;
      });
    }
  }

  Future<void> _openNotification(Map<String, dynamic> item) async {
    if (item['is_read'] != true) {
      try {
        await _client
            .from('notifications')
            .update({'is_read': true})
            .eq('id', item['id']);
      } catch (_) {}
    }
    if (!mounted) return;
    final payload = item['payload'];
    final conversationId = payload is Map
        ? payload['conversation_id']?.toString()
        : null;
    final clanId = payload is Map ? payload['clan_id']?.toString() : null;
    final clanName = payload is Map ? payload['clan_name']?.toString() : null;
    final matchId =
        payload is Map ? payload['match_id']?.toString() : null;
    final invitationId =
        payload is Map ? payload['invitation_id']?.toString() : null;
    final asyncChallengeId = payload is Map
        ? payload['async_challenge_id']?.toString()
        : null;
    final seasonId = payload is Map ? payload['season_id']?.toString() : null;
    final discipline = payload is Map ? payload['discipline'] == true : false;
    final notificationType = item['notification_type']?.toString() ?? '';
    if (matchId != null && matchId.isNotEmpty) {
      context.push('/match/$matchId');
    } else if (conversationId != null && conversationId.isNotEmpty) {
      context.push('/chat/$conversationId');
    } else if (clanId != null && clanId.isNotEmpty && notificationType == 'clan_message') {
      final name = Uri.encodeComponent(clanName ?? 'گفت‌وگوی کلن');
      context.push('/clan-chat/$clanId?name=$name');
    } else if (invitationId != null && invitationId.isNotEmpty) {
      context.push('/match-invitations');
    } else if (asyncChallengeId != null && asyncChallengeId.isNotEmpty) {
      context.push('/async-challenge/' + asyncChallengeId);
    } else if (seasonId != null && seasonId.isNotEmpty) {
      context.push('/season-league');
    } else if (notificationType == 'mission_reward' || notificationType == 'daily_login_reward') {
      context.push('/missions');
    } else if (notificationType == 'level_up') {
      context.push('/progression');
    } else if (notificationType == 'match_restriction_appeal' || discipline) {
      context.push('/discipline');
    } else {
      await _load();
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

  @override
  Widget build(BuildContext context) {
    final unread = _items.where((item) => item['is_read'] != true).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('اعلان‌ها'),
        actions: [
          if (unread > 0)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 16),
              child: Center(
                child: Text(
                  '$unread خوانده‌نشده',
                  style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                ),
              ),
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
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.notifications_none_rounded, size: 48, color: AppTheme.textMuted),
                          SizedBox(height: 12),
                          Text('فعلاً اعلان تازه‌ای نداری.'),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: _items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 7),
                        itemBuilder: (context, index) {
                          final item = _items[index];
                          final read = item['is_read'] == true;
                          final titlePayload = item['payload'] is Map ? item['payload'] as Map : const <String, dynamic>{};
                          final titleSenderId = (titlePayload['sender_user_id'] ?? titlePayload['from_user_id'] ?? titlePayload['user_id'])?.toString();
                          return Card(
                            color: read ? AppTheme.surface : AppTheme.primary.withValues(alpha: .13),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: AppTheme.primary.withValues(alpha: .2),
                                child: Icon(
                                  item['notification_type'] == 'direct_message'
                                      ? Icons.chat_bubble_rounded
                                      : item['notification_type'] == 'match_restriction_appeal'
                                          ? Icons.gavel_rounded
                                          : (item['notification_type'] == 'mission_reward' || item['notification_type'] == 'daily_login_reward' || item['notification_type'] == 'level_up')
                                          ? Icons.workspace_premium_rounded
                                          : Icons.notifications_rounded,
                                  color: AppTheme.accent,
                                ),
                              ),
                              title: ShamsName(
                                name: item['title_fa']?.toString() ?? 'اعلان جدید',
                                equipped: item['notification_type'] == 'direct_message' && _senderShams[titleSenderId] == true,
                                style: TextStyle(fontWeight: read ? FontWeight.normal : FontWeight.bold),
                              ),
                              subtitle: Builder(builder: (context) {
                                final payload = item['payload'] is Map ? item['payload'] as Map : const <String, dynamic>{};
                                final senderId = (payload['sender_user_id'] ?? payload['from_user_id'] ?? payload['user_id'])?.toString();
                                final senderLabel = payload['sender_name']?.toString() ?? _senderNames[senderId];
                                final hasShams = _senderShams[senderId] == true;
                                return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                                  if (senderLabel != null && senderLabel.isNotEmpty)
                                    ShamsName(name:senderLabel,equipped:hasShams,style:const TextStyle(color:AppTheme.accent,fontSize:10,fontWeight:FontWeight.w800)),
                                  Text(item['body_fa']?.toString() ?? '',maxLines:2,overflow:TextOverflow.ellipsis),
                                ]);
                              }),
                              trailing: Text(
                                _time(item['created_at']),
                                style: const TextStyle(fontSize: 10, color: AppTheme.textMuted),
                              ),
                              onTap: () => _openNotification(item),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
