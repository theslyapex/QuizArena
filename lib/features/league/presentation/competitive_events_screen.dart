import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';

class CompetitiveEventsScreen extends StatefulWidget {
  const CompetitiveEventsScreen({super.key});
  @override
  State<CompetitiveEventsScreen> createState() => _CompetitiveEventsScreenState();
}

class _CompetitiveEventsScreenState extends State<CompetitiveEventsScreen> {
  final _db = Supabase.instance.client;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _events = [];
  final Set<String> _busy = {};

  @override
  void initState() { super.initState(); _load(); }

  String _fa(Object? value) {
    const a='0123456789'; const b='۰۱۲۳۴۵۶۷۸۹';
    return (value?.toString() ?? '۰').split('').map((c) {
      final i=a.indexOf(c); return i<0?c:b[i];
    }).join();
  }

  String _date(Object? raw) {
    final d=DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    if(d==null) return 'نامشخص';
    return '${_fa(d.day)}/${_fa(d.month)}/${_fa(d.year)}';
  }

  Future<void> _load() async {
    setState(() { _loading=true; _error=null; });
    try {
      final raw=await _db.rpc('get_competitive_events');
      final rows=(raw as List).whereType<Map>().map((e)=>Map<String,dynamic>.from(e)).toList();
      if(!mounted)return;
      setState(() { _events=rows; _loading=false; });
    } catch (_) {
      if(!mounted)return;
      setState(() { _error='دریافت رویدادها ممکن نشد.'; _loading=false; });
    }
  }

  Future<void> _act(Map<String,dynamic> event,String action) async {
    final id=event['id']?.toString() ?? '';
    if(id.isEmpty || _busy.contains(id)) return;
    setState(()=>_busy.add(id));
    try {
      if(action=='join') {
        await _db.rpc('join_competitive_event',params:{'p_event_id':id});
      } else {
        final reward=await _db.rpc('claim_competitive_event_reward',params:{'p_event_id':id});
        if(mounted) {
          final data=Map<String,dynamic>.from(reward as Map);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('جایزه دریافت شد: ${_fa(data['coins'])} سکه و ${_fa(data['gems'])} الماس'),
          ));
        }
      }
      await _load();
    } catch (_) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text('این عملیات انجام نشد. وضعیت رویداد را دوباره بررسی کن.')));
    } finally {
      if(mounted)setState(()=>_busy.remove(id));
    }
  }

  Widget _stat(String value,String label,IconData icon) => Expanded(child:Container(
    padding:const EdgeInsets.symmetric(vertical:10,horizontal:7),
    decoration:BoxDecoration(color:Colors.white.withValues(alpha:.055),borderRadius:BorderRadius.circular(13)),
    child:Column(children:[
      Icon(icon,color:AppTheme.accent,size:17),const SizedBox(height:5),
      Text(value,style:const TextStyle(fontWeight:FontWeight.w900,fontSize:14)),
      Text(label,style:const TextStyle(color:AppTheme.textMuted,fontSize:9)),
    ]),
  ));

  Widget _eventCard(Map<String,dynamic> e) {
    final joined=e['joined']==true, completed=e['completed']==true, claimed=e['claimed']==true;
    final matches=(e['matches_played'] as num?)?.toInt()??0;
    final wins=(e['wins'] as num?)?.toInt()??0;
    final targetMatches=(e['target_matches'] as num?)?.toInt()??0;
    final targetWins=(e['target_wins'] as num?)?.toInt()??0;
    final matchProgress=targetMatches==0?1:(matches/targetMatches).clamp(0.0,1.0);
    final winProgress=targetWins==0?1:(wins/targetWins).clamp(0.0,1.0);
    final id=e['id']?.toString()??'';
    final busy=_busy.contains(id);
    final board=e['leaderboard'] is List ? List<dynamic>.from(e['leaderboard']) : <dynamic>[];
    final status=e['status']?.toString();
    return Container(
      margin:const EdgeInsets.only(bottom:16),
      padding:const EdgeInsets.all(16),
      decoration:BoxDecoration(
        borderRadius:BorderRadius.circular(24),
        gradient:const LinearGradient(begin:Alignment.topRight,end:Alignment.bottomLeft,
          colors:[Color(0xFF49366F),Color(0xFF24243F),Color(0xFF191E31)]),
        border:Border.all(color:AppTheme.accent.withValues(alpha:.25)),
        boxShadow:[BoxShadow(color:Colors.black.withValues(alpha:.15),blurRadius:18,offset:const Offset(0,8))],
      ),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          Container(width:48,height:48,decoration:BoxDecoration(
            borderRadius:BorderRadius.circular(16),color:AppTheme.accent.withValues(alpha:.15)),
            child:const Icon(Icons.bolt_rounded,color:AppTheme.accent,size:28)),
          const SizedBox(width:11),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(e['title_fa']?.toString()??'رویداد رقابتی',
              style:const TextStyle(fontSize:16,fontWeight:FontWeight.w900)),
            const SizedBox(height:4),
            Text(status=='active'?'رویداد فعال':'رویداد رقابتی',
              style:const TextStyle(color:Color(0xFF64D7A2),fontSize:10,fontWeight:FontWeight.bold)),
          ])),
          const Icon(Icons.local_fire_department_rounded,color:Color(0xFFFFB74D),size:25),
        ]),
        const SizedBox(height:12),
        Text(e['description_fa']?.toString()??'',
          style:const TextStyle(color:AppTheme.textMuted,fontSize:12,height:1.6)),
        const SizedBox(height:13),
        Row(children:[
          _stat('${_fa(e['participants'])}','شرکت‌کننده',Icons.groups_rounded),
          const SizedBox(width:8),
          _stat('${_fa(e['reward_coins'])}','سکه جایزه',Icons.monetization_on_rounded),
          const SizedBox(width:8),
          _stat('${_fa(e['reward_gems'])}','الماس',Icons.diamond_rounded),
        ]),
        const SizedBox(height:13),
        Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
          const Text('مهلت رویداد',style:TextStyle(color:AppTheme.textMuted,fontSize:10)),
          Text(_date(e['ends_at']),style:const TextStyle(fontSize:11,fontWeight:FontWeight.bold)),
        ]),
        if(joined)...[
          const SizedBox(height:16),
          Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
            const Text('مسابقه‌های انجام‌شده',style:TextStyle(fontSize:11,fontWeight:FontWeight.bold)),
            Text('${_fa(matches)} از ${_fa(targetMatches)}',style:const TextStyle(color:AppTheme.accent,fontSize:11)),
          ]),
          const SizedBox(height:6),
          ClipRRect(borderRadius:BorderRadius.circular(20),child:LinearProgressIndicator(
            value:matchProgress,minHeight:8,backgroundColor:Colors.white12,color:AppTheme.accent)),
          const SizedBox(height:12),
          Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
            const Text('پیروزی‌ها',style:TextStyle(fontSize:11,fontWeight:FontWeight.bold)),
            Text('${_fa(wins)} از ${_fa(targetWins)}',style:const TextStyle(color:Color(0xFF64D7A2),fontSize:11)),
          ]),
          const SizedBox(height:6),
          ClipRRect(borderRadius:BorderRadius.circular(20),child:LinearProgressIndicator(
            value:winProgress,minHeight:8,backgroundColor:Colors.white12,color:const Color(0xFF64D7A2))),
        ],
        const SizedBox(height:14),
        if(!joined && status=='active')
          SizedBox(width:double.infinity,child:FilledButton(
            onPressed:busy?null:()=>_act(e,'join'),
            child:busy?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2))
              :const Text('شرکت در رویداد'),
          ))
        else if(completed && !claimed)
          SizedBox(width:double.infinity,child:FilledButton.icon(
            onPressed:busy?null:()=>_act(e,'claim'),
            icon:const Icon(Icons.card_giftcard_rounded),label:const Text('دریافت جایزه'),
          ))
        else if(claimed)
          const Row(children:[Icon(Icons.verified_rounded,color:Color(0xFF64D7A2),size:18),
            SizedBox(width:7),Text('جایزه دریافت شده است',style:TextStyle(color:Color(0xFF64D7A2),fontWeight:FontWeight.bold,fontSize:11))])
        else if(joined)
          const Row(children:[Icon(Icons.flag_rounded,color:AppTheme.accent,size:18),
            SizedBox(width:7),Text('در رویداد شرکت داری',style:TextStyle(color:AppTheme.accent,fontWeight:FontWeight.bold,fontSize:11))]),
        if(board.isNotEmpty)...[
          const SizedBox(height:16),
          const Text('رتبه‌بندی رویداد',style:TextStyle(fontWeight:FontWeight.w900,fontSize:13)),
          const SizedBox(height:7),
          for(var i=0;i<board.length;i++)
            if(board[i] is Map) Padding(
              padding:const EdgeInsets.symmetric(vertical:5),
              child:Row(children:[
                SizedBox(width:24,child:Text(_fa(i+1),style:const TextStyle(color:AppTheme.accent,fontWeight:FontWeight.w900))),
                Expanded(child:Text((board[i] as Map)['display_name']?.toString()??(board[i] as Map)['username']?.toString()??'بازیکن',
                  maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:11))),
                Text('${_fa((board[i] as Map)['points'])} امتیاز',style:const TextStyle(color:AppTheme.textMuted,fontSize:10)),
              ]),
            ),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('رویدادهای ویژه آرنا'),
      actions:[IconButton(onPressed:_loading?null:_load,icon:const Icon(Icons.refresh_rounded))]),
    body:_loading?const Center(child:CircularProgressIndicator())
      :_error!=null?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
        Text(_error!),TextButton(onPressed:_load,child:const Text('تلاش دوباره'))]))
      :RefreshIndicator(onRefresh:_load,child:_events.isEmpty
        ?ListView(physics:const AlwaysScrollableScrollPhysics(),padding:const EdgeInsets.all(28),children:const[
          SizedBox(height:70),Icon(Icons.event_busy_rounded,size:64,color:AppTheme.accent),
          SizedBox(height:14),Center(child:Text('فعلاً رویداد فعالی وجود ندارد',style:TextStyle(fontWeight:FontWeight.w900))),
        ])
        :ListView(physics:const AlwaysScrollableScrollPhysics(),padding:const EdgeInsets.all(16),children:[
          Container(padding:const EdgeInsets.all(17),margin:const EdgeInsets.only(bottom:16),
            decoration:BoxDecoration(borderRadius:BorderRadius.circular(22),
              gradient:const LinearGradient(colors:[Color(0xFF5B4698),Color(0xFF292744)])),
            child:const Row(children:[
              Icon(Icons.emoji_events_rounded,color:Color(0xFFFFD166),size:34),SizedBox(width:12),
              Expanded(child:Text('چالش‌های محدود؛ رقابت فشرده؛ جایزه‌های ارزشمند',
                style:TextStyle(fontSize:14,fontWeight:FontWeight.w900,height:1.5))),
            ])),
          for(final e in _events) _eventCard(e),
        ])),
  );
}
