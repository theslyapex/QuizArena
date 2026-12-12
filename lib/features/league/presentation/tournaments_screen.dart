import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';

class TournamentsScreen extends StatefulWidget {
 const TournamentsScreen({super.key});
 @override State<TournamentsScreen> createState()=>_TournamentsScreenState();
}
class _TournamentsScreenState extends State<TournamentsScreen>{
 final db=Supabase.instance.client;
 List<Map<String,dynamic>> items=[];
 bool loading=true;
 final Set<String> busy={};
 @override void initState(){super.initState();load();}
 String fa(Object? v){const a='0123456789',b='۰۱۲۳۴۵۶۷۸۹';return (v?.toString()??'۰').split('').map((c){final i=a.indexOf(c);return i<0?c:b[i];}).join();}
 Future<void> load()async{
  setState(()=>loading=true);
  try{final r=await db.rpc('get_tournaments');final rows=(r as List).whereType<Map>().map((e)=>Map<String,dynamic>.from(e)).toList();if(mounted)setState(()=>items=rows);}
  catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('دریافت تورنمنت‌ها ناموفق بود.')));}
  finally{if(mounted)setState(()=>loading=false);}
 }
 Future<void> join(Map<String,dynamic> t)async{
  final id=t['id'].toString();if(busy.contains(id))return;setState(()=>busy.add(id));
  try{await db.rpc('join_tournament',params:{'p_tournament_id':id});if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('ثبت‌نام انجام شد.')));await load();}
  catch(e){if(mounted){final message=e.toString().toLowerCase().contains('insufficient coins')?'برای ورود به این تورنمنت حداقل ۵۰۰ سکه لازم داری.':'ثبت‌نام ممکن نشد؛ ظرفیت و وضعیت را بررسی کن.';ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(message)));}}
  finally{if(mounted)setState(()=>busy.remove(id));}
 }
 String roundName(int n,int cap){final last=cap==8?3:cap==16?4:5;final left=last-n;if(left==0)return 'فینال';if(left==1)return 'نیمه‌نهایی';if(left==2)return 'یک‌چهارم نهایی';return 'مرحله '+fa(n);}
 Widget bracket(Map<String,dynamic> t){
  final raw=t['bracket'];if(raw is! List||raw.isEmpty)return const SizedBox.shrink();
  final cap=(t['capacity'] as num?)?.toInt()??8;
  final rounds=<int,List<Map<String,dynamic>>>{};
  for(final x in raw){if(x is Map){final m=Map<String,dynamic>.from(x);final n=(m['round'] as num?)?.toInt()??1;(rounds[n]??=[]).add(m);}}
  return Container(margin:const EdgeInsets.only(top:15),padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:Colors.black.withValues(alpha:.14),borderRadius:BorderRadius.circular(16)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
   const Text('جدول حذفی',style:TextStyle(fontWeight:FontWeight.w900,color:AppTheme.accent)),
   for(final e in rounds.entries)...[
    Padding(padding:const EdgeInsets.only(top:12,bottom:7),child:Text(roundName(e.key,cap),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:11))),
    for(final m in e.value)matchTile(m),
   ]
  ]));
 }
 Widget matchTile(Map<String,dynamic> m){
  final me=db.auth.currentUser?.id;final one=m['player_one_id']?.toString();final two=m['player_two_id']?.toString();final match=m['match_id']?.toString();final done=m['status']=='completed';final mine=me!=null&&(me==one||me==two);
  final winner=m['winner_user_id']?.toString();
  Widget name(String label,String? id)=>Expanded(child:Container(padding:const EdgeInsets.all(9),decoration:BoxDecoration(color:winner==id&&id!=null?const Color(0x3324B47E):Colors.white.withValues(alpha:.05),borderRadius:BorderRadius.circular(10)),child:Text(label,textAlign:TextAlign.center,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:10,fontWeight:winner==id?FontWeight.w900:FontWeight.w500))));
  return Container(margin:const EdgeInsets.only(bottom:7),padding:const EdgeInsets.all(9),decoration:BoxDecoration(color:Colors.white.withValues(alpha:.035),borderRadius:BorderRadius.circular(13)),child:Column(children:[
   Row(children:[Text('بازی '+fa(m['match_number']),style:const TextStyle(fontSize:9,color:AppTheme.textMuted)),const Spacer(),Text(done?'پایان‌یافته':'در انتظار مسابقه',style:const TextStyle(fontSize:9,color:AppTheme.accent))]),
   const SizedBox(height:8),Row(children:[name(m['player_one_name']?.toString()??'بازیکن اول',one),const Padding(padding:EdgeInsets.symmetric(horizontal:6),child:Text('VS',style:TextStyle(fontSize:9))),name(m['player_two_name']?.toString()??'بازیکن دوم',two)]),
   if(mine&&match!=null&&!done)Padding(padding:const EdgeInsets.only(top:8),child:SizedBox(width:double.infinity,height:34,child:OutlinedButton(onPressed:()=>context.push('/match/'+match),child:const Text('ورود به مسابقه',style:TextStyle(fontSize:10)))))
  ]));
 }
 Widget card(Map<String,dynamic> t){
  final id=t['id'].toString();final cap=(t['capacity'] as num?)?.toInt()??8;final count=(t['participant_count'] as num?)?.toInt()??0;final status=t['status']?.toString()??'';final joined=t['joined']==true;final fee=(t['entry_fee_coins'] as num?)?.toInt()??500;final progress=(count/cap).clamp(0.0,1.0);
  return Container(margin:const EdgeInsets.only(bottom:16),padding:const EdgeInsets.all(16),decoration:BoxDecoration(borderRadius:BorderRadius.circular(22),gradient:const LinearGradient(begin:Alignment.topRight,end:Alignment.bottomLeft,colors:[Color(0xFF49366F),Color(0xFF24243F),Color(0xFF191E31)]),border:Border.all(color:AppTheme.accent.withValues(alpha:.25))),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
   Row(children:[const Icon(Icons.emoji_events_rounded,color:Color(0xFFFFD166),size:30),const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(t['title_fa']?.toString()??'تورنمنت آرنا',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:15)),Text(status=='registration'?'ثبت‌نام آزاد':status=='in_progress'?'در حال برگزاری':'پایان‌یافته',style:const TextStyle(color:AppTheme.accent,fontSize:10))])),Text(fa(cap)+' نفر',style:const TextStyle(color:AppTheme.textMuted,fontSize:10))]),
   const SizedBox(height:10),Text(t['description_fa']?.toString()??'',style:const TextStyle(color:AppTheme.textMuted,fontSize:11,height:1.5)),
   const SizedBox(height:11),Container(width:double.infinity,padding:const EdgeInsets.symmetric(horizontal:11,vertical:9),decoration:BoxDecoration(color:const Color(0xFFFFD166).withValues(alpha:.10),borderRadius:BorderRadius.circular(12),border:Border.all(color:const Color(0xFFFFD166).withValues(alpha:.22))),child:Row(children:[const Icon(Icons.confirmation_number_rounded,color:Color(0xFFFFD166),size:17),const SizedBox(width:7),const Expanded(child:Text('هزینه ورود به تورنمنت',style:TextStyle(color:AppTheme.textMuted,fontSize:10))),Text(fa(fee)+' سکه',style:const TextStyle(color:Color(0xFFFFD166),fontWeight:FontWeight.w900,fontSize:12))])),
   const SizedBox(height:13),Row(children:[
    prize(fa(t['prize_coins'])+' سکه','قهرمان',Icons.monetization_on, const Color(0xFFFFD166)),
    const SizedBox(width:7),prize(fa(t['prize_gems'])+' الماس','قهرمان',Icons.diamond,const Color(0xFF79C8FF)),
    const SizedBox(width:7),prize(fa(t['finalist_coins'])+' سکه','نایب‌قهرمان',Icons.military_tech,const Color(0xFFC9A7FF)),
   ]),
   const SizedBox(height:13),Row(children:[const Text('ظرفیت ثبت‌نام',style:TextStyle(color:AppTheme.textMuted,fontSize:10)),const Spacer(),Text(fa(count)+' از '+fa(cap),style:const TextStyle(color:AppTheme.accent,fontSize:10))]),
   const SizedBox(height:6),ClipRRect(borderRadius:BorderRadius.circular(20),child:LinearProgressIndicator(value:progress,minHeight:7,backgroundColor:Colors.white12,color:AppTheme.accent)),
   if(status=='registration'&&!joined)Padding(padding:const EdgeInsets.only(top:12),child:SizedBox(width:double.infinity,child:FilledButton(onPressed:busy.contains(id)?null:()=>join(t),child:busy.contains(id)?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):Text('ورود به تورنمنت، '+fa(fee)+' سکه')))),
   if(joined&&status=='registration')const Padding(padding:EdgeInsets.only(top:10),child:Text('ثبت‌نام انجام شده؛ منتظر تکمیل ظرفیت باش.',style:TextStyle(color:Color(0xFF64D7A2),fontSize:10))),
   if(status=='in_progress')const Padding(padding:EdgeInsets.only(top:10),child:Text('برای مسابقه‌های خودت از جدول پایین وارد بازی شو.',style:TextStyle(color:AppTheme.textMuted,fontSize:10))),
   bracket(t)
  ]));
 }
 Widget prize(String value,String label,IconData icon,Color color)=>Expanded(child:Container(padding:const EdgeInsets.symmetric(vertical:9,horizontal:3),decoration:BoxDecoration(color:Colors.white.withValues(alpha:.05),borderRadius:BorderRadius.circular(12)),child:Column(children:[Icon(icon,color:color,size:17),const SizedBox(height:4),Text(value,style:TextStyle(color:color,fontSize:11,fontWeight:FontWeight.w900)),Text(label,style:const TextStyle(color:AppTheme.textMuted,fontSize:9))])));
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('تورنمنت‌های حذفی آرنا'),actions:[IconButton(onPressed:loading?null:load,icon:const Icon(Icons.refresh_rounded))]),body:loading?const Center(child:CircularProgressIndicator()):RefreshIndicator(onRefresh:load,child:ListView(physics:const AlwaysScrollableScrollPhysics(),padding:const EdgeInsets.all(16),children:[
  Container(margin:const EdgeInsets.only(bottom:16),padding:const EdgeInsets.all(16),decoration:BoxDecoration(borderRadius:BorderRadius.circular(20),gradient:const LinearGradient(colors:[Color(0xFF5B4698),Color(0xFF292744)])),child:const Row(children:[Icon(Icons.account_tree_rounded,color:Color(0xFFFFD166),size:32),SizedBox(width:10),Expanded(child:Text('ثبت‌نام کن، قرعه‌کشی شو و با پیروزی در هر مرحله به فینال برس.',style:TextStyle(fontWeight:FontWeight.w900,fontSize:13,height:1.5)))])),
  if(items.isEmpty)const Padding(padding:EdgeInsets.all(30),child:Center(child:Text('فعلاً تورنمنتی وجود ندارد.'))),
  for(final t in items)card(t)
 ])));
}
