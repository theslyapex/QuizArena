// ignore: deprecated_member_use
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';
import '../../store/presentation/shams_badge.dart';

class AsyncChallengesScreen extends StatefulWidget {
  const AsyncChallengesScreen({super.key});
  @override
  State<AsyncChallengesScreen> createState() => _AsyncChallengesScreenState();
}

class _AsyncChallengesScreenState extends State<AsyncChallengesScreen> {
  final _db = Supabase.instance.client;
  List<Map<String,dynamic>> _friends = [], _challenges = [];
  Map<String,Map<String,dynamic>> _profiles = {};
  final Map<String, bool> _profileShams = {};
  bool _loading = true, _busy = false;
  String? _error;
  String get _uid => _db.auth.currentUser!.id;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() { _loading = true; _error = null; });
    try {
      final r = await Future.wait([
        _db.from('friendships').select('user_low,user_high').eq('status','accepted')
          .or('user_low.eq.' + _uid + ',user_high.eq.' + _uid),
        _db.from('async_challenges').select('id,challenger_user_id,challenged_user_id,status,question_count,created_at')
          .or('challenger_user_id.eq.' + _uid + ',challenged_user_id.eq.' + _uid)
          .order('created_at',ascending:false).limit(100),
      ]);
      final friendIds = <String>{};
      for (final row in List<Map<String,dynamic>>.from(r[0])) {
        friendIds.add(row['user_low']==_uid ? row['user_high'] as String : row['user_low'] as String);
      }
      final ids = <String>{...friendIds};
      final challenges = List<Map<String,dynamic>>.from(r[1]);
      for (final row in challenges) {
        ids.add(row['challenger_user_id']==_uid ? row['challenged_user_id'] as String : row['challenger_user_id'] as String);
      }
      Map<String,Map<String,dynamic>> profiles = {};
      if (ids.isNotEmpty) {
        final data = await _db.from('profiles').select('user_id,username,display_name,avatar_path,level').inFilter('user_id',ids.toList());
        profiles = {for(final p in List<Map<String,dynamic>>.from(data)) p['user_id'] as String:p};
      }
      final shams = await Future.wait(ids.map((id) async {
        try { final cosmetics = await _db.rpc('get_public_player_cosmetics', params: {'p_user_id': id}); return MapEntry(id, (cosmetics as Map)['shams_badge_key']?.toString() == 'badge_shams'); }
        catch (_) { return MapEntry<String, bool>(id, false); }
      }));
      if (!mounted) return;
      setState(() {
        _profileShams..clear()..addEntries(shams);
        _friends = friendIds.where((id) => !challenges.any((c) =>
          (['pending','accepted'].contains(c['status']) && ((c['challenger_user_id']==_uid && c['challenged_user_id']==id) ||
          (c['challenged_user_id']==_uid && c['challenger_user_id']==id)))))
          .map((id)=>profiles[id] ?? {'user_id':id}).toList();
        _challenges=challenges; _profiles=profiles; _loading=false;
      });
    } catch (_) {
      if (mounted) setState(() { _loading=false; _error='دریافت اطلاعات چالش‌ها انجام نشد.'; });
    }
  }

  Future<void> _create(Map<String,dynamic> friend) async {
    if (_busy) return;
    setState(()=>_busy=true);
    try {
      await _db.rpc('create_async_challenge',params:{'p_friend_id':friend['user_id']});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content:Text('چالش برای ' + (friend['display_name']?.toString() ?? 'دوستت') + ' ارسال شد.')));
      await _load();
    } on PostgrestException catch(e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(
        e.code=='23505' ? 'بین شما یک چالش باز وجود دارد.' :
        e.code=='42501' ? 'ارسال چالش فقط برای دوستان تأییدشده امکان‌پذیر است.' :
        'ارسال چالش انجام نشد.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('ارتباط با سرور برقرار نشد.')));
    } finally { if(mounted) setState(()=>_busy=false); }
  }

  Future<void> _respond(Map<String,dynamic> row,bool accept) async {
    if(_busy) return;
    setState(()=>_busy=true);
    try {
      await _db.rpc('respond_async_challenge',params:{'p_challenge_id':row['id'],'p_accept':accept});
      await _load();
      if(accept && mounted) context.push('/async-challenge/' + row['id'].toString());
    } catch (_) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('پاسخ به چالش انجام نشد.')));
      await _load();
    } finally { if(mounted) setState(()=>_busy=false); }
  }

  Widget _avatar(Map<String,dynamic>? p) {
    final path=p?['avatar_path']?.toString();
    final url=path==null || path.isEmpty ? null : _db.storage.from('avatars').getPublicUrl(path);
    return CircleAvatar(radius:22,backgroundColor:AppTheme.primary.withValues(alpha:.2),
      backgroundImage:url==null?null:NetworkImage(url),
      child:url==null?const Icon(Icons.person_rounded):null);
  }

  String _status(String s)=>switch(s) {
    'pending'=>'در انتظار پاسخ','accepted'=>'در جریان','completed'=>'پایان‌یافته',
    'declined'=>'ردشده','cancelled'=>'لغوشده','expired'=>'منقضی‌شده',_=>s
  };

  Widget _challengeCard(Map<String,dynamic> row) {
    final incoming=row['challenged_user_id']==_uid;
    final other=incoming?row['challenger_user_id']:row['challenged_user_id'];
    final p=_profiles[other];
    final status=row['status'].toString();
    return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(children:[
      Row(children:[
        _avatar(p),const SizedBox(width:10),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          ShamsName(name:p?['display_name']?.toString()??'بازیکن',equipped:_profileShams[p?['user_id']?.toString()] == true,style:const TextStyle(fontWeight:FontWeight.bold)),
          Text('@' + (p?['username']?.toString()??'') + ' • ' + _status(status),
            style:const TextStyle(color:AppTheme.textMuted,fontSize:11)),
        ])),
        Text((row['question_count']??10).toString()+' سؤال',style:const TextStyle(color:AppTheme.textMuted,fontSize:11)),
      ]),
      if(status=='pending' && incoming) Align(alignment:AlignmentDirectional.centerEnd,child:Wrap(children:[
        TextButton(onPressed:_busy?null:()=>_respond(row,false),child:const Text('رد')),
        FilledButton(onPressed:_busy?null:()=>_respond(row,true),child:const Text('پذیرش')),
      ])),
      if(status=='accepted'||status=='completed') Align(alignment:AlignmentDirectional.centerEnd,
        child:FilledButton.tonal(onPressed:()=>context.push('/async-challenge/'+row['id'].toString()),
          child:Text(status=='completed'?'مشاهده نتیجه':'ادامه چالش'))),
    ])));
  }

  Widget _heading(String title,int n)=>Padding(padding:const EdgeInsets.only(bottom:8),
    child:Row(children:[Text(title,style:const TextStyle(fontSize:17,fontWeight:FontWeight.bold)),
      const SizedBox(width:8),Text(n.toString(),style:const TextStyle(color:AppTheme.textMuted))]));

  @override
  Widget build(BuildContext context) {
    final incoming=_challenges.where((r)=>r['challenged_user_id']==_uid&&r['status']=='pending').toList();
    final active=_challenges.where((r)=>r['status']=='accepted').toList();
    final history=_challenges.where((r)=>['completed','declined','cancelled','expired'].contains(r['status'])).toList();
    return Scaffold(appBar:AppBar(title:const Text('چالش‌های غیرهم‌زمان')),
      body:_loading?const Center(child:CircularProgressIndicator()):
      _error!=null?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
        Text(_error!),TextButton(onPressed:_load,child:const Text('تلاش دوباره'))])):
      RefreshIndicator(onRefresh:_load,child:ListView(padding:const EdgeInsets.all(16),children:[
        Container(padding:const EdgeInsets.all(17),decoration:BoxDecoration(
          borderRadius:BorderRadius.circular(20),gradient:LinearGradient(colors:[
            AppTheme.primary.withValues(alpha:.28),AppTheme.surface]),
          border:Border.all(color:AppTheme.primary.withValues(alpha:.35))),
          child:const Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('رقابت در زمان دلخواه',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
            SizedBox(height:6),Text('برای دوستت چالش بفرست. هر بازیکن جداگانه به همان ۱۰ سؤال پاسخ می‌دهد و نتیجه پس از پایان هر دو نوبت مشخص می‌شود.',
              style:TextStyle(color:AppTheme.textMuted,height:1.7)),
          ])),
        const SizedBox(height:22),_heading('دعوت از دوستان',_friends.length),
        if(_friends.isEmpty) const Card(child:Padding(padding:EdgeInsets.all(16),
          child:Text('برای ارسال چالش باید دوستی تأییدشده داشته باشی.')))
        else ..._friends.map((p)=>Card(child:ListTile(
          leading:_avatar(p),title:ShamsName(name:p['display_name']?.toString()??'بازیکن',equipped:_profileShams[p['user_id']?.toString()] == true),
          subtitle:Text('@'+(p['username']?.toString()??'')),
          trailing:IconButton(onPressed:_busy?null:()=>_create(p),tooltip:'ارسال چالش',
            icon:const Icon(Icons.send_rounded,color:AppTheme.accent))))),
        const SizedBox(height:20),_heading('دعوت‌های دریافتی',incoming.length),...incoming.map(_challengeCard),
        const SizedBox(height:14),_heading('چالش‌های فعال',active.length),...active.map(_challengeCard),
        const SizedBox(height:14),_heading('تاریخچه',history.length),...history.take(20).map(_challengeCard),
        if(_challenges.isEmpty) const Padding(padding:EdgeInsets.all(24),
          child:Center(child:Text('هنوز چالشی ثبت نکرده‌ای.'))),
      ])));
  }
}

class AsyncChallengePlayScreen extends StatefulWidget {
  const AsyncChallengePlayScreen({super.key,required this.challengeId});
  final String challengeId;
  @override
  State<AsyncChallengePlayScreen> createState()=>_AsyncChallengePlayScreenState();
}

class _AsyncChallengePlayScreenState extends State<AsyncChallengePlayScreen> {
  final _db=Supabase.instance.client;
  Map<String,dynamic>? _state;
  Timer? _timer;
  bool _loading=true,_busy=false;
  String? _error;
  String get _uid=>_db.auth.currentUser!.id;

  @override
  void initState(){super.initState();_refresh();_timer=Timer.periodic(const Duration(seconds:1),(_)=>_refresh(silent:true));}
  @override
  void dispose(){_timer?.cancel();super.dispose();}

  Future<void> _refresh({bool silent=false}) async {
    if(!mounted||_busy) return;
    try {
      final r=await _db.rpc('get_async_challenge_state',params:{'p_challenge_id':widget.challengeId});
      if(mounted)setState(()=>_state=Map<String,dynamic>.from(r));
    } catch (_) {
      if(mounted&&!silent)setState(()=>_error='دریافت وضعیت چالش انجام نشد.');
    } finally {if(mounted&&_loading)setState(()=>_loading=false);}
  }

  Future<void> _answer(String q,String option) async {
    if(_busy)return;setState(()=>_busy=true);
    try {
      await _db.rpc('submit_async_challenge_answer',params:{
        'p_challenge_id':widget.challengeId,'p_question_id':q,'p_option_id':option});
      await _refresh();
    } on PostgrestException catch(e) {
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(
        e.code=='57014'?'زمان این سؤال تمام شده است.':'ثبت پاسخ انجام نشد.')));
      await _refresh();
    } catch (_) {
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('ارتباط با سرور برقرار نشد.')));
    } finally {if(mounted)setState(()=>_busy=false);}
  }

  String _fa(Object? v) {
    const en='0123456789',fa='۰۱۲۳۴۵۶۷۸۹';
    return (v?.toString()??'').split('').map((c){final i=en.indexOf(c);return i<0?c:fa[i];}).join();
  }

  @override
  Widget build(BuildContext context) {
    final s=_state;
    final q = s != null && s['question'] is Map
        ? Map<String, dynamic>.from(s['question'] as Map)
        : null;
    final a = s != null && s['my_attempt'] is Map
        ? Map<String, dynamic>.from(s['my_attempt'] as Map)
        : null;
    final done=a?['completed_at']!=null;
    final completed=s?['status']=='completed';
    final seconds = q?['remaining_seconds'] as int? ?? 0;
    final results = s != null && s['results'] is List
        ? List<Map<String, dynamic>>.from(s['results'] as List)
        : <Map<String, dynamic>>[];
    final other=s==null?null:(s['challenger_user_id']==_uid?s['challenged_user_id']:s['challenger_user_id']);
    final mineRows=results.where((r)=>r['user_id']==_uid).toList();
    final rivalRows=results.where((r)=>r['user_id']==other).toList();
    final mine=mineRows.isEmpty?null:mineRows.first;
    final rival=rivalRows.isEmpty?null:rivalRows.first;
    final tie=mine!=null&&rival!=null&&mine['score']==rival['score']&&mine['correct_answers']==rival['correct_answers']&&mine['total_time_ms']==rival['total_time_ms'];
    final won=mine!=null&&rival!=null&&!tie&&results.isNotEmpty&&results.first['user_id']==_uid;
    return Scaffold(appBar:AppBar(title:const Text('مسابقه غیرهم‌زمان')),
      body:_loading?const Center(child:CircularProgressIndicator()):
      _error!=null?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
        Text(_error!),TextButton(onPressed:_refresh,child:const Text('تلاش دوباره'))])):
      s==null?const SizedBox.shrink():RefreshIndicator(onRefresh:_refresh,child:ListView(padding:const EdgeInsets.all(18),children:[
        if(completed)...[
          Icon(tie?Icons.handshake_rounded:won?Icons.emoji_events_rounded:Icons.flag_rounded,size:54,color:AppTheme.accent),
          const SizedBox(height:12),Text(tie?'مسابقه مساوی شد':won?'تو برنده شدی!':'رقابت به پایان رسید',
            textAlign:TextAlign.center,style:const TextStyle(fontSize:22,fontWeight:FontWeight.bold)),
          const SizedBox(height:18),...results.map((r)=>Card(child:ListTile(
            title:Text(r['user_id']==_uid?'عملکرد تو':'عملکرد دوستت'),
            subtitle:Text(_fa(r['correct_answers'])+' پاسخ صحیح  •  '+_fa(r['total_time_ms'])+' میلی‌ثانیه'),
            trailing:Text(_fa(r['score'])+' امتیاز',style:const TextStyle(color:AppTheme.accent,fontWeight:FontWeight.bold))))),
          FilledButton(onPressed:()=>context.pop(),child:const Text('بازگشت')),
        ] else if(s['status']=='pending')...[
          const Icon(Icons.hourglass_top_rounded,size:50,color:AppTheme.accent),
          const Text('در انتظار پذیرش چالش',textAlign:TextAlign.center,style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
          const Text('پس از پذیرش دوستت، نوبت خودت را آغاز کن.',textAlign:TextAlign.center),
        ] else if(s['status']!='accepted')...[
          Text('وضعیت چالش: '+s['status'].toString(),textAlign:TextAlign.center),
        ] else if(done||q==null)...[
          const Icon(Icons.task_alt_rounded,size:50,color:AppTheme.accent),
          const Text('نوبت تو به پایان رسید',textAlign:TextAlign.center,style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
          const SizedBox(height:8),Text('امتیاز تو: '+_fa(a?['score'])+'  •  پاسخ صحیح: '+_fa(a?['correct_answers']),textAlign:TextAlign.center),
          const SizedBox(height:8),const Text('منتظر بمان تا دوستت هم چالش را تمام کند. نتیجه نهایی پس از پایان هر دو نوبت نمایش داده می‌شود.',
            textAlign:TextAlign.center,style:TextStyle(color:AppTheme.textMuted,height:1.7)),
          OutlinedButton(onPressed:_refresh,child:const Text('به‌روزرسانی وضعیت')),
        ] else ...[
          Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
            Text('سؤال '+_fa(q['position'])+' از '+_fa(s['question_count']),style:const TextStyle(fontWeight:FontWeight.bold)),
            Text(_fa(seconds)+' ثانیه',style:TextStyle(color:seconds<=5?Colors.redAccent:AppTheme.accent,fontWeight:FontWeight.bold)),
          ]),
          const SizedBox(height:12),ClipRRect(borderRadius:BorderRadius.circular(20),child:LinearProgressIndicator(
            value:seconds/(s['per_question_seconds'] as int),minHeight:7)),
          const SizedBox(height:24),Text(q['prompt_fa'].toString(),style:const TextStyle(fontSize:19,fontWeight:FontWeight.bold,height:1.7)),
          const SizedBox(height:18),...(q['options'] as List).map((raw){
            final o=Map<String,dynamic>.from(raw as Map);
            return Padding(padding:const EdgeInsets.only(bottom:10),child:SizedBox(width:double.infinity,
              child:OutlinedButton(onPressed:_busy||seconds<=0?null:()=>_answer(q['id'].toString(),o['id'].toString()),
                style:OutlinedButton.styleFrom(padding:const EdgeInsets.all(16),alignment:AlignmentDirectional.centerStart),
                child:Text(o['text_fa'].toString(),textAlign:TextAlign.start))));
          }),
          const Text('برای هر سؤال ۲۰ ثانیه فرصت داری. پس از پایان زمان، سؤال بدون امتیاز ثبت می‌شود.',
            style:TextStyle(color:AppTheme.textMuted,fontSize:12,height:1.7)),
        ],
      ])));
  }
}
