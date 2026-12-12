import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';

class ProgressionScreen extends StatefulWidget {
  const ProgressionScreen({super.key});
  @override
  State<ProgressionScreen> createState() => _ProgressionScreenState();
}

class _ProgressionScreenState extends State<ProgressionScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  String _digits(Object? value) {
    const latin='0123456789', persian='۰۱۲۳۴۵۶۷۸۹';
    return (value?.toString() ?? '۰').split('').map((char) {
      final i=latin.indexOf(char); return i<0 ? char : persian[i];
    }).join();
  }

  Future<void> _load() async {
    setState(() => _loading=true);
    try {
      final result=await Supabase.instance.client.rpc('get_progression_overview');
      if (!mounted) return;
      setState(() { _data=Map<String,dynamic>.from(result as Map); _loading=false; });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading=false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('دریافت اطلاعات پیشرفت انجام نشد. دوباره تلاش کن.')));
    }
  }

  String _reason(String? reason) {
    switch(reason) {
      case 'match_completed': return 'تکمیل مسابقه';
      case 'mission_completed': return 'تکمیل مأموریت';
      case 'async_challenge_completed': return 'چالش دوستانه';
      default: return 'کسب XP';
    }
  }

  @override
  Widget build(BuildContext context) {
    final d=_data ?? const <String,dynamic>{};
    final level=(d['level'] as num?)?.toInt() ?? 1;
    final total=(d['total_xp'] as num?)?.toInt() ?? 0;
    final into=(d['xp_into_level'] as num?)?.toInt() ?? 0;
    final needed=(d['xp_needed'] as num?)?.toInt() ?? 100;
    final remaining=(d['xp_remaining'] as num?)?.toInt() ?? needed;
    final progress=(d['progress'] as num?)?.toDouble() ?? 0;
    final history=(d['history'] as List?)?.whereType<Map>().toList() ?? [];
    final milestones=(d['milestones'] as List?)?.whereType<Map>().toList() ?? [];

    return Scaffold(
      appBar: AppBar(title: const Text('سطح و پیشرفت بازیکن'), actions: [
        IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded)),
      ]),
      body: SafeArea(child: _loading && _data==null
        ? const Center(child:CircularProgressIndicator())
        : RefreshIndicator(
          onRefresh:_load,
          child:ListView(
            physics:const AlwaysScrollableScrollPhysics(),
            padding:const EdgeInsets.fromLTRB(18,12,18,28),
            children:[
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
                    colors: [Color(0xFF5941A0), Color(0xFF29264F), Color(0xFF171E35)]),
                  border: Border.all(color: AppTheme.accent.withValues(alpha: .42)),
                  boxShadow: [BoxShadow(color: AppTheme.primary.withValues(alpha: .16), blurRadius: 25, offset: const Offset(0, 9))],
                ),
                child: Stack(children: [
                  Positioned(left: -12, top: -10, child: Icon(Icons.military_tech_rounded,
                    size: 150, color: Colors.white.withValues(alpha: .045))),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Container(width: 62, height: 62, decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [AppTheme.accent.withValues(alpha: .28), AppTheme.accent.withValues(alpha: .08)]),
                        borderRadius: BorderRadius.circular(19), border: Border.all(color: AppTheme.accent.withValues(alpha: .5))),
                        child: const Icon(Icons.military_tech_rounded, color: AppTheme.accent, size: 38)),
                      const SizedBox(width: 13),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('سطح فعلی بازیکن', style: TextStyle(color: Color(0xFFD4CFF0), fontSize: 11)),
                        const SizedBox(height: 2),
                        Text(_digits(level), style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w900, color: Colors.white)),
                      ])),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        const Text('مجموع تجربه', style: TextStyle(color: Color(0xFFD4CFF0), fontSize: 10)),
                        Text(_digits(total) + ' XP', style: const TextStyle(color: Color(0xFFFFD27A), fontSize: 18, fontWeight: FontWeight.w900)),
                      ]),
                    ]),
                    const SizedBox(height: 23),
                    Row(children: [
                      const Expanded(child: Text('مسیر رسیدن به سطح بعدی',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12))),
                      Text(_digits(into) + ' / ' + _digits(needed),
                        style: const TextStyle(color: Color(0xFFFFD27A), fontWeight: FontWeight.w900, fontSize: 12)),
                    ]),
                    const SizedBox(height: 10),
                    ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(
                      value: progress, minHeight: 12, backgroundColor: Colors.white12,
                      valueColor: const AlwaysStoppedAnimation(Color(0xFFFFC96B)))),
                    const SizedBox(height: 10),
                    Row(children: [
                      const Icon(Icons.bolt_rounded, color: Color(0xFFFFC96B), size: 17),
                      const SizedBox(width: 5),
                      Expanded(child: Text('برای ارتقا، ' + _digits(remaining) + ' XP دیگر کسب کن.',
                        style: const TextStyle(color: Color(0xFFE0DCF3), fontSize: 11))),
                      Text(_digits((progress * 100).round()) + '٪',
                        style: const TextStyle(color: Color(0xFFFFD27A), fontWeight: FontWeight.w900, fontSize: 13)),
                    ]),
                  ]),
                ]),
              ),
              const SizedBox(height:24),
                  Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
                    const Text('پیشرفت تا سطح بعدی',style:TextStyle(color:Colors.white,fontWeight:FontWeight.w600)),
                    Text(_digits(into)+' / '+_digits(needed)+' XP',style:const TextStyle(color:Colors.white70,fontSize:11)),
                  ]),
                  const SizedBox(height:10),
                  ClipRRect(borderRadius:BorderRadius.circular(20),child:LinearProgressIndicator(value:progress,minHeight:11,backgroundColor:Colors.white12,valueColor:const AlwaysStoppedAnimation(Color(0xFFFFC96B)))),
                  const SizedBox(height:9),
                  Text('برای رسیدن به سطح بعدی '+_digits(remaining)+' XP دیگر نیاز داری.',style:const TextStyle(color:Colors.white70,fontSize:12)),
                ]),
              ),
              const SizedBox(height:24),
              Text('روش محاسبه سطح',style:Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.bold)),
              const SizedBox(height:8),
              const Card(child:Padding(padding:EdgeInsets.all(16),child:Text('برای هر سطح، مقدار XP موردنیاز بیشتر می‌شود. سطح ۲ با ۱۰۰ XP، سطح ۳ با ۳۰۰ XP و سطح ۴ با ۶۰۰ XP آغاز می‌شود. تمام XPها به‌صورت تجمعی محاسبه می‌شوند.',style:TextStyle(color:AppTheme.textMuted,height:1.8,fontSize:12)))),
              const SizedBox(height:22),
              Text('جوایز ارتقای سطح',style:Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.bold)),
              const SizedBox(height:8),
              GridView.builder(
                shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),itemCount:milestones.length,
                gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:2,mainAxisSpacing:9,crossAxisSpacing:9,childAspectRatio:2.45),
                itemBuilder:(context,index){
                  final item=milestones[index]; final target=(item['level'] as num?)?.toInt() ?? 0;
                  final coins=(item['coins'] as num?)?.toInt() ?? 0; final reached=level>=target;
                  return Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:AppTheme.surface,borderRadius:BorderRadius.circular(15),border:Border.all(color:reached?AppTheme.accent.withValues(alpha:.55):Colors.white12)),
                    child:Row(children:[
                      Icon(reached?Icons.check_circle_rounded:Icons.lock_outline_rounded,color:reached?const Color(0xFF55C995):AppTheme.textMuted,size:21),
                      const SizedBox(width:8),
                      Expanded(child:Column(mainAxisAlignment:MainAxisAlignment.center,crossAxisAlignment:CrossAxisAlignment.start,children:[
                        Text('سطح '+_digits(target),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:12)),
                        Text(_digits(coins)+' سکه',style:const TextStyle(color:AppTheme.textMuted,fontSize:11)),
                      ])),
                    ]),
                  );
                },
              ),
              const SizedBox(height:22),
              Text('تاریخچه کسب XP',style:Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.bold)),
              const SizedBox(height:8),
              if(history.isEmpty) const Card(child:Padding(padding:EdgeInsets.all(16),child:Text('هنوز XP ثبت‌شده‌ای نداری.',style:TextStyle(color:AppTheme.textMuted))))
              else ...history.map((entry){
                final item=Map<String,dynamic>.from(entry);
                final amount=(item['amount'] as num?)?.toInt() ?? 0;
                final before=(item['level_before'] as num?)?.toInt() ?? 1;
                final after=(item['level_after'] as num?)?.toInt() ?? before;
                return Card(child:ListTile(
                  leading:const CircleAvatar(backgroundColor:Color(0x223BBD8A),child:Icon(Icons.bolt_rounded,color:Color(0xFF55C995))),
                  title:Text(_reason(item['reason']?.toString())),
                  subtitle:Text(after>before?'ارتقا از سطح '+_digits(before)+' به '+_digits(after):'ثبت در دفتر XP'),
                  trailing:Text('+'+_digits(amount),style:const TextStyle(color:Color(0xFF55C995),fontWeight:FontWeight.bold)),
                ));
              }),
            ],
          ),
        ),
      ),
    );
  }
}
