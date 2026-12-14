// ignore: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../data/cafe_bazaar_billing_service.dart';
import 'game_item_shop_screen.dart';
import 'legendary_vault_icon.dart';

class StoreScreen extends StatefulWidget {
  const StoreScreen({super.key});
  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  late Future<List<Map<String, dynamic>>> _products;
  String _filter = 'همه';
  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _products = _loadProducts();
  }

  Future<List<Map<String, dynamic>>> _loadProducts() async {
    final rows = await _client.from('store_products').select(
      'id, sku, title_fa, description_fa, product_type, price_amount, price_currency, reward_coins, reward_gems, discount_percent, tax_percent'
    ).eq('is_active', true).order('price_amount');
    return List<Map<String, dynamic>>.from(rows);
  }

  String _digits(Object? value) {
    const en='0123456789', fa='۰۱۲۳۴۵۶۷۸۹';
    return (value ?? 0).toString().split('').map((c) {
      final i=en.indexOf(c); return i<0?c:fa[i];
    }).join();
  }

  Map<String, int> _priceBreakdown(Map<String, dynamic> p) {
    final base = (p['price_amount'] as num?)?.toInt() ?? 0;
    final discountPercent = (p['discount_percent'] as num?)?.toDouble() ?? 0;
    final taxPercent = (p['tax_percent'] as num?)?.toDouble() ?? 10;
    final discount = (base * discountPercent / 100).round();
    final subtotal = base - discount;
    final tax = (subtotal * taxPercent / 100).round();
    return {
      'base': base,
      'discount': discount,
      'subtotal': subtotal,
      'tax': tax,
      'total': subtotal + tax,
    };
  }

  String _formatMoney(int rial) {
    final amount = (rial / 10).round().toString();
    final grouped = StringBuffer();
    for (var i = 0; i < amount.length; i++) {
      if (i > 0 && (amount.length - i) % 3 == 0) grouped.write('،');
      grouped.write(amount[i]);
    }
    return '${_digits(grouped)} تومان';
  }

  String _money(Map<String,dynamic> p) =>
      _formatMoney(_priceBreakdown(p)['total']!);

  IconData _icon(String type) {
    if(type.contains('gem') || type.contains('diamond')) return Icons.diamond_rounded;
    if(type.contains('coin')) return Icons.monetization_on_rounded;
    if(type.contains('vip') || type.contains('pass')) return Icons.workspace_premium_rounded;
    return Icons.card_giftcard_rounded;
  }

  List<Map<String,dynamic>> _filtered(List<Map<String,dynamic>> rows) {
    if(_filter=='همه') return rows;
    if(_filter=='سکه') return rows.where((p)=>p['reward_coins']!=null && (p['reward_coins'] as num)>0).toList();
    if(_filter=='الماس') return rows.where((p)=>(p['reward_gems'] as num? ?? 0)>0).toList();
    return rows.where((p)=>!['coin','gem','diamond'].any((k)=>(p['product_type']??'').toString().contains(k))).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('فروشگاه بازی')),
      body: FutureBuilder<List<Map<String,dynamic>>>(
        future: _products,
        builder:(context,snapshot) {
          if(snapshot.connectionState==ConnectionState.waiting) return const Center(child:CircularProgressIndicator());
          if(snapshot.hasError) return _StoreState(icon:Icons.cloud_off_rounded,title:'دریافت فروشگاه انجام نشد',subtitle:'اتصال را بررسی کن و دوباره تلاش کن.',action:'تلاش دوباره',onTap:()=>setState(()=>_products=_loadProducts()));
          final all=snapshot.data??[];
          final products=_filtered(all);
          return RefreshIndicator(
            onRefresh:() async { setState(()=>_products=_loadProducts()); await _products; },
            child:ListView(
              physics:const AlwaysScrollableScrollPhysics(),
              padding:const EdgeInsets.fromLTRB(18,12,18,30),
              children:[
                Container(
                  padding:const EdgeInsets.all(20),
                  decoration:BoxDecoration(
                    gradient:const LinearGradient(begin:Alignment.topRight,end:Alignment.bottomLeft,colors:[Color(0xFF42378D),AppTheme.surface]),
                    borderRadius:BorderRadius.circular(24),
                    border:Border.all(color:AppTheme.primary.withValues(alpha:.5)),
                  ),
                  child:Row(children:[
                    const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                      Text('قدرت بیشتری برای رقابت',style:TextStyle(fontSize:19,fontWeight:FontWeight.w800)),
                      SizedBox(height:7),
                      Text('بسته‌های سکه و الماس و آیتم‌های ویژه بازی را ببین.',style:TextStyle(color:AppTheme.textMuted,height:1.7,fontSize:12)),
                    ])),
                    const SizedBox(width:12),
                    const Icon(Icons.shopping_bag_rounded,size:48,color:AppTheme.accent),
                  ]),
                ),
                const SizedBox(height:12),
                Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
                      colors: [Color(0xFF3B286F), Color(0xFF1B2038)]),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFFFC857).withValues(alpha: .42)),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 5),
                    leading: const LegendaryVaultIcon(size: 44),
                    title: const Text('خزانه ظاهرهای افسانه‌ای', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                    subtitle: const Text('قاب‌های لوکس، جلوه‌های چت و ورودهای ویژه', style: TextStyle(color: AppTheme.textMuted, fontSize: 10)),
                    trailing: const Icon(Icons.chevron_left_rounded, color: Color(0xFFFFC857)),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const GameItemShopScreen(),
                    )),
                  ),
                ),
                const SizedBox(height:18),
                Wrap(spacing:8,children:[
                  for(final f in ['همه','سکه','الماس','ویژه'])
                    ChoiceChip(label:Text(f),selected:_filter==f,onSelected:(_)=>setState(()=>_filter=f)),
                ]),
                const SizedBox(height:16),
                if(all.isEmpty)
                  const _StoreState(icon:Icons.inventory_2_outlined,title:'فروشگاه در حال آماده‌سازی است',subtitle:'به‌محض فعال‌شدن بسته‌ها، محصولات اینجا نمایش داده می‌شوند.')
                else if(products.isEmpty)
                  const _StoreState(icon:Icons.filter_alt_off_rounded,title:'محصولی در این دسته نیست',subtitle:'دسته دیگری را انتخاب کن.')
                else
                  AnimatedSwitcher(
                    duration:const Duration(milliseconds:260),
                    child:GridView.builder(
                      key:ValueKey(_filter),
                      shrinkWrap:true,
                      physics:const NeverScrollableScrollPhysics(),
                      itemCount:products.length,
                      gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:2,crossAxisSpacing:12,mainAxisSpacing:12,childAspectRatio:.82),
                      itemBuilder:(context,index){
                        final p=products[index];
                        final type=(p['product_type']??'').toString();
                        final coins=(p['reward_coins'] as num? ?? 0).toInt();
                        final gems=(p['reward_gems'] as num? ?? 0).toInt();
                        return _ProductCard(
                          title:(p['title_fa']??'محصول').toString(),
                          description:(p['description_fa']??'').toString(),
                          price:_money(p),
                          icon:_icon(type),
                          reward: [if(coins>0) '${_digits(coins)} سکه',if(gems>0) '${_digits(gems)} الماس'].join('  •  '),
                          discountLabel: ((p['discount_percent'] as num?)?.toDouble() ?? 0) > 0 ? '${_digits(p['discount_percent'])}٪ تخفیف ویژه' : '',
                          onTap:()=>context.push('/store/product/${p['id']}'),
                        );
                      },
                    ),
                  ),
                const SizedBox(height:20),
                const Text('پرداخت و تحویل',style:TextStyle(fontWeight:FontWeight.bold,fontSize:15)),
                const SizedBox(height:6),
                const Text('موجودی و محصولات فقط پس از تأیید پرداخت از سمت سرور تغییر می‌کنند. پرداخت از طریق کافه‌بازار انجام می‌شود و اعتبار فقط پس از تأیید رسید در سرور به کیف پول اضافه خواهد شد.',style:TextStyle(color:AppTheme.textMuted,height:1.8,fontSize:12)),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.title,required this.description,required this.price,required this.icon,required this.reward,required this.discountLabel,required this.onTap});
  final String title,description,price,reward,discountLabel;
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context)=>Material(
    color: Colors.transparent,
    borderRadius: BorderRadius.circular(22),
    child: InkWell(
      onTap:onTap,borderRadius:BorderRadius.circular(22),
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(begin: Alignment.topRight,end: Alignment.bottomLeft,
            colors:[Color(0xFF252A50),AppTheme.surface,Color(0xFF141B2E)]),
          border: Border.all(color:AppTheme.primary.withValues(alpha:.28)),
          boxShadow:[BoxShadow(color:AppTheme.primary.withValues(alpha:.07),blurRadius:18,offset:const Offset(0,7))],
        ),
        child: Padding(
          padding:const EdgeInsets.all(14),
          child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Row(children:[
              Hero(tag:'store-product-icon-$title',child:Container(width:50,height:50,
                decoration:BoxDecoration(
                  gradient:LinearGradient(colors:[AppTheme.primary.withValues(alpha:.28),AppTheme.accent.withValues(alpha:.10)]),
                  borderRadius:BorderRadius.circular(16),border:Border.all(color:AppTheme.accent.withValues(alpha:.24))),
                child:Icon(icon,color:AppTheme.accent,size:28))),
              const Spacer(),
              if(discountLabel.isNotEmpty) Container(padding:const EdgeInsets.symmetric(horizontal:7,vertical:4),decoration:BoxDecoration(color:const Color(0xFFFFC857).withValues(alpha:.14),borderRadius:BorderRadius.circular(9),border:Border.all(color:const Color(0xFFFFC857).withValues(alpha:.35))),child:Text(discountLabel,style:const TextStyle(color:Color(0xFFFFC857),fontSize:9,fontWeight:FontWeight.w900))),
              const Spacer(),
              const Icon(Icons.arrow_outward_rounded,color:AppTheme.textMuted,size:17),
            ]),
            const Spacer(),
            Text(title,maxLines:2,overflow:TextOverflow.ellipsis,
              style:const TextStyle(fontWeight:FontWeight.w900,fontSize:14)),
            if(reward.isNotEmpty)...[
              const SizedBox(height:6),
              Text(reward,maxLines:1,overflow:TextOverflow.ellipsis,
                style:const TextStyle(color:AppTheme.accent,fontSize:10,fontWeight:FontWeight.w800)),
            ],
            if(description.isNotEmpty)...[
              const SizedBox(height:4),
              Text(description,maxLines:2,overflow:TextOverflow.ellipsis,
                style:const TextStyle(color:AppTheme.textMuted,fontSize:10,height:1.4)),
            ],
            const Spacer(),
            Container(
              width:double.infinity,
              padding:const EdgeInsets.symmetric(horizontal:10,vertical:9),
              decoration:BoxDecoration(color:AppTheme.accent.withValues(alpha:.10),borderRadius:BorderRadius.circular(12),
                border:Border.all(color:AppTheme.accent.withValues(alpha:.18))),
              child:Row(children:[
                const Icon(Icons.payments_rounded,color:AppTheme.accent,size:16),
                const SizedBox(width:6),
                Expanded(child:Text(price,style:const TextStyle(color:AppTheme.accent,fontWeight:FontWeight.w900,fontSize:12))),
              ]),
            ),
          ]),
        ),
      ),
    ),
  );
}

class StoreProductScreen extends StatefulWidget {
  const StoreProductScreen({super.key,required this.productId});
  final String productId;
  @override
  State<StoreProductScreen> createState()=>_StoreProductScreenState();
}

class _StoreProductScreenState extends State<StoreProductScreen>{
  late Future<Map<String,dynamic>?> _product;
  SupabaseClient get _client=>Supabase.instance.client;
  bool _buying = false;
  bool _billingReady = false;
  String? _billingMessage;
  String _billingStatus = 'در انتظار بررسی اتصال کافه‌بازار';
  String? _bazaarPrice;

  @override
  void initState(){super.initState();_product=_load();_prepareBilling();}
  Future<Map<String,dynamic>?> _load() async=>await _client.from('store_products').select('id,sku,title_fa,description_fa,product_type,price_amount,price_currency,reward_coins,reward_gems,discount_percent,tax_percent').eq('id',widget.productId).eq('is_active',true).maybeSingle();

  Future<void> _prepareBilling() async {
    if (mounted) {
      setState(() {
        _billingReady = false;
        _billingMessage = null;
        _billingStatus = 'در حال اتصال به کافه‌بازار...';
      });
    }
    try {
      final product = await _product;
      if (product == null) {
        throw StateError('اطلاعات محصول در فروشگاه پیدا نشد.');
      }
      final sku = (product['sku'] ?? '').toString().trim();
      if (sku.isEmpty) throw StateError('شناسه محصول (SKU) خالی است.');

      final billing = CafeBazaarBillingService.instance;
      await billing.connect();
      if (mounted) setState(() => _billingStatus = 'اتصال برقرار شد؛ در حال دریافت اطلاعات محصول...');

      // Product availability must not depend on restoring previous purchases.
      final details = await billing.getSkuDetails([sku]);
      final match = details.where((item) => item.sku == sku).toList();
      if (match.isEmpty) {
        throw StateError('کافه‌بازار به شناسه «$sku» اطلاعاتی برنگرداند. وضعیت محصول و شناسه آن را در پیشخان بررسی کن.');
      }
      if (!mounted) return;
      setState(() {
        _bazaarPrice = match.first.price;
        _billingReady = true;
        _billingMessage = null;
        _billingStatus = 'محصول از کافه‌بازار دریافت شد و آماده خرید است.';
      });

      // Recovery is best-effort and must never block the current product purchase.
      unawaited(() async {
        try {
          await billing.recoverPendingPurchases();
        } catch (error) {
          if (mounted) {
            setState(() => _billingStatus = 'محصول آماده خرید است؛ بازیابی خریدهای قبلی ناموفق بود: ${error.toString().replaceFirst('Bad state: ', '')}');
          }
        }
      }());
    } catch (error) {
      if (mounted) {
        setState(() {
          _billingReady = false;
          _billingMessage = error.toString().replaceFirst('Bad state: ', '');
          _billingStatus = 'آماده‌سازی پرداخت ناموفق بود.';
        });
      }
    }
  }

  Future<void> _buy(Map<String, dynamic> product) async {
    if (_buying || !_billingReady) return;
    setState(() => _buying = true);
    try {
      final result = await CafeBazaarBillingService.instance.purchaseAndVerify(
        product['sku'].toString(),
      );
      if (!mounted) return;
      final rewards = <String>[
        if ((result['coins'] as num? ?? 0) > 0) '${_digits(result['coins'])} سکه',
        if ((result['gems'] as num? ?? 0) > 0) '${_digits(result['gems'])} الماس',
      ].join(' و ');
      final consumed = result['consumed'] == true;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(consumed
            ? 'خرید تأیید شد و $rewards به کیف پول اضافه شد.'
            : 'خرید تأیید و $rewards اضافه شد. تکمیل مصرف خرید در بازار در تلاش بعدی انجام می‌شود.'),
        duration: const Duration(seconds: 5),
      ));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('خرید تکمیل نشد: ${error.toString().replaceFirst('Bad state: ', '')}'),
        duration: const Duration(seconds: 5),
      ));
    } finally {
      if (mounted) setState(() => _buying = false);
    }
  }

  @override
  void dispose() {
    CafeBazaarBillingService.instance.disconnect();
    super.dispose();
  }
  String _digits(Object? v){const en='0123456789',fa='۰۱۲۳۴۵۶۷۸۹';return (v??0).toString().split('').map((c){final i=en.indexOf(c);return i<0?c:fa[i];}).join();}
  Map<String,int> _priceBreakdown(Map<String,dynamic> p){
    final base=(p['price_amount'] as num?)?.toInt()??0;
    final discountPercent=(p['discount_percent'] as num?)?.toDouble()??0;
    final taxPercent=(p['tax_percent'] as num?)?.toDouble()??10;
    final discount=(base*discountPercent/100).round();
    final subtotal=base-discount;
    final tax=(subtotal*taxPercent/100).round();
    return {'base':base,'discount':discount,'subtotal':subtotal,'tax':tax,'total':subtotal+tax};
  }
  String _formatMoney(int rial) {
    final amount = (rial / 10).round().toString();
    final grouped = StringBuffer();
    for (var i = 0; i < amount.length; i++) {
      if (i > 0 && (amount.length - i) % 3 == 0) grouped.write('،');
      grouped.write(amount[i]);
    }
    return '${_digits(grouped)} تومان';
  }
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('جزئیات محصول')),
    body:FutureBuilder<Map<String,dynamic>?>(
      future:_product,
      builder:(context,s){
        if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
        final p=s.data;
        if(s.hasError||p==null)return const Center(child:Padding(padding:EdgeInsets.all(28),child:Text('این محصول در دسترس نیست یا غیرفعال شده است.',textAlign:TextAlign.center)));
        final coins=(p['reward_coins'] as num? ?? 0).toInt(),gems=(p['reward_gems'] as num? ?? 0).toInt();
        final breakdown=_priceBreakdown(p);
        final price=_formatMoney(breakdown['total']!);
        final type=(p['product_type']??'').toString();
        final icon=type.contains('gem')||type.contains('diamond')?Icons.diamond_rounded:type.contains('coin')?Icons.monetization_on_rounded:Icons.card_giftcard_rounded;
        return ListView(padding:const EdgeInsets.all(20),children:[
          Hero(tag:'store-product-icon-${p['title_fa']}',child:Container(height:190,decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFF393078),AppTheme.surface]),borderRadius:BorderRadius.circular(26),border:Border.all(color:AppTheme.primary.withValues(alpha:.4))),child:Icon(icon,size:82,color:AppTheme.accent))),
          const SizedBox(height:22),
          Text(p['title_fa'].toString(),style:Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w800)),
          const SizedBox(height:10),
          Text((p['description_fa']??'').toString().isEmpty?'جزئیات این محصول در توضیحات تکمیلی ارائه می‌شود.':p['description_fa'].toString(),style:const TextStyle(color:AppTheme.textMuted,height:1.9)),
          const SizedBox(height:22),
          Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(children:[
            if(coins>0)_RewardLine(icon:Icons.monetization_on_rounded,label:'سکه قابل دریافت',value:_digits(coins)),
            if(gems>0)_RewardLine(icon:Icons.diamond_rounded,label:'الماس قابل دریافت',value:_digits(gems)),
            _RewardLine(icon:Icons.payments_outlined,label:'قیمت پایه',value:_formatMoney(breakdown['base']!)),
            if(breakdown['discount']!>0)_RewardLine(icon:Icons.local_offer_outlined,label:'تخفیف بسته',value:'−${_formatMoney(breakdown['discount']!)}'),
            if(breakdown['discount']!>0)_RewardLine(icon:Icons.receipt_long_outlined,label:'مبلغ پس از تخفیف',value:_formatMoney(breakdown['subtotal']!)),
            _RewardLine(icon:Icons.percent_rounded,label:'مالیات و ارزش افزوده (${_digits(p['tax_percent']??10)}٪)',value:_formatMoney(breakdown['tax']!)),
            _RewardLine(icon:Icons.account_balance_wallet_outlined,label:'قیمت نهایی در فروشگاه',value:_bazaarPrice ?? price),
          ]))),
          const SizedBox(height:18),
          FilledButton.icon(
            onPressed: _billingReady && !_buying ? () => _buy(p) : null,
            icon: _buying
                ? const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2))
                : const Icon(Icons.shopping_bag_rounded),
            label: Text(_buying ? 'در حال تأیید و ثبت خرید...' : 'خرید با کافه‌بازار'),
            style: FilledButton.styleFrom(minimumSize:const Size.fromHeight(54)),
          ),
          const SizedBox(height:10),
          Text(_billingStatus,textAlign:TextAlign.center,style:TextStyle(color:_billingReady?AppTheme.accent:AppTheme.textMuted,fontSize:11,height:1.8)),
          if (_billingMessage != null) ...[
            const SizedBox(height:6),
            Text(_billingMessage!,textAlign:TextAlign.center,style:const TextStyle(color:Colors.orangeAccent,fontSize:11,height:1.8)),
            const SizedBox(height:6),
            TextButton.icon(onPressed:_buying?null:_prepareBilling,icon:const Icon(Icons.refresh_rounded,size:17),label:const Text('تلاش دوباره برای اتصال و دریافت محصول')),
          ],
          const SizedBox(height:10),
          const Text('رسید خرید با امضای کافه‌بازار در سرور بررسی می‌شود و اعتبار به‌صورت امن و بدون امکان ثبت تکراری به کیف پول اضافه خواهد شد.',textAlign:TextAlign.center,style:TextStyle(color:AppTheme.textMuted,fontSize:11,height:1.8)),
        ]);
      },
    ),
  );
}

class _RewardLine extends StatelessWidget{
  const _RewardLine({required this.icon,required this.label,required this.value});
  final IconData icon;final String label,value;
  @override Widget build(BuildContext context)=>Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Row(children:[Icon(icon,color:AppTheme.accent,size:20),const SizedBox(width:10),Expanded(child:Text(label)),Text(value,style:const TextStyle(fontWeight:FontWeight.bold))]));
}

class _StoreState extends StatelessWidget{
  const _StoreState({required this.icon,required this.title,required this.subtitle,this.action,this.onTap});
  final IconData icon;final String title,subtitle;final String? action;final VoidCallback? onTap;
  @override Widget build(BuildContext context)=>Padding(padding:const EdgeInsets.symmetric(vertical:36,horizontal:16),child:Column(children:[Icon(icon,size:48,color:AppTheme.textMuted),const SizedBox(height:14),Text(title,style:const TextStyle(fontWeight:FontWeight.bold,fontSize:16)),const SizedBox(height:8),Text(subtitle,textAlign:TextAlign.center,style:const TextStyle(color:AppTheme.textMuted,height:1.7,fontSize:12)),if(action!=null)...[const SizedBox(height:12),TextButton(onPressed:onTap,child:Text(action!))]]));
}
