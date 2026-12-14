import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';
import 'cosmetic_showcase.dart';
import 'legendary_vault_icon.dart';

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

  Future<bool> _showInsufficientBalance({
    required String currency,
    required int requiredAmount,
    required int availableAmount,
  }) async {
    if (!mounted) return false;
    final isGem = currency == 'gems';
    final label = isGem ? 'الماس' : 'سکه';
    final color = isGem ? const Color(0xFF68CFF4) : const Color(0xFFFFC857);
    final goToStore = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => Dialog(
        backgroundColor: const Color(0xFF171E32),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: color.withValues(alpha: .45)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(21),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 68, height: 68,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: .13),
                border: Border.all(color: color.withValues(alpha: .42)),
                boxShadow: [BoxShadow(color: color.withValues(alpha: .15), blurRadius: 22)],
              ),
              child: Icon(Icons.account_balance_wallet_rounded, color: color, size: 34),
            ),
            const SizedBox(height: 15),
            const Text('موجودی شما کافی نیست', textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white)),
            const SizedBox(height: 8),
            Text('برای خرید این آیتم به ${_digits(requiredAmount)} $label نیاز داری.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFB9C2D5), fontSize: 12, height: 1.7)),
            const SizedBox(height: 15),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF252D45),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: .07)),
              ),
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('موجودی فعلی', style: TextStyle(color: Color(0xFF9BA7BE), fontSize: 10)),
                  const SizedBox(height: 4),
                  Text('${_digits(availableAmount)} $label',
                    style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 15)),
                ])),
                Container(width: 1, height: 34, color: Colors.white.withValues(alpha: .10)),
                const SizedBox(width: 13),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('مبلغ موردنیاز', style: TextStyle(color: Color(0xFF9BA7BE), fontSize: 10)),
                  const SizedBox(height: 4),
                  Text('${_digits(requiredAmount)} $label',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
                ])),
              ]),
            ),
            const SizedBox(height: 17),
            SizedBox(width: double.infinity, height: 47,
              child: FilledButton.icon(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                icon: const Icon(Icons.storefront_rounded, size: 19),
                label: const Text('رفتن به فروشگاه', style: TextStyle(fontWeight: FontWeight.w900)),
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: const Color(0xFF172033),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              )),
            const SizedBox(height: 5),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('فعلاً نه', style: TextStyle(color: Color(0xFF9BA7BE))),
            ),
          ]),
        ),
      ),
    );
    if (goToStore == true && mounted) {
      context.push('/store');
      return true;
    }
    return false;
  }

  Future<void> _buy(Map<String, dynamic> item, {int quantity = 1}) async {
    final currencyCode = item['currency'] == 'gems' ? 'gems' : 'coins';
    final unitPrice = (item['price'] as num?)?.toInt() ?? 0;
    final available = currencyCode == 'gems' ? _gems : _coins;
    final requiredAmount = unitPrice * quantity;
    if (available < requiredAmount) {
      await _showInsufficientBalance(
        currency: currencyCode,
        requiredAmount: requiredAmount,
        availableAmount: available,
      );
      return;
    }
    final key = item['item_key'].toString();
    if (_buying.contains(key)) return;
    setState(() => _buying.add(key));
    try {
      final raw = await _client.rpc('purchase_game_shop_item', params: {'p_item_key': key, 'p_quantity': quantity});
      final result = Map<String, dynamic>.from(raw as Map);
      if (!mounted) return;
      final currency = result['currency'] == 'gems' ? 'الماس' : 'سکه';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(item['title_fa'].toString() + ' خریداری شد. ' +
          _digits(result['price']) + ' ' + currency + ' پرداخت شد. (' + _digits(result['quantity_added']) + ' عدد)'),
      ));
      await _load();
    } on PostgrestException catch (error) {
      if (!mounted) return;
      if (error.code == '22003') {
        await _load();
        final freshAvailable = currencyCode == 'gems' ? _gems : _coins;
        await _showInsufficientBalance(
          currency: currencyCode,
          requiredAmount: requiredAmount,
          availableAmount: freshAvailable,
        );
      } else {
        final message = error.code == 'P0002'
          ? 'این آیتم دیگر در فروشگاه موجود نیست.'
          : 'خرید انجام نشد. دوباره تلاش کن.';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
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

  Future<void> _chooseQuantity(Map<String, dynamic> item) async {
    final unitPrice = (item['price'] as num?)?.toInt() ?? 0;
    final quantity = await showDialog<int>(
      context: context,
      builder: (_) => _ConsumableQuantityDialog(
        title: item['title_fa'].toString(),
        unitPrice: unitPrice,
        currency: item['currency'] == 'gems' ? 'الماس' : 'سکه',
        formatDigits: _digits,
      ),
    );
    if (!mounted || quantity == null || quantity < 1 || quantity > 1000) return;
    await _buy(item, quantity: quantity);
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
    if (slot == 'name_badge') return _loadout['shams_badge_key']?.toString() ?? '';
    return _loadout['entrance_effect_key']?.toString() ?? '';
  }


  Widget _cosmeticCard(Map<String, dynamic> item, String slot) {
    final key = item['item_key'].toString();
    final colors = cosmeticColorsFor(key);
    final owned = (item['owned_quantity'] as num?)?.toInt() ?? 0;
    final equipped = _equipped(slot) == key;
    final price = (item['price'] as num?)?.toInt() ?? 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
          colors: [colors.first.withValues(alpha: .15), AppTheme.surface]),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: equipped ? AppTheme.accent : colors[1].withValues(alpha: .42),
          width: equipped ? 1.8 : 1)),
      child: Row(children: [
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => showCosmeticShowcase(context, itemKey: key, slot: slot, title: item['title_fa'].toString()),
          child: CosmeticShowcase(itemKey: key, slot: slot, height: 94),
        ), const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (equipped) const Text('در حال استفاده', style: TextStyle(color: AppTheme.accent, fontSize: 9, fontWeight: FontWeight.w900)),
          Text(item['title_fa'].toString(), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
          const SizedBox(height: 3),
          InkWell(onTap: () => showCosmeticShowcase(context, itemKey: key, slot: slot, title: item['title_fa'].toString()),
            child: const Text('مشاهده پیش‌نمایش کامل', style: TextStyle(color: Color(0xFF8FDFFF), fontSize: 9, fontWeight: FontWeight.w800))),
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
    appBar: AppBar(title: const Row(mainAxisSize: MainAxisSize.min, children: [
      LegendaryVaultIcon(size: 36),
      SizedBox(width: 10),
      Text('فروشگاه آیتم‌های بازی'),
    ]), actions: [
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
            const Text('نشان‌های ویژه نام', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const Text('نشان‌های کمیاب که کنار نام بازیکن در سراسر بازی دیده می‌شوند.', style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
            const SizedBox(height: 10),
            ..._cosmetics('name_badge').map((item) => _cosmeticCard(item, 'name_badge')),
            const SizedBox(height: 18),
            const Text('ابزارهای تمرین آزاد', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 5),
            const Text('ابزارهای مصرفی برای تمرین آزاد و دوئل دوستانه؛ استفاده از آن‌ها امتیاز رتبه‌بندی را تغییر نمی‌دهد.',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 11, height: 1.8)),
            const SizedBox(height: 13),
            if (_items.where((item) => item['item_type'] == 'consumable').isEmpty)
              const Center(child: Padding(padding: EdgeInsets.all(24),
                child: Text('فعلاً ابزار مصرفی فعالی وجود ندارد.')))
            else ..._items
                .where((item) => item['item_type'] == 'consumable')
                .map(_itemCard),
          ],
        ),
      ),
  );

  Widget _itemCard(Map<String, dynamic> item) {
    final price = (item['price'] as num?)?.toInt() ?? 0;
    final owned = (item['owned_quantity'] as num?)?.toInt() ?? 0;
    final currency = item['currency'] == 'gems' ? 'الماس' : 'سکه';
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
            onPressed: buying ? null : (item['item_type'] == 'consumable' ? () => _chooseQuantity(item) : () => _buy(item)),
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12),
              backgroundColor: AppTheme.primary),
            child: buying
              ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(item['item_type'] == 'consumable' ? 'انتخاب تعداد' : 'خرید', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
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

class _ConsumableQuantityDialog extends StatefulWidget {
  const _ConsumableQuantityDialog({
    required this.title,
    required this.unitPrice,
    required this.currency,
    required this.formatDigits,
  });

  final String title;
  final int unitPrice;
  final String currency;
  final String Function(Object?) formatDigits;

  @override
  State<_ConsumableQuantityDialog> createState() => _ConsumableQuantityDialogState();
}

class _ConsumableQuantityDialogState extends State<_ConsumableQuantityDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '1');
  }

  int _quantityFromInput(String value) {
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    final normalized = value.trim().replaceAllMapped(RegExp('[۰-۹٠-٩]'), (match) {
      final char = match.group(0)!;
      final index = persian.indexOf(char);
      return (index >= 0 ? index : arabic.indexOf(char)).toString();
    });
    return int.tryParse(normalized) ?? 0;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final quantity = _quantityFromInput(_controller.text);
    final valid = quantity >= 1 && quantity <= 1000;
    return AlertDialog(
      title: Text('خرید ${widget.title}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('تعداد موردنظر را وارد کن. حداکثر خرید در هر سفارش ۱۰۰۰ عدد است.'),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            decoration: const InputDecoration(labelText: 'تعداد', hintText: 'مثلاً ۱۰۰'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('قیمت هر عدد: ${widget.formatDigits(widget.unitPrice)} ${widget.currency}'),
                const SizedBox(height: 5),
                Text(
                  'مبلغ کل: ${valid ? widget.formatDigits(widget.unitPrice * quantity) : '---'} ${widget.currency}',
                  style: const TextStyle(fontWeight: FontWeight.w900, color: AppTheme.accent),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('انصراف'),
        ),
        FilledButton(
          onPressed: valid ? () => Navigator.of(context).pop(quantity) : null,
          child: const Text('تأیید تعداد'),
        ),
      ],
    );
  }
}
