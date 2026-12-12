import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';

class GameItemShopScreen extends StatefulWidget {
  const GameItemShopScreen({super.key});
  @override
  State<GameItemShopScreen> createState() => _GameItemShopScreenState();
}

class _GameItemShopScreenState extends State<GameItemShopScreen> {
  final _client = Supabase.instance.client;
  List<Map<String, dynamic>> _items = [];
  int _coins = 0, _gems = 0;
  Map<String, dynamic> _loadout = {};
  bool _loading = true;
  final Set<String> _buying = {};

  @override
  void initState() { super.initState(); _load(); }

  String _digits(Object? value) {
    const en = '0123456789', fa = '۰۱۲۳۴۵۶۷۸۹';
    return (value ?? 0).toString().split('').map((c) {
      final i = en.indexOf(c); return i < 0 ? c : fa[i];
    }).join();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final catalogRaw = await _client.rpc('get_game_shop_catalog');
      final loadoutRaw = await _client.rpc('get_my_cosmetic_loadout');
      final walletRaw = await _client.from('wallets').select('coins,gems')
          .eq('user_id', _client.auth.currentUser!.id).single();
      final catalog = Map<String, dynamic>.from(catalogRaw as Map);
      final loadout = Map<String, dynamic>.from(loadoutRaw as Map);
      final wallet = Map<String, dynamic>.from(walletRaw as Map);
      if (!mounted) return;
      setState(() {
        _loadout = loadout;
        _items = (catalog['items'] as List? ?? const [])
          .whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        _coins = (wallet['coins'] as num?)?.toInt() ?? 0;
        _gems = (wallet['gems'] as num?)?.toInt() ?? 0;
        _loading = false;
      });
    } catch (error) {
      debugPrint('Game item shop load failed: $error');
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('دریافت فروشگاه انجام نشد. دوباره تلاش کن.')),
      );
    }
  }

  Future<void> _buy(Map<String, dynamic> item) async {
    final key = item['item_key'].toString();
    if (_buying.contains(key)) return;
    setState(() => _buying.add(key));
    try {
      final raw = await _client.rpc('purchase_game_shop_item', params: {'p_item_key': key});
      final result = Map<String, dynamic>.from(raw as Map);
      if (!mounted) return;
      final currency = result['currency'] == 'gems' ? 'الماس' : 'سکه';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(item['title_fa'].toString() + ' خریداری شد. ' +
          _digits(result['price']) + ' ' + currency + ' پرداخت شد.'),
      ));
      await _load();
    } on PostgrestException catch (error) {
      if (!mounted) return;
      final message = error.code == '22003'
        ? 'موجودی کافی نیست. ابتدا از مأموریت‌ها و پاداش‌ها ارز بیشتری جمع کن.'
        : error.code == 'P0002' ? 'این آیتم دیگر در فروشگاه موجود نیست.'
        : 'خرید انجام نشد. دوباره تلاش کن.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      debugPrint('Game item purchase failed: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ارتباط با فروشگاه برقرار نشد.')),
      );
    } finally {
      if (mounted) setState(() => _buying.remove(key));
    }
  }

  Future<void> _equip(Map<String, dynamic> item) async {
    final key = item['item_key'].toString();
    try {
      await _client.rpc('equip_game_cosmetic', params: {'p_item_key': key});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(item['title_fa'].toString() + ' فعال شد.')),
      );
      await _load();
    } on PostgrestException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(error.code == '42501' ? 'ابتدا باید این ظاهر را خریداری کنی.' : 'فعال‌سازی انجام نشد.'),
      ));
    }
  }

  List<Map<String, dynamic>> _cosmetics(String slot) => _items.where((item) {
    if (item['item_type'] != 'cosmetic') return false;
    final payload = Map<String, dynamic>.from(item['effect_payload'] as Map? ?? const {});
    return payload['slot'] == slot;
  }).toList();

  String _equipped(String slot) {
    if (slot == 'profile_frame') return _loadout['profile_frame_key']?.toString() ?? '';
    if (slot == 'chat_effect') return _loadout['chat_effect_key']?.toString() ?? '';
    return _loadout['entrance_effect_key']?.toString() ?? '';
  }

  List<Color> _cosmeticColors(String style) {
    if (style.contains('obsidian')) return const [Color(0xFF171923), Color(0xFFFFC857), Color(0xFF6D5A36)];
    if (style.contains('celestial') || style.contains('aurora')) return const [Color(0xFF38BFEA), Color(0xFF9B83FF), Color(0xFFFFD978)];
    if (style.contains('nebula') || style.contains('rift')) return const [Color(0xFF6B43B8), Color(0xFF2B8FC4), Color(0xFFE6A7FF)];
    return const [Color(0xFFFFD36B), Color(0xFF8C5AE8), Color(0xFF2C2456)];
  }

  Widget _cosmeticCard(Map<String, dynamic> item, String slot) {
    final key = item['item_key'].toString();
    final payload = Map<String, dynamic>.from(item['effect_payload'] as Map? ?? const {});
    final style = payload['style']?.toString() ?? '';
    final colors = _cosmeticColors(style);
    final owned = (item['owned_quantity'] as num?)?.toInt() ?? 0;
    final equipped = _equipped(slot) == key;
    final price = (item['price'] as num?)?.toInt() ?? 0;
    final preview = slot == 'profile_frame'
      ? Container(width: 68, height: 68, padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(shape: BoxShape.circle,
            gradient: SweepGradient(colors: [...colors, colors.first]),
            boxShadow: [BoxShadow(color: colors.first.withValues(alpha: .3), blurRadius: 16)]),
          child: Container(padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF171525)),
            child: const CircleAvatar(backgroundColor: Color(0xFF39315F),
              child: Icon(Icons.person_rounded, color: Colors.white, size: 29))))
      : Container(width: 68, height: 62,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: colors),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: Colors.white.withValues(alpha: .3)),
            boxShadow: [BoxShadow(color: colors.first.withValues(alpha: .25), blurRadius: 13)]),
          child: Icon(slot == 'chat_effect' ? Icons.chat_bubble_rounded : Icons.bolt_rounded,
            color: Colors.white, size: 30));
    return Container(
      margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
          colors: [colors.first.withValues(alpha: .15), AppTheme.surface]),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: equipped ? AppTheme.accent : colors[1].withValues(alpha: .42),
          width: equipped ? 1.8 : 1)),
      child: Row(children: [
        preview, const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (equipped) const Text('در حال استفاده', style: TextStyle(color: AppTheme.accent, fontSize: 9, fontWeight: FontWeight.w900)),
          Text(item['title_fa'].toString(), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
          const SizedBox(height: 4),
          Text(item['description_fa'].toString(), style: const TextStyle(color: AppTheme.textMuted, fontSize: 10, height: 1.5)),
          const SizedBox(height: 6),
          Row(children: [
            const Icon(Icons.diamond_rounded, color: Color(0xFF68CFF4), size: 14),
            const SizedBox(width: 4),
            Text(_digits(price) + ' الماس', style: const TextStyle(color: Color(0xFF68CFF4), fontSize: 10, fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 7),
          SizedBox(height: 32, child: owned > 0
            ? OutlinedButton(onPressed: equipped ? null : () => _equip(item),
                child: Text(equipped ? 'فعال است' : 'استفاده از ظاهر', style: const TextStyle(fontSize: 10)))
            : FilledButton(onPressed: () => _buy(item),
                style: FilledButton.styleFrom(backgroundColor: colors[1], foregroundColor: Colors.white),
                child: const Text('خرید دائمی', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900)))),
        ])),
      ]),
    );
  }

  IconData _icon(String key) {
    switch (key) {
      case 'filter_2': return Icons.filter_2_rounded;
      case 'lightbulb': return Icons.lightbulb_rounded;
      case 'skip_next': return Icons.skip_next_rounded;
      case 'menu_book': return Icons.menu_book_rounded;
      default: return Icons.shopping_bag_rounded;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('فروشگاه آیتم‌های بازی'), actions: [
      IconButton(tooltip: 'به‌روزرسانی', onPressed: _loading ? null : _load,
        icon: const Icon(Icons.refresh_rounded)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [Color(0xFF403477), AppTheme.surface]),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppTheme.primary.withValues(alpha: .5)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('کیف پول تو', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                const SizedBox(height: 13),
                Row(children: [
                  Expanded(child: _BalanceTile(icon: Icons.monetization_on_rounded,
                    label: 'سکه', value: _digits(_coins), color: const Color(0xFFFFC857))),
                  const SizedBox(width: 10),
                  Expanded(child: _BalanceTile(icon: Icons.diamond_rounded,
                    label: 'الماس', value: _digits(_gems), color: const Color(0xFF68CFF4))),
                ]),
              ]),
            ),
            const SizedBox(height: 20),
            const Text('قاب‌های پروفایل لوکس', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const Text('قاب‌های کمیاب و سلطنتی برای نمایش در پروفایل عمومی.', style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
            const SizedBox(height: 10),
            ..._cosmetics('profile_frame').map((item) => _cosmeticCard(item, 'profile_frame')),
            const SizedBox(height: 18),
            const Text('جلوه‌های اختصاصی چت', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const Text('حباب پیام‌های تو با ظاهر اختصاصی و درخشش ویژه.', style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
            const SizedBox(height: 10),
            ..._cosmetics('chat_effect').map((item) => _cosmeticCard(item, 'chat_effect')),
            const SizedBox(height: 18),
            const Text('افکت ورود ویژه به مسابقه', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const Text('ورودهای نمایشی و پرجلوه برای لابی مسابقات.', style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
            const SizedBox(height: 10),
            ..._cosmetics('entrance_effect').map((item) => _cosmeticCard(item, 'entrance_effect')),
            const SizedBox(height: 18),
            const Text('ابزارهای تمرین آزاد', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 5),
            const Text('این ابزارها فقط در تمرین آزاد قابل استفاده‌اند و در مسابقات رتبه‌بندی‌شده اثری ندارند.',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 11, height: 1.8)),
            const SizedBox(height: 13),
            if (_items.isEmpty)
              const Center(child: Padding(padding: EdgeInsets.all(24),
                child: Text('فعلاً آیتمی در فروشگاه وجود ندارد.')))
            else ..._items.map(_itemCard),
          ],
        ),
      ),
  );

  Widget _itemCard(Map<String, dynamic> item) {
    final price = (item['price'] as num?)?.toInt() ?? 0;
    final owned = (item['owned_quantity'] as num?)?.toInt() ?? 0;
    final currency = item['currency'] == 'gems' ? 'الماس' : 'سکه';
    final canAfford = item['currency'] == 'gems' ? _gems >= price : _coins >= price;
    final key = item['item_key'].toString();
    final buying = _buying.contains(key);
    return Container(
      margin: const EdgeInsets.only(bottom: 11),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: AppTheme.surface,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: AppTheme.primary.withValues(alpha: .25))),
      child: Row(children: [
        Container(width: 52, height: 52,
          decoration: BoxDecoration(color: AppTheme.accent.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(15)),
          child: Icon(_icon(item['icon_key'].toString()), color: AppTheme.accent, size: 27)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(item['title_fa'].toString(), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
          const SizedBox(height: 4),
          Text(item['description_fa'].toString(), style: const TextStyle(color: AppTheme.textMuted, fontSize: 10, height: 1.6)),
          const SizedBox(height: 5),
          Text('موجودی: ' + _digits(owned), style: const TextStyle(color: AppTheme.accent, fontSize: 10, fontWeight: FontWeight.w800)),
        ])),
        const SizedBox(width: 8),
        Column(children: [
          Text(_digits(price) + ' ' + currency,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11)),
          const SizedBox(height: 7),
          SizedBox(height: 34, child: FilledButton(
            onPressed: buying || !canAfford ? null : () => _buy(item),
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12),
              backgroundColor: AppTheme.primary),
            child: buying
              ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('خرید', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
          )),
        ]),
      ]),
    );
  }
}

class _BalanceTile extends StatelessWidget {
  const _BalanceTile({required this.icon, required this.label, required this.value, required this.color});
  final IconData icon;
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
    decoration: BoxDecoration(color: color.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: color.withValues(alpha: .25))),
    child: Row(children: [
      Icon(icon, color: color, size: 21),
      const SizedBox(width: 8),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
      ])),
    ]),
  );
}
