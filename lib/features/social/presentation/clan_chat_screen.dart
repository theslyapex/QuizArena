import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';
import '../../store/presentation/premium_profile_frame.dart';

class ClanChatScreen extends StatefulWidget {
  const ClanChatScreen({super.key, required this.clanId, required this.clanName, required this.clanTag});
  final String clanId, clanName, clanTag;
  @override
  State<ClanChatScreen> createState() => _ClanChatScreenState();
}

class _ClanChatScreenState extends State<ClanChatScreen> {
  final _db = Supabase.instance.client;
  final _text = TextEditingController();
  final _scroll = ScrollController();
  RealtimeChannel? _channel;
  List<Map<String, dynamic>> _messages = [], _members = [];
  Map<String, dynamic>? _reply;
  Timer? _typingTimer, _typingExpiry;
  String? _typing, _error;
  bool _loading = true, _sending = false, _typingSent = false;
  String? _memberFrameKey;
  String get _uid => _db.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    _load();
    _channel = _db.channel('clan-chat:${widget.clanId}')
      .onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'clan_messages',
        filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'clan_id', value: widget.clanId),
        callback: (_) => _loadMessages())
      .onBroadcast(event: 'typing', callback: (p) {
        final data = p['payload'];
        if (data is! Map || data['user_id']?.toString() == _uid || !mounted) return;
        setState(() => _typing = data['name']?.toString() ?? 'عضو کلن');
        _typingExpiry?.cancel();
        _typingExpiry = Timer(const Duration(seconds: 3), () { if (mounted) setState(() => _typing = null); });
      })
      .onPresenceSync((payload) { if (mounted) setState(() {}); })
      .subscribe((status, error) {
        if (status == RealtimeSubscribeStatus.subscribed) _channel?.track({'user_id': _uid});
      });
  }

  @override
  void dispose() {
    _typingTimer?.cancel(); _typingExpiry?.cancel();
    final c = _channel;
    if (c != null) { c.untrack(); _db.removeChannel(c); }
    _text.dispose(); _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final result = await _db.rpc('get_clan_hub');
      final hub = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
      final clan = hub['my_clan'];
      if (clan is! Map || clan['id']?.toString() != widget.clanId) throw Exception();
      _members = (hub['members'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      try {
        final store = await _db.rpc('get_clan_store');
        if (store is Map && store['loadout'] is Map) _memberFrameKey = (store['loadout'] as Map)['member_frame_key']?.toString();
      } catch (_) {}
      await _loadMessages();
    } catch (_) {
      if (mounted) setState(() { _error = 'دسترسی به گفت‌وگوی این کلن امکان‌پذیر نیست.'; _loading = false; });
    }
  }

  Future<void> _loadMessages() async {
    try {
      final result = await _db.rpc('get_clan_chat_messages', params: {'p_clan_id': widget.clanId, 'p_limit': 80});
      final rows = result is List ? result.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() { _messages = rows; _loading = false; _error = null; });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
      });
    } catch (_) { if (mounted) setState(() { _error = 'دریافت پیام‌ها انجام نشد.'; _loading = false; }); }
  }

  void _typingChanged(String value) {
    if (value.trim().isEmpty || _typingSent) return;
    _typingSent = true;
    final me = _members.where((m) => m['user_id']?.toString() == _uid).firstOrNull;
    _channel?.sendBroadcastMessage(event: 'typing', payload: {'user_id': _uid, 'name': me?['display_name'] ?? 'عضو کلن'});
    _typingTimer?.cancel(); _typingTimer = Timer(const Duration(seconds: 2), () => _typingSent = false);
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    if (body.length > 2000) { _toast('حداکثر طول پیام ۲۰۰۰ نویسه است.'); return; }
    setState(() => _sending = true);
    try {
      await _db.rpc('send_clan_chat_message', params: {
        'p_clan_id': widget.clanId, 'p_body': body, 'p_reply_to_id': _reply?['id'],
      });
      _text.clear(); setState(() => _reply = null); await _loadMessages();
    } catch (_) { _toast('ارسال پیام انجام نشد. دسترسی عضویت را بررسی کن.'); }
    finally { if (mounted) setState(() => _sending = false); }
  }

  Future<void> _delete(Map<String, dynamic> m) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف پیام'), content: const Text('پیام برای اعضای کلن حذف شود؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
      ]));
    if (yes != true) return;
    try { await _db.rpc('delete_clan_chat_message', params: {'p_message_id': m['id']}); await _loadMessages(); }
    catch (_) { _toast('فقط پیام خودت تا ۱۵ دقیقه قابل حذف است.'); }
  }

  void _toast(String v) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(v))); }
  String _fa(Object? v) {
    const en='0123456789', fa='۰۱۲۳۴۵۶۷۸۹';
    return (v?.toString() ?? '').split('').map((c) { final i=en.indexOf(c); return i<0?c:fa[i]; }).join();
  }
  String _time(Object? v) {
    final d=DateTime.tryParse(v?.toString() ?? '')?.toLocal();
    return d==null?'':'${_fa(d.hour.toString().padLeft(2,'0'))}:${_fa(d.minute.toString().padLeft(2,'0'))}';
  }

  @override
  Widget build(BuildContext context) {
    final online = _channel?.presenceState().length ?? 0;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(titleSpacing: 4, title: Row(children: [
        Container(width: 42,height: 42,decoration: BoxDecoration(borderRadius: BorderRadius.circular(13),
          gradient: const LinearGradient(colors:[Color(0xFF8A65D8),Color(0xFF35285D)]),
          border: Border.all(color: const Color(0xFFFFC857).withValues(alpha:.4))),
          child: const Icon(Icons.forum_rounded,color:Color(0xFFFFD978))),
        const SizedBox(width:10), Expanded(child: Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(widget.clanName,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:15,fontWeight:FontWeight.w900)),
          Text('${_fa(online)} نفر آنلاین · گفت‌وگوی اختصاصی کلن',style:const TextStyle(fontSize:9,color:AppTheme.textMuted)),
        ])),
      ]), actions:[IconButton(onPressed:_load,icon:const Icon(Icons.refresh_rounded))]),
      body: Column(children:[
        Container(margin:const EdgeInsets.fromLTRB(14,8,14,4),padding:const EdgeInsets.all(13),
          decoration:BoxDecoration(borderRadius:BorderRadius.circular(16),
            gradient:const LinearGradient(colors:[Color(0xFF32254F),Color(0xFF1D233A)]),
            border:Border.all(color:const Color(0xFFB69AFF).withValues(alpha:.25))),
          child:Row(children:[const Icon(Icons.shield_moon_rounded,color:Color(0xFFFFD166)),
            const SizedBox(width:9),Expanded(child:Text('اتاق فرماندهی ${widget.clanTag}',
              style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900,fontSize:11))),
            Text('${_fa(_members.length)} عضو',style:const TextStyle(color:Color(0xFFC6B8E8),fontSize:10))])),
        if (_typing!=null) Padding(padding:const EdgeInsets.all(8),child:Text('\$_typing در حال نوشتن است...',
          style:const TextStyle(color:Color(0xFFB69AFF),fontSize:10))),
        Expanded(child:_loading?const Center(child:CircularProgressIndicator())
          :_error!=null?Center(child:Text(_error!,textAlign:TextAlign.center))
          :_messages.isEmpty?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
            const Icon(Icons.forum_outlined,size:55,color:Color(0xFFB69AFF)),
            const SizedBox(height:12),const Text('اتاق کلن آماده است!',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
            const SizedBox(height:5),const Text('اولین پیام را بفرست و گفت‌وگو را شروع کن.',style:TextStyle(color:AppTheme.textMuted,fontSize:11)),
          ]))
          :ListView.builder(controller:_scroll,padding:const EdgeInsets.all(14),itemCount:_messages.length,
            itemBuilder:(ctx,i)=>_message(_messages[i]))),
        _composer(),
      ]),
    );
  }

  Widget _message(Map<String,dynamic> m) {
    final mine=m['sender_id']?.toString()==_uid, deleted=m['deleted_at']!=null;
    final name=m['sender_name']?.toString()??'عضو کلن';
    final member=_members.where((x)=>x['user_id']?.toString()==m['sender_id']?.toString()).firstOrNull;
    final path=member?['avatar_path']?.toString();
    final url=path==null||path.isEmpty?null:(path.startsWith('http')?path:_db.storage.from('avatars').getPublicUrl(path));
    final initial=name.trim().isEmpty?'؟':name.trim().substring(0,1);
    final avatar=PremiumProfileFrame(frameKey:_memberFrameKey,size:34,child:SizedBox(width:34,height:34,
      child:ClipOval(child:url==null
        ?Container(color:const Color(0xFF453765),alignment:Alignment.center,child:Text(initial,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900)))
        :Image.network(url,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Container(color:const Color(0xFF453765),alignment:Alignment.center,
          child:Text(initial,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900)))))));
    return GestureDetector(onLongPress:mine&&!deleted?()=>_delete(m):null,
      child:Padding(padding:const EdgeInsets.symmetric(vertical:5),
        child:Row(mainAxisAlignment:mine?MainAxisAlignment.end:MainAxisAlignment.start,crossAxisAlignment:CrossAxisAlignment.end,children:[
          if(!mine) ...[avatar,const SizedBox(width:7)],
          Flexible(child:Container(constraints:BoxConstraints(maxWidth:MediaQuery.sizeOf(context).width*.76),
            margin:const EdgeInsets.symmetric(vertical:2),
            padding:const EdgeInsets.fromLTRB(13,9,13,8),
            decoration:BoxDecoration(color:mine?const Color(0xFF5C438F):const Color(0xFF202A40),
              borderRadius:BorderRadius.only(topLeft:const Radius.circular(17),topRight:const Radius.circular(17),
                bottomLeft:Radius.circular(mine?17:5),bottomRight:Radius.circular(mine?5:17)),
              border:Border.all(color:mine?const Color(0xFFB69AFF).withValues(alpha:.22):Colors.white.withValues(alpha:.05))),
            child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              if(!mine)Text(name,style:const TextStyle(color:Color(0xFFFFD166),fontSize:10,fontWeight:FontWeight.w900)),
              if(m['reply_body']!=null)Container(width:double.infinity,margin:const EdgeInsets.symmetric(vertical:5),
                padding:const EdgeInsets.all(7),decoration:BoxDecoration(color:Colors.black.withValues(alpha:.15),
                  borderRadius:BorderRadius.circular(8),border:const Border(right:BorderSide(color:Color(0xFFFFC857),width:2))),
                child:Text(m['reply_body'].toString(),maxLines:2,overflow:TextOverflow.ellipsis,
                  style:const TextStyle(color:Color(0xFFC8C2D8),fontSize:10))),
              Text(deleted?'این پیام حذف شده است.':m['body']?.toString()??'',
                style:TextStyle(color:deleted?AppTheme.textMuted:Colors.white,fontSize:12,height:1.7)),
              Row(mainAxisSize:MainAxisSize.min,children:[
                Text(_time(m['created_at']),style:const TextStyle(color:Color(0xFFB9C1D3),fontSize:9)),
                if(!deleted)IconButton(visualDensity:VisualDensity.compact,constraints:const BoxConstraints.tightFor(width:25,height:22),
                  padding:EdgeInsets.zero,onPressed:()=>setState(()=>_reply=m),
                  icon:const Icon(Icons.reply_rounded,size:15,color:Color(0xFFFFD166))),
              ]),
            ]))),
          if(mine) ...[const SizedBox(width:7),avatar],
        ])),
    );
  }

  Widget _composer()=>SafeArea(top:false,child:Container(padding:const EdgeInsets.fromLTRB(12,9,12,10),
    decoration:BoxDecoration(color:const Color(0xFF151D30),border:Border(top:BorderSide(color:Colors.white.withValues(alpha:.07)))),
    child:Column(mainAxisSize:MainAxisSize.min,children:[
      if(_reply!=null) Row(children:[
        const Icon(Icons.reply_rounded,color:Color(0xFFFFD166),size:16),
        Expanded(child:Text('پاسخ به: ' + (_reply?['sender_name']?.toString() ?? 'عضو کلن'),style:const TextStyle(fontSize:10,color:Color(0xFFE0D5F5)))),
        IconButton(onPressed:()=>setState(()=>_reply=null),icon:const Icon(Icons.close_rounded,size:16)),
      ]),
      Row(crossAxisAlignment:CrossAxisAlignment.end,children:[
        IconButton(onPressed:(){_text.text='${_text.text} 🔥';_text.selection=TextSelection.collapsed(offset:_text.text.length);},
          icon:const Icon(Icons.emoji_emotions_outlined,color:Color(0xFFFFD166))),
        Expanded(child:TextField(controller:_text,onChanged:_typingChanged,minLines:1,maxLines:5,maxLength:2000,
          decoration:InputDecoration(hintText:'پیامت را برای اعضای کلن بنویس...',counterText:'',filled:true,
            fillColor:const Color(0xFF202A40),contentPadding:const EdgeInsets.symmetric(horizontal:14,vertical:12),
            border:OutlineInputBorder(borderRadius:BorderRadius.circular(19),borderSide:BorderSide.none)))),
        const SizedBox(width:8),
        Container(width:46,height:46,decoration:BoxDecoration(borderRadius:BorderRadius.circular(16),
          gradient:const LinearGradient(colors:[Color(0xFFFFD978),Color(0xFFC78B31)])),
          child:IconButton(onPressed:_sending?null:_send,icon:_sending
            ?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2,color:Color(0xFF241A35)))
            :const Icon(Icons.send_rounded,color:Color(0xFF241A35)))),
      ]),
    ])));
}
