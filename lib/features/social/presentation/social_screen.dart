// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../store/presentation/shams_badge.dart';
import '../../store/presentation/premium_profile_frame.dart';

class SocialScreen extends StatefulWidget {
  const SocialScreen({super.key});

  @override
  State<SocialScreen> createState() => _SocialScreenState();
}

class _SocialScreenState extends State<SocialScreen>
    with SingleTickerProviderStateMixin {
  final SupabaseClient _client = Supabase.instance.client;
  final TextEditingController _searchController = TextEditingController();
  late final TabController _tabs;
  RealtimeChannel? _presenceChannel;

  List<Map<String, dynamic>> _relations = [];
  List<Map<String, dynamic>> _friends = [];
  List<Map<String, dynamic>> _incoming = [];
  List<Map<String, dynamic>> _outgoing = [];
  List<Map<String, dynamic>> _searchResults = [];
  Set<String> _onlineUsers = {};
  final Map<String, String?> _profileFrames = {};
  final Map<String, bool> _profileShams = {};
  bool _loading = true;
  bool _searching = false;
  bool _busy = false;
  String? _error;
  String? _searchError;

  String get _userId => _client.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this)
      ..addListener(() {
        if (mounted) setState(() {});
      });
    _loadSocial();
    _startPresence();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _searchController.dispose();
    final channel = _presenceChannel;
    if (channel != null) {
      _client.removeChannel(channel);
    }
    super.dispose();
  }

  Future<void> _startPresence() async {
    final user = _client.auth.currentUser;
    if (user == null) return;

    final channel = _client.channel(
      'quiz-arena:online',
      opts: RealtimeChannelConfig(
        key: user.id,
        enabled: true,
        private: true,
      ),
    );
    _presenceChannel = channel;
    channel
      .onPresenceSync((_) {
        final keys = channel.presenceState().map((state) => state.key).toSet();
        if (mounted) setState(() => _onlineUsers = keys);
      })
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'friendships',
        callback: (_) => _loadSocial(),
      )
      .subscribe((status, error) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        await channel.track({'online': true});
      }
    });
  }

  Future<void> _loadSocial() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final rows = await _client
          .from('friendships')
          .select('id, user_low, user_high, requested_by, status, created_at')
          .or('user_low.eq.$_userId,user_high.eq.$_userId')
          .order('updated_at', ascending: false);

      final relations = List<Map<String, dynamic>>.from(rows);
      final friends = relations.where((r) => r['status'] == 'accepted').toList();
      final incoming = relations
          .where((r) =>
              r['status'] == 'pending' && r['requested_by'] != _userId)
          .toList();
      final outgoing = relations
          .where((r) =>
              r['status'] == 'pending' && r['requested_by'] == _userId)
          .toList();

      final ids = <String>{};
      for (final relation in [...friends, ...incoming, ...outgoing]) {
        ids.add(relation['user_low'] == _userId
            ? relation['user_high'] as String
            : relation['user_low'] as String);
      }

      List<Map<String, dynamic>> profiles = [];
      if (ids.isNotEmpty) {
        final data = await _client
            .from('profiles')
            .select('user_id, username, display_name, avatar_path, bio, level, xp')
            .inFilter('user_id', ids.toList());
        profiles = List<Map<String, dynamic>>.from(data);
      }

      final profileById = {
        for (final profile in profiles) profile['user_id'] as String: profile
      };

      final frameResults = await Future.wait(ids.map((id) async {
        try {
          final cosmetics = await _client.rpc('get_public_player_cosmetics',
              params: {'p_user_id': id});
          return MapEntry(id, (cosmetics as Map)['profile_frame_key']?.toString());
        } catch (_) {
          return MapEntry<String, String?>(id, null);
        }
      }));
      _profileFrames
        ..clear()
        ..addEntries(frameResults);
      final shamsResults = await Future.wait(ids.map((id) async {
        try {
          final cosmetics = await _client.rpc('get_public_player_cosmetics', params: {'p_user_id': id});
          return MapEntry(id, (cosmetics as Map)['shams_badge_key']?.toString() == 'badge_shams');
        } catch (_) { return MapEntry<String, bool>(id, false); }
      }));
      _profileShams..clear()..addEntries(shamsResults);

      List<Map<String, dynamic>> attachProfiles(
        List<Map<String, dynamic>> source,
      ) {
        return source.map((relation) {
          final otherId = relation['user_low'] == _userId
              ? relation['user_high'] as String
              : relation['user_low'] as String;
          return {...relation, 'player': profileById[otherId]};
        }).toList();
      }

      if (!mounted) return;
      setState(() {
        _relations = relations;
        _friends = attachProfiles(friends);
        _incoming = attachProfiles(incoming);
        _outgoing = attachProfiles(outgoing);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'دریافت اطلاعات دوستان انجام نشد. دوباره تلاش کن.';
        _loading = false;
      });
    }
  }

  Future<void> _searchPlayers(String raw) async {
    final query = raw.trim().replaceFirst(RegExp(r'^@'), '');
    if (query.length < 3) {
      setState(() {
        _searchResults = [];
        _searchError = query.isEmpty ? null : 'حداقل ۳ نویسه وارد کن.';
      });
      return;
    }

    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final rows = await _client
          .from('profiles')
          .select('user_id, username, display_name, avatar_path, level, xp')
          .ilike('username', '%$query%')
          .neq('user_id', _userId)
          .order('username')
          .limit(20);

      final searchPlayers = List<Map<String, dynamic>>.from(rows);
      final searchFrames = await Future.wait(searchPlayers.map((player) async {
        final id = player['user_id']?.toString() ?? '';
        try {
          final cosmetics = await _client.rpc('get_public_player_cosmetics',
              params: {'p_user_id': id});
          return MapEntry(id, (cosmetics as Map)['profile_frame_key']?.toString());
        } catch (_) {
          return MapEntry<String, String?>(id, null);
        }
      }));
      if (!mounted) return;
      setState(() {
        _profileFrames.addEntries(searchFrames);
        _searchResults = searchPlayers;
        _searching = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _searchError = 'جست‌وجو انجام نشد. دوباره تلاش کن.';
      });
    }
  }

  Map<String, dynamic>? _relationFor(String playerId) {
    for (final relation in _relations) {
      if (relation['user_low'] == playerId ||
          relation['user_high'] == playerId) {
        return relation;
      }
    }
    return null;
  }

  Future<void> _sendRequest(String playerId) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _client.rpc('send_friend_request', params: {'p_target_user_id': playerId});
      await _loadSocial();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('درخواست دوستی ارسال شد.')),
        );
      }
    } on PostgrestException catch (error) {
      if (!mounted) return;
      final message = error.code == '23505'
          ? 'برای این بازیکن قبلاً درخواست ثبت شده یا دوست هستید.'
          : 'ارسال درخواست ممکن نشد. دوباره تلاش کن.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اتصال برقرار نشد.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _inviteToMatch(String playerId) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _client.rpc('create_match_invitation',
          params: {'p_friend_id': playerId});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('دعوت دوئل ارسال شد. دو دقیقه برای پاسخ فرصت دارد.')),
      );
    } on PostgrestException catch (error) {
      if (!mounted) return;
      final message = error.code == '42501'
          ? 'فقط می‌توانی به دوستان تأییدشده دعوت بفرستی.'
          : error.code == '23505'
              ? 'برای این بازیکن یک دعوت فعال وجود دارد.'
              : 'ارسال دعوت انجام نشد.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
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

  Future<void> _openChat(String playerId) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await _client.rpc(
        'open_direct_conversation',
        params: {'p_other_user': playerId},
      );
      if (!mounted) return;
      final conversationId = result.toString();
      context.push('/chat/$conversationId');
    } on PostgrestException catch (error) {
      if (!mounted) return;
      final message = error.code == '42501'
          ? 'گفت‌وگو فقط با دوستان تأییدشده امکان‌پذیر است.'
          : 'باز کردن گفت‌وگو انجام نشد.';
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
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _acceptRequest(String friendshipId) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _client
          .from('friendships')
          .update({'status': 'accepted'})
          .eq('id', friendshipId)
          .eq('status', 'pending');
      await _loadSocial();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('پذیرش درخواست انجام نشد.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeRelation(
    String friendshipId, {
    required String message,
  }) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تأیید عملیات'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تأیید'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await _client.from('friendships').delete().eq('id', friendshipId);
      await _loadSocial();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('این عملیات انجام نشد.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _avatar(Map<String, dynamic>? player, {double size = 48}) {
    final path = player?['avatar_path']?.toString();
    final url = path == null || path.isEmpty
        ? null
        : path.startsWith('http')
            ? path
            : _client.storage.from('avatars').getPublicUrl(path);
    return PremiumProfileFrame(
      frameKey: _profileFrames[player?['user_id']?.toString()],
      size: size,
      child: CircleAvatar(
      radius: size / 2,
      backgroundColor: AppTheme.primary.withValues(alpha: .2),
      backgroundImage: url == null ? null : NetworkImage(url),
      child: url == null
          ? const Icon(Icons.person_rounded, color: AppTheme.textPrimary)
          : null,
      ),
    );
  }

  Widget _playerCard(
    Map<String, dynamic>? player, {
    required Widget trailing,
    required bool showOnline,
  }) {
    if (player == null) return const SizedBox.shrink();
    final id = player['user_id']?.toString() ?? '';
    final online = _onlineUsers.contains(id);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: id.isEmpty ? null : () => context.push('/player/$id'),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Row(
            children: [
              Stack(
                children: [
                  _avatar(player),
                  if (showOnline && online)
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: const Color(0xFF35C98A),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppTheme.surface,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShamsName(
                      name: player['display_name']?.toString() ?? 'بازیکن',
                      equipped: _profileShams[player['user_id']?.toString()] == true,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '@${player['username'] ?? ''}  •  سطح ${player['level'] ?? 1}',
                      style: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 12,
                      ),
                    ),
                    if (showOnline)
                      Text(
                        online ? 'آنلاین' : 'آفلاین',
                        style: TextStyle(
                          color: online
                              ? const Color(0xFF35C98A)
                              : AppTheme.textMuted,
                          fontSize: 10,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              trailing,
            ],
          ),
        ),
      ),
    );
  }

  Widget _empty(String message, IconData icon) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 18),
        child: Column(
          children: [
            Icon(icon, size: 42, color: AppTheme.textMuted),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.textMuted, height: 1.7),
            ),
          ],
        ),
      );

  Widget _searchTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _searchController,
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.left,
          decoration: InputDecoration(
            hintText: 'نام کاربری بازیکن را وارد کن',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: IconButton(
              onPressed: () => _searchPlayers(_searchController.text),
              icon: const Icon(Icons.arrow_forward_rounded),
            ),
          ),
          onSubmitted: _searchPlayers,
        ),
        const SizedBox(height: 12),
        if (_searching)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          )
        else if (_searchError != null)
          Text(
            _searchError!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.textMuted),
          )
        else if (_searchController.text.trim().isEmpty)
          _empty('با جست‌وجوی نام کاربری، بازیکنان را پیدا کن.', Icons.people_alt_outlined)
        else if (_searchResults.isEmpty)
          _empty('بازیکنی با این نام کاربری پیدا نشد.', Icons.person_search_rounded)
        else
          ..._searchResults.map((player) {
            final id = player['user_id'] as String;
            final relation = _relationFor(id);
            final status = relation?['status'];
            final incoming =
                status == 'pending' && relation?['requested_by'] != _userId;
            final accepted = status == 'accepted';
            final outgoing =
                status == 'pending' && relation?['requested_by'] == _userId;

            Widget action;
            if (accepted) {
              action = const Chip(label: Text('دوست'));
            } else if (outgoing) {
              action = const Chip(label: Text('ارسال‌شده'));
            } else if (incoming) {
              action = IconButton(
                tooltip: 'پذیرش درخواست',
                onPressed: _busy
                    ? null
                    : () => _acceptRequest(relation!['id'] as String),
                icon: const Icon(Icons.person_add_alt_1_rounded),
              );
            } else if (status == 'blocked') {
              action = const Chip(label: Text('محدود'));
            } else {
              action = IconButton(
                tooltip: 'افزودن دوست',
                onPressed: _busy ? null : () => _sendRequest(id),
                icon: const Icon(Icons.person_add_alt_rounded),
              );
            }
            return _playerCard(
              player,
              trailing: action,
              showOnline: true,
            );
          }),
      ],
    );
  }

  Widget _friendsTab() {
    if (_friends.isEmpty) {
      return _empty('هنوز دوستی اضافه نکرده‌ای. از بخش جست‌وجو بازیکن پیدا کن.',
          Icons.group_outlined);
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: _friends.map((relation) {
        final player = relation['player'] as Map<String, dynamic>?;
        return _playerCard(
          player,
          showOnline: true,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'دعوت به دوئل',
                onPressed: _busy || player == null
                    ? null
                    : () => _inviteToMatch(player['user_id'] as String),
                icon: const Icon(Icons.sports_esports_rounded,
                    color: AppTheme.accent),
              ),
              IconButton(
                tooltip: 'ارسال پیام',
                onPressed: _busy || player == null
                    ? null
                    : () => _openChat(player['user_id'] as String),
                icon: const Icon(Icons.chat_bubble_outline_rounded),
              ),
              IconButton(
                tooltip: 'حذف از دوستان',
                onPressed: _busy
                    ? null
                    : () => _removeRelation(
                          relation['id'] as String,
                          message: 'این بازیکن از فهرست دوستانت حذف شود؟',
                        ),
                icon: const Icon(Icons.person_remove_alt_1_rounded),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _requestsTab() {
    if (_incoming.isEmpty && _outgoing.isEmpty) {
      return _empty('درخواست دوستی جدیدی نداری.', Icons.mark_email_unread_outlined);
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (_incoming.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(6, 8, 6, 10),
            child: Text('درخواست‌های دریافتی',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          ..._incoming.map((relation) => _playerCard(
                relation['player'] as Map<String, dynamic>?,
                showOnline: true,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'پذیرش',
                      onPressed: _busy
                          ? null
                          : () => _acceptRequest(relation['id'] as String),
                      icon: const Icon(Icons.check_circle_rounded,
                          color: Color(0xFF35C98A)),
                    ),
                    IconButton(
                      tooltip: 'رد درخواست',
                      onPressed: _busy
                          ? null
                          : () => _removeRelation(
                                relation['id'] as String,
                                message: 'درخواست دوستی حذف شود؟',
                              ),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              )),
        ],
        if (_outgoing.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(6, 20, 6, 10),
            child: Text('درخواست‌های ارسال‌شده',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          ..._outgoing.map((relation) => _playerCard(
                relation['player'] as Map<String, dynamic>?,
                showOnline: true,
                trailing: IconButton(
                  tooltip: 'لغو درخواست',
                  onPressed: _busy
                      ? null
                      : () => _removeRelation(
                            relation['id'] as String,
                            message: 'درخواست ارسالی لغو شود؟',
                          ),
                  icon: const Icon(Icons.undo_rounded),
                ),
              )),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('جامعه بازیکنان'),
        actions: [
          IconButton(
            tooltip: 'به‌روزرسانی',
            onPressed: _loading ? null : _loadSocial,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            const Tab(text: 'جست‌وجو', icon: Icon(Icons.search_rounded)),
            Tab(
              text: 'درخواست‌ها',
              icon: Badge(
                isLabelVisible: _incoming.isNotEmpty,
                label: Text('${_incoming.length}'),
                child: const Icon(Icons.mail_outline_rounded),
              ),
            ),
            Tab(
              text: 'دوستان',
              icon: Badge(
                isLabelVisible: _friends.isNotEmpty,
                label: Text('${_friends.length}'),
                child: const Icon(Icons.people_alt_outlined),
              ),
            ),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _loadSocial,
                          child: const Text('تلاش دوباره'),
                        ),
                      ],
                    ),
                  ),
                )
              : TabBarView(
                  controller: _tabs,
                  children: [
                    _searchTab(),
                    _requestsTab(),
                    _friendsTab(),
                  ],
                ),
    );
  }
}
