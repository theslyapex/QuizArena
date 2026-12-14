import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../store/presentation/shams_badge.dart';

class NotificationOverlayHost extends StatefulWidget {
  const NotificationOverlayHost({super.key, required this.child});
  final Widget child;
  @override
  State<NotificationOverlayHost> createState() => _NotificationOverlayHostState();
}

class _NotificationOverlayHostState extends State<NotificationOverlayHost> {
  SupabaseClient? _db;
  RealtimeChannel? _channel;
  Timer? _timer;
  Map<String, dynamic>? _current;
  String? _avatarUrl;
  bool _senderShams = false;
  String? _senderName;
  bool _visible = false;
  String get _uid => _db?.auth.currentUser?.id ?? '';

  @override
  void initState() {
    super.initState();
    try {
      _db = Supabase.instance.client;
    } catch (_) {
      // The app can render its setup screen before Supabase is configured.
      return;
    }
    _subscribe();
  }

  void _subscribe() {
    final db = _db;
    if (db == null || _uid.isEmpty) return;
    _channel = db.channel('global-notification-overlay:$_uid')
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'notifications',
        filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: _uid),
        callback: (payload) => _showNotification(Map<String, dynamic>.from(payload.newRecord)),
      ).subscribe();
  }

  @override
  void dispose() {
    _timer?.cancel();
    final channel = _channel;
    final db = _db;
    if (channel != null && db != null) db.removeChannel(channel);
    super.dispose();
  }


  Future<void> _showNotification(Map<String, dynamic> item) async {
    final db = _db;
    if (db == null) return;
    final payload = item['payload'] is Map ? Map<String, dynamic>.from(item['payload']) : <String, dynamic>{};
    final senderId = payload['sender_user_id']?.toString() ?? payload['from_user_id']?.toString() ?? payload['user_id']?.toString();
    var avatar = payload['sender_avatar_path']?.toString();
    var senderName = payload['sender_name']?.toString();
    var senderShams = payload['sender_shams_badge'] == true;
    if (((avatar == null || avatar.isEmpty) || (senderName == null || senderName.isEmpty)) && senderId != null) {
      try {
        final row = await db.from('profiles').select('avatar_path,display_name').eq('user_id', senderId).maybeSingle();
        avatar = row?['avatar_path']?.toString();
        senderName ??= row?['display_name']?.toString();
      } catch (_) {}
    }
    if (senderId != null && !senderShams) {
      try {
        final cosmetics = await db.rpc('get_public_player_cosmetics', params: {'p_user_id': senderId});
        senderShams = (cosmetics as Map)['shams_badge_key']?.toString() == 'badge_shams';
      } catch (_) {}
    }
    if (!mounted) return;
    final avatarUrl = avatar == null || avatar.isEmpty ? null : avatar.startsWith('http') ? avatar : db.storage.from('avatars').getPublicUrl(avatar);
    _timer?.cancel();
    setState(() {
      _current = item;
      _avatarUrl = avatarUrl;
      _senderShams = senderShams;
      _senderName = senderName;
      _visible = true;
    });
    _timer = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _visible = false);
    });
  }

  IconData _icon(String type) {
    if (type == 'direct_message' || type == 'duel_social_message') return Icons.chat_bubble_rounded;
    if (type == 'clan_message' || type.startsWith('clan_')) return Icons.shield_rounded;
    if (type.contains('invitation') || type.contains('challenge') || type.contains('battle')) return Icons.sports_esports_rounded;
    if (type.contains('friend')) return Icons.person_add_alt_1_rounded;
    if (type == 'level_up' || type.contains('reward')) return Icons.emoji_events_rounded;
    return Icons.notifications_active_rounded;
  }

  String? _destination(Map<String, dynamic> item) {
    final p = item['payload'] is Map ? Map<String, dynamic>.from(item['payload']) : <String, dynamic>{};
    final type = item['notification_type']?.toString() ?? '';
    final conversation = p['conversation_id']?.toString();
    final clan = p['clan_id']?.toString();
    final match = p['match_id']?.toString();
    final invitation = p['invitation_id']?.toString();
    final asyncChallenge = p['async_challenge_id']?.toString() ?? p['challenge_id']?.toString();
    if (conversation != null && conversation.isNotEmpty) return '/chat/$conversation';
    if (clan != null && clan.isNotEmpty && type == 'clan_message') return '/clan-chat/$clan?name=${Uri.encodeComponent(p['clan_name']?.toString() ?? 'گفت‌وگوی کلن')}';
    if (match != null && match.isNotEmpty) return '/match/$match';
    if (asyncChallenge != null && asyncChallenge.isNotEmpty && type.contains('async')) return '/clan-async-challenge/$asyncChallenge';
    if (invitation != null && invitation.isNotEmpty) return '/match-invitations';
    if (type.contains('invitation') || type.contains('challenge') || type.contains('battle')) return '/match-invitations';
    if (type.contains('friend')) return '/social';
    if (type == 'mission_reward' || type == 'daily_login_reward') return '/missions';
    if (type == 'level_up') return '/progression';
    if (type.startsWith('clan_')) return '/clans';
    return '/notifications';
  }

  void _open() {
    final item = _current;
    final db = _db;
    if (item == null || db == null) return;
    _timer?.cancel();
    setState(() => _visible = false);
    final id = item['id'];
    if (id != null) {
      db.from('notifications').update({'is_read': true}).eq('id', id).then((_) {}).catchError((_) {});
    }
    final route = _destination(item);
    if (route != null && mounted) GoRouter.of(context).push(route);
  }

  @override
  Widget build(BuildContext context) {
    final item = _current;
    final type = item?['notification_type']?.toString() ?? '';
    final title = item?['title_fa']?.toString() ?? 'اعلان جدید';
    final body = item?['body_fa']?.toString() ?? '';
    final isGame = type.contains('invitation') || type.contains('challenge') || type.contains('battle');
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (item != null)
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 12,
            right: 12,
            child: IgnorePointer(
              ignoring: !_visible,
              child: AnimatedSlide(
                offset: _visible ? Offset.zero : const Offset(0, -1.5),
                duration: const Duration(milliseconds: 360),
                curve: Curves.easeOutCubic,
                child: AnimatedOpacity(
                  opacity: _visible ? 1 : 0,
                  duration: const Duration(milliseconds: 220),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _open,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
                            colors: [Color(0xFF34265D), Color(0xFF171D32), Color(0xFF202744)]),
                          border: Border.all(color: const Color(0xFFFFD166).withValues(alpha: .55)),
                          boxShadow: [BoxShadow(color: const Color(0xFF8A65D8).withValues(alpha: .28), blurRadius: 28, spreadRadius: 1, offset: const Offset(0, 10))],
                        ),
                        child: Row(children: [
                          Container(width: 48, height: 48, padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFFFFD166), width: 1.5)),
                            child: CircleAvatar(backgroundColor: const Color(0xFF514078),
                              backgroundImage: _avatarUrl == null ? null : NetworkImage(_avatarUrl!),
                              child: _avatarUrl == null ? Icon(isGame ? Icons.sports_esports_rounded : _icon(type), color: const Color(0xFFFFD166)) : null)),
                          const SizedBox(width: 12),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                            Row(children: [
                              if (isGame) const Padding(padding: EdgeInsetsDirectional.only(end: 5), child: Icon(Icons.sports_esports_rounded, size: 15, color: Color(0xFFFFD166))),
                              Expanded(child: ShamsName(name:title,equipped:(_senderName == null || _senderName == title) && _senderShams,style:const TextStyle(fontWeight:FontWeight.w900,color:Colors.white,fontSize:13))),
                            ]),
                            const SizedBox(height: 4),
                            if (_senderName != null && _senderName!.isNotEmpty && _senderName != title) ShamsName(name:_senderName!,equipped:_senderShams,style:const TextStyle(color:Color(0xFFFFD166),fontSize:10,fontWeight:FontWeight.w800)),
                            Text(body, maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Color(0xFFD4CBE8), fontSize: 11, height: 1.4)),
                            const SizedBox(height: 5),
                            const Text('برای مشاهده لمس کن', style: TextStyle(color: Color(0xFFFFD166), fontSize: 9, fontWeight: FontWeight.w800)),
                          ])),
                          IconButton(onPressed: () { _timer?.cancel(); setState(() => _visible = false); },
                            icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 18)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
