// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../store/presentation/shams_badge.dart';

class MatchInvitationsScreen extends StatefulWidget {
  const MatchInvitationsScreen({super.key});

  @override
  State<MatchInvitationsScreen> createState() => _MatchInvitationsScreenState();
}

class _MatchInvitationsScreenState extends State<MatchInvitationsScreen> {
  final _client = Supabase.instance.client;
  RealtimeChannel? _channel;
  List<Map<String, dynamic>> _incoming = [];
  List<Map<String, dynamic>> _outgoing = [];
  Map<String, Map<String, dynamic>> _profiles = {};
  final Map<String, bool> _profileShams = {};
  bool _loading = true;
  bool _busy = false;
  String? _error;

  String get _userId => _client.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    _load();
    _subscribe();
  }

  void _subscribe() {
    _channel = _client
        .channel('match-invitations:$_userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'match_invitations',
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
          .from('match_invitations')
          .select('id, inviter_user_id, invitee_user_id, status, expires_at, created_at, match_id')
          .or('inviter_user_id.eq.$_userId,invitee_user_id.eq.$_userId')
          .order('created_at', ascending: false)
          .limit(100);
      final invitations = List<Map<String, dynamic>>.from(rows);
      final incoming = invitations
          .where((row) => row['invitee_user_id'] == _userId)
          .toList();
      final outgoing = invitations
          .where((row) => row['inviter_user_id'] == _userId)
          .toList();
      final ids = invitations
          .map((row) => row['inviter_user_id'] == _userId
              ? row['invitee_user_id'] as String
              : row['inviter_user_id'] as String)
          .toSet()
          .toList();
      Map<String, Map<String, dynamic>> profiles = {};
      if (ids.isNotEmpty) {
        final data = await _client
            .from('profiles')
            .select('user_id, username, display_name, avatar_path, level')
            .inFilter('user_id', ids);
        profiles = {
          for (final row in List<Map<String, dynamic>>.from(data))
            row['user_id'] as String: row,
        };
      }
      final shams = await Future.wait(ids.map((id) async {
        try { final cosmetics = await _client.rpc('get_public_player_cosmetics', params: {'p_user_id': id}); return MapEntry(id, (cosmetics as Map)['shams_badge_key']?.toString() == 'badge_shams'); }
        catch (_) { return MapEntry<String, bool>(id, false); }
      }));
      if (!mounted) return;
      setState(() {
        _profileShams..clear()..addEntries(shams);
        _incoming = incoming;
        _outgoing = outgoing;
        _profiles = profiles;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'دریافت دعوت‌ها انجام نشد. دوباره تلاش کن.';
      });
    }
  }

  Future<void> _respond(Map<String, dynamic> invitation, bool accept) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final matchId = await _client.rpc('respond_match_invitation', params: {
        'p_invitation_id': invitation['id'],
        'p_accept': accept,
      });
      await _load();
      if (!mounted) return;
      if (accept && matchId != null) {
        context.push('/match/${matchId.toString()}');
        return;
      }
      final message = accept ? 'دعوت پذیرفته شد.' : 'دعوت مسابقه رد شد.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } on PostgrestException catch (error) {
      if (!mounted) return;
      final message = error.code == '57014'
          ? 'مهلت این دعوت تمام شده است.'
          : error.code == '42501'
              ? 'برای این دعوت، دوستی فعال لازم است.'
              : 'پاسخ به دعوت انجام نشد. ممکن است دعوت منقضی شده باشد.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ارتباط با سرور برقرار نشد.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel(String id) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _client.rpc('cancel_match_invitation',
          params: {'p_invitation_id': id});
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لغو دعوت انجام نشد.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _invitationCard(Map<String, dynamic> row, {required bool incoming}) {
    final otherId = incoming
        ? row['inviter_user_id'] as String
        : row['invitee_user_id'] as String;
    final profile = _profiles[otherId];
    final status = row['status']?.toString() ?? 'pending';
    final expires = DateTime.tryParse(row['expires_at']?.toString() ?? '');
    final expired = status == 'pending' &&
        expires != null &&
        expires.isBefore(DateTime.now().toUtc());
    final name = profile?['display_name']?.toString() ?? 'بازیکن';
    final avatarPath = profile?['avatar_path']?.toString();
    final avatarUrl = avatarPath == null || avatarPath.isEmpty
        ? null
        : _client.storage.from('avatars').getPublicUrl(avatarPath);

    Widget trailing;
    if (status == 'pending' && !expired && incoming) {
      trailing = Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          tooltip: 'پذیرش دعوت',
          onPressed: _busy ? null : () => _respond(row, true),
          icon: const Icon(Icons.check_circle_rounded,
              color: Color(0xFF35C98A)),
        ),
        IconButton(
          tooltip: 'رد دعوت',
          onPressed: _busy ? null : () => _respond(row, false),
          icon: const Icon(Icons.close_rounded),
        ),
      ]);
    } else if (status == 'pending' && !expired && !incoming) {
      trailing = IconButton(
        tooltip: 'لغو دعوت',
        onPressed: _busy ? null : () => _cancel(row['id'] as String),
        icon: const Icon(Icons.undo_rounded),
      );
    } else {
      trailing = const SizedBox.shrink();
    }

    final statusText = expired
        ? 'منقضی‌شده'
        : switch (status) {
            'accepted' => 'پذیرفته‌شده',
            'declined' => 'ردشده',
            'cancelled' => 'لغوشده',
            'expired' => 'منقضی‌شده',
            _ => 'در انتظار پاسخ',
          };

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(children: [
          CircleAvatar(
            radius: 23,
            backgroundColor: AppTheme.primary.withValues(alpha: .2),
            backgroundImage:
                avatarUrl == null ? null : NetworkImage(avatarUrl),
            child: avatarUrl == null
                ? const Icon(Icons.person_rounded)
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShamsName(name:name,equipped:_profileShams[profile?['user_id']?.toString()] == true,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 3),
                Text('@${profile?['username'] ?? ''} · $statusText',
                    style: const TextStyle(
                        color: AppTheme.textMuted, fontSize: 11)),
              ],
            ),
          ),
          trailing,
        ]),
      ),
    );
  }

  Widget _section(String title, List<Map<String, dynamic>> rows,
      {required bool incoming}) {
    final visible = rows.where((row) =>
        row['status'] == 'pending' ||
        row['status'] == 'accepted' ||
        row['status'] == 'declined').toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
          child: Text(title,
              style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
        if (visible.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Text('موردی وجود ندارد.',
                style: TextStyle(color: AppTheme.textMuted)),
          )
        else
          ...visible.map((row) => _invitationCard(row, incoming: incoming)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('دعوت‌های مسابقه'),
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
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _section('دعوت‌های دریافتی', _incoming, incoming: true),
                      _section('دعوت‌های ارسال‌شده', _outgoing, incoming: false),
                    ],
                  ),
                ),
    );
  }
}
