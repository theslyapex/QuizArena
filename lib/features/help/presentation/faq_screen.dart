import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';

class FaqScreen extends StatefulWidget {
  const FaqScreen({super.key});

  @override
  State<FaqScreen> createState() => _FaqScreenState();
}

class _FaqEntry {
  const _FaqEntry(this.category, this.question, this.answer);
  final String category;
  final String question;
  final String answer;
}

class _FaqScreenState extends State<FaqScreen> {
  final _search = TextEditingController();
  String _category = 'همه';
  String _query = '';

  static const _categories = [
    'همه', 'شروع و حساب', 'مسابقات', 'کلن و تیم', 'ارتباطات',
    'پیشرفت و جوایز', 'فروشگاه و پرداخت', 'امنیت و قوانین',
  ];

  static const List<_FaqEntry> _entries = [
    _FaqEntry('شروع و حساب', 'کوییز آرنا چیست؟',
      'کوییز آرنا یک بازی رقابتی پرسش و پاسخ است. می‌توانی به‌صورت انفرادی تمرین کنی، با بازیکنان دیگر مسابقه بدهی، در رقابت‌های گروهی شرکت کنی و همراه کلن خود پیشرفت کنی.'),
    _FaqEntry('شروع و حساب', 'چطور حساب کاربری بسازم؟',
      'از صفحه ورود، گزینه ساخت حساب را انتخاب کن و اطلاعات خواسته‌شده را وارد کن. برای ورودهای بعدی از همان ایمیل و رمز عبور استفاده کن.'),
    _FaqEntry('شروع و حساب', 'اگر رمز عبورم را فراموش کنم چه کار کنم؟',
      'از گزینه بازیابی رمز عبور در صفحه ورود استفاده کن. اگر ایمیل بازیابی را دریافت نکردی، پوشه هرزنامه را هم بررسی کن و مطمئن شو ایمیل حساب را درست وارد کرده‌ای.'),
    _FaqEntry('شروع و حساب', 'چطور نام یا تصویر پروفایلم را تغییر بدهم؟',
      'به صفحه پروفایل برو و از گزینه‌های ویرایش اطلاعات حساب استفاده کن. تغییرات پس از ذخیره در بخش‌هایی که اطلاعات پروفایل را نمایش می‌دهند به‌روزرسانی می‌شوند.'),
    _FaqEntry('شروع و حساب', 'چرا اطلاعات حسابم بارگذاری نمی‌شود؟',
      'اتصال اینترنت را بررسی کن و یک بار صفحه را دوباره باز کن. اگر مشکل ادامه داشت، برنامه را کامل ببند و اجرا کن. اختلال موقت سرویس نیز ممکن است باعث تأخیر در بارگذاری شود.'),
    _FaqEntry('مسابقات', 'چه روش‌هایی برای بازی وجود دارد؟',
      'بازی شامل تمرین آزاد، رقابت یک‌به‌یک، چالش‌های نوبتی و حالت‌های گروهی و کلنی است. حالت‌های در دسترس را می‌توانی از صفحه اصلی و بخش مسابقات ببینی.'),
    _FaqEntry('مسابقات', 'چطور وارد مسابقه یک‌به‌یک شوم؟',
      'از بخش رقابت سریع یا دعوت‌های مسابقه استفاده کن. پس از پیدا شدن حریف یا پذیرفته‌شدن دعوت، وارد اتاق مسابقه می‌شوی.'),
    _FaqEntry('مسابقات', 'چطور دوستم را به مسابقه دعوت کنم؟',
      'از بخش دعوت‌های مسابقه، بازیکن موردنظر را انتخاب و دعوت را ارسال کن. حریف باید دعوت را بپذیرد تا مسابقه آغاز شود.'),
    _FaqEntry('مسابقات', 'نبرد گروهی چگونه کار می‌کند؟',
      'در نبرد گروهی چند بازیکن در یک اتاق رقابتی شرکت می‌کنند. بازیکنان اتاق می‌توانند با پاسخ‌دادن به پرسش‌ها امتیاز کسب کنند و نتیجه بر اساس عملکرد ثبت‌شده در مسابقه تعیین می‌شود.'),
    _FaqEntry('مسابقات', 'چالش نوبتی چیست؟',
      'در چالش نوبتی، بازیکنان الزاماً هم‌زمان آنلاین نیستند. هر بازیکن نوبت خود را انجام می‌دهد و نتیجه با توجه به عملکرد طرفین مشخص می‌شود.'),
    _FaqEntry('مسابقات', 'تاریخچه بازی کجاست؟',
      'از منوی برنامه وارد «تاریخچه بازی» شو. آنجا می‌توانی مسابقه‌های ثبت‌شده، نوع رقابت، حریفان و نتیجه بازی‌ها را مرور کنی.'),
    _FaqEntry('مسابقات', 'اگر هنگام مسابقه اینترنت قطع شود چه می‌شود؟',
      'ابتدا اتصال را دوباره برقرار کن و به صفحه مسابقه برگرد. ثبت نتیجه به وضعیت مسابقه و اطلاعاتی بستگی دارد که سرور دریافت کرده است؛ در صورت نمایش وضعیت نامشخص، قبل از شروع دوباره مسابقه تاریخچه را بررسی کن.'),
    _FaqEntry('مسابقات', 'چطور نتیجه مسابقه را ببینم؟',
      'نتیجه پس از تکمیل و ثبت مسابقه نمایش داده می‌شود. مسابقه‌های تکمیل‌شده را بعداً نیز می‌توانی در تاریخچه بازی پیدا کنی.'),
    _FaqEntry('کلن و تیم', 'کلن چیست و چه کاربردی دارد؟',
      'کلن یک گروه از بازیکنان است که می‌توانند عضوگیری کنند، با هم گفتگو داشته باشند و در رقابت‌ها و فعالیت‌های تیمی شرکت کنند.'),
    _FaqEntry('کلن و تیم', 'چطور به یک کلن ملحق شوم؟',
      'به بخش «کلن‌ها و رقابت تیمی» برو، کلن‌های قابل عضویت را بررسی کن و مطابق شرایط عضویت همان کلن درخواست بده یا وارد آن شو.'),
    _FaqEntry('کلن و تیم', 'چطور کلن خودم را بسازم؟',
      'در صفحه کلن‌ها گزینه ساخت کلن را بررسی کن. در صورت فراهم‌بودن شرایط و موجودی لازم، می‌توانی نام، نشان و اطلاعات اولیه کلن را ثبت کنی.'),
    _FaqEntry('کلن و تیم', 'گفت‌وگوی اختصاصی کلن کجاست؟',
      'از صفحه کلن خود وارد گفت‌وگوی کلن شو. پیام‌های این بخش برای اعضای همان کلن در نظر گرفته شده‌اند و باید قوانین گفتگو را رعایت کنی.'),
    _FaqEntry('کلن و تیم', 'چطور پیام نامناسب در گفت‌وگوی کلن را گزارش کنم؟',
      'انگشتت را روی پیام موردنظر نگه دار و گزینه گزارش را انتخاب کن. دلیل گزارش را مشخص کن تا برای بررسی به بخش نظارت ارسال شود. از گزارش‌های بی‌اساس خودداری کن.'),
    _FaqEntry('کلن و تیم', 'نشان یا پرچم کلن کجا نمایش داده می‌شود؟',
      'نشان انتخاب‌شده کلن در بخش‌هایی مانند صفحه کلن، فهرست کلن‌ها و رتبه‌بندی‌های مرتبط نمایش داده می‌شود. محل نمایش به نوع نشان و اندازه بخش بستگی دارد.'),
    _FaqEntry('ارتباطات', 'چطور برای بازیکنی درخواست دوستی بفرستم؟',
      'از جامعه بازیکنان یا صفحه بازیکن، گزینه افزودن به دوستان را انتخاب کن. وضعیت درخواست را می‌توانی در بخش اجتماعی پیگیری کنی.'),
    _FaqEntry('ارتباطات', 'آیا هنگام مسابقه می‌توانم به حریف پیام بدهم؟',
      'در مسابقه یک‌به‌یک، قابلیت «دوستی + پیام» برای ارسال درخواست دوستی همراه با یک پیام کوتاه در نظر گرفته شده است. پیام محدودیت طول دارد و برای همان مسابقه ارسال می‌شود.'),
    _FaqEntry('ارتباطات', 'چطور پیام‌های خوانده‌نشده را پیدا کنم؟',
      'از بخش گفتگوها وارد فهرست چت‌ها شو. نشان تعداد پیام‌های خوانده‌نشده نیز در منوی برنامه نمایش داده می‌شود، اگر پیام جدیدی داشته باشی.'),
    _FaqEntry('ارتباطات', 'اعلان‌ها را چطور مدیریت کنم؟',
      'در منوی برنامه وارد «تنظیمات اعلان‌ها» شو. در آن بخش می‌توانی انواع اعلان‌های پشتیبانی‌شده را مطابق ترجیح خود مدیریت کنی.'),
    _FaqEntry('پیشرفت و جوایز', 'سکه و الماس چه تفاوتی دارند؟',
      'سکه و الماس دو اعتبار جداگانه در اقتصاد بازی هستند. نوع اعتبار موردنیاز هر آیتم یا قابلیت در صفحه همان محصول یا فروشگاه نمایش داده می‌شود.'),
    _FaqEntry('پیشرفت و جوایز', 'چطور سطح خودم را افزایش بدهم؟',
      'با شرکت در فعالیت‌های بازی و کسب تجربه، پیشرفت حساب ثبت می‌شود. جزئیات سطح، تجربه و مسیر پیشرفت را در بخش «سطح و پیشرفت» ببین.'),
    _FaqEntry('پیشرفت و جوایز', 'مأموریت‌ها و دستاوردها چه هستند؟',
      'مأموریت‌ها هدف‌هایی برای فعالیت در بازی هستند و دستاوردها پیشرفت‌های ثبت‌شده حساب را نشان می‌دهند. پس از تکمیل شرایط هر مورد، در صورت فعال‌بودن پاداش می‌توانی آن را دریافت کنی.'),
    _FaqEntry('پیشرفت و جوایز', 'چرا نمی‌توانم پاداش مأموریت را دریافت کنم؟',
      'ابتدا وضعیت مأموریت را تازه‌سازی کن و مطمئن شو همه شرایط آن تکمیل شده‌اند. اگر قبلاً پاداش را دریافت کرده باشی، امکان دریافت دوباره وجود ندارد. خطای موقت شبکه یا سرویس نیز ممکن است اثر بگذارد.'),
    _FaqEntry('پیشرفت و جوایز', 'تمرین آزاد هم پاداش دارد؟',
      'تمرین آزاد برای پاسخ‌گویی و یادگیری طراحی شده و در حالت‌های پشتیبانی‌شده می‌تواند سکه و پیشرفت ثبت کند. مقدار پاداش و شرایط آن در خود بخش بازی مشخص می‌شود.'),
    _FaqEntry('پیشرفت و جوایز', 'لیگ و رتبه‌بندی فصلی چیست؟',
      'لیگ جایگاه بازیکنان را در یک دوره رقابتی نمایش می‌دهد. برای دیدن رتبه، وضعیت فصل و اطلاعات قهرمانان به بخش فصل و لیگ مراجعه کن.'),
    _FaqEntry('فروشگاه و پرداخت', 'از کجا آیتم‌های بازی را بخرم؟',
      'از منوی برنامه وارد فروشگاه بازی شو. بسته‌های اعتبار و آیتم‌های قابل خرید در دسته‌بندی‌های مربوط نمایش داده می‌شوند.'),
    _FaqEntry('فروشگاه و پرداخت', 'خزانه ظاهرهای افسانه‌ای چیست؟',
      'این بخش برای مشاهده و خرید ظاهرهای ویژه مانند قاب پروفایل، جلوه‌های چت، افکت ورود به مسابقه و نشان‌های تزئینی طراحی شده است. جزئیات، پیش‌نمایش و قیمت هر مورد را پیش از خرید بررسی کن.'),
    _FaqEntry('فروشگاه و پرداخت', 'چطور یک ظاهر خریداری‌شده را فعال کنم؟',
      'به بخش مربوط به ظاهرها برو و وضعیت آیتم را بررسی کن. برخی آیتم‌ها پس از خرید به‌صورت خودکار فعال می‌شوند و برای برخی دیگر باید گزینه تجهیز را انتخاب کنی.'),
    _FaqEntry('فروشگاه و پرداخت', 'چرا خرید من در فروشگاه انجام نمی‌شود؟',
      'موجودی اعتبار، اتصال اینترنت و وضعیت حساب را بررسی کن. اگر مبلغ کسر شده اما آیتم دریافت نشده، از خرید مجدد خودداری کن و ابتدا موجودی و وضعیت سفارش را دوباره بررسی کن.'),
    _FaqEntry('فروشگاه و پرداخت', 'آیا خریدها قابل بازگشت هستند؟',
      'قوانین بازپرداخت به روش پرداخت، فروشگاه ارائه‌دهنده و وضعیت تراکنش بستگی دارد. پیش از ثبت خرید، توضیحات محصول و شرایط پرداخت را بررسی کن.'),
    _FaqEntry('امنیت و قوانین', 'چرا حساب من محدود شده است؟',
      'ممکن است به‌دلیل تخلف از قوانین بازی یا تصمیم نظارتی، دسترسی حساب برای مدتی محدود شده باشد. بخش «سوابق انضباطی» را بررسی کن تا دلیل و مدت محدودیت و در صورت وجود مسیر اعتراض را ببینی.'),
    _FaqEntry('امنیت و قوانین', 'محدودیت حساب چه مدت باقی می‌ماند؟',
      'مدت محدودیت بر اساس تصمیم مدیریتی می‌تواند موقت یا دائمی باشد. اگر محدودیت زمان‌دار باشد، زمان پایان آن در اطلاعات مربوط به وضعیت حساب نمایش داده می‌شود.'),
    _FaqEntry('امنیت و قوانین', 'چطور رفتار نامناسب بازیکنان را گزارش کنم؟',
      'از قابلیت گزارش در همان بخش استفاده کن و دلیل دقیق را انتخاب کن. گزارش باید درباره رفتار واقعی و قابل بررسی باشد؛ گزارش نادرست یا تکراری می‌تواند روند رسیدگی را دشوار کند.'),
    _FaqEntry('امنیت و قوانین', 'آیا اطلاعات و پیام‌های من خصوصی هستند؟',
      'اطلاعات حساب و محتوای گفتگو مطابق ساختار دسترسی برنامه نگهداری می‌شوند. گفتگوهای کلن برای اعضای مجاز همان کلن است؛ پیام‌های گزارش‌شده ممکن است برای بررسی در اختیار ناظران مجاز قرار بگیرند.'),
  ];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.toLowerCase();
    final filtered = _entries.where((entry) {
      final matchesCategory = _category == 'همه' || entry.category == _category;
      final matchesQuery = q.isEmpty ||
          entry.question.toLowerCase().contains(q) ||
          entry.answer.toLowerCase().contains(q) ||
          entry.category.toLowerCase().contains(q);
      return matchesCategory && matchesQuery;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('سوالات متداول'),
        leading: IconButton(
          tooltip: 'بازگشت',
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_forward_rounded),
        ),
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [Color(0xFF493A91), Color(0xFF242044), Color(0xFF17243A)],
                  ),
                  border: Border.all(color: const Color(0xFFB99BFF).withValues(alpha: .3)),
                  boxShadow: [
                    BoxShadow(color: const Color(0xFF7455C8).withValues(alpha: .16), blurRadius: 24, offset: const Offset(0, 10)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 48, height: 48,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(Icons.support_agent_rounded, color: Color(0xFFE5D7FF), size: 28),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .1), borderRadius: BorderRadius.circular(30)),
                          child: Text('${_entries.length} پاسخ کاربردی', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 17),
                    const Text('راهنمای کامل کوییز آرنا', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 7),
                    const Text(
                      'پاسخ پرسش‌های رایج درباره حساب کاربری، مسابقات، کلن‌ها، فروشگاه و امکانات بازی را اینجا پیدا کن.',
                      style: TextStyle(color: Color(0xFFD8D3EA), fontSize: 12, height: 1.9),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _search,
                      onChanged: (value) => setState(() => _query = value.trim()),
                      textDirection: TextDirection.rtl,
                      decoration: InputDecoration(
                        hintText: 'دنبال چه چیزی می‌گردی؟',
                        hintStyle: const TextStyle(color: Color(0xFFB6B0CC), fontSize: 12),
                        prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFFE5D7FF)),
                        suffixIcon: _query.isEmpty ? null : IconButton(
                          onPressed: () { _search.clear(); setState(() => _query = ''); },
                          icon: const Icon(Icons.close_rounded),
                        ),
                        filled: true,
                        fillColor: const Color(0xFF15172B).withValues(alpha: .75),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide(color: Colors.white.withValues(alpha: .1))),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: const BorderSide(color: Color(0xFFC8A9FF))),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 48,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                scrollDirection: Axis.horizontal,
                itemCount: _categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final category = _categories[index];
                  final selected = _category == category;
                  return ChoiceChip(
                    label: Text(category, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                    selected: selected,
                    onSelected: (_) => setState(() => _category = category),
                    selectedColor: AppTheme.primary.withValues(alpha: .35),
                    backgroundColor: AppTheme.surface,
                    side: BorderSide(color: selected ? AppTheme.accent.withValues(alpha: .65) : Colors.white.withValues(alpha: .08)),
                    labelStyle: TextStyle(color: selected ? Colors.white : AppTheme.textMuted),
                  );
                },
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 17, 20, 9),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome_rounded, color: AppTheme.accent, size: 18),
                  const SizedBox(width: 8),
                  Text(_category == 'همه' ? 'همه پرسش‌ها' : _category, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  Text('${filtered.length} مورد', style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
                ],
              ),
            ),
          ),
          if (filtered.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.search_off_rounded, color: AppTheme.textMuted, size: 42),
                    SizedBox(height: 10),
                    Text('پاسخی با این عبارت پیدا نشد', style: TextStyle(color: AppTheme.textMuted, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final entry = filtered[index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 9),
                      decoration: BoxDecoration(
                        color: AppTheme.surface,
                        borderRadius: BorderRadius.circular(17),
                        border: Border.all(color: Colors.white.withValues(alpha: .07)),
                      ),
                      child: Theme(
                        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 3),
                          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          iconColor: AppTheme.accent,
                          collapsedIconColor: AppTheme.textMuted,
                          leading: Container(
                            width: 34, height: 34,
                            decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: .18), borderRadius: BorderRadius.circular(11)),
                            child: const Icon(Icons.help_outline_rounded, color: AppTheme.accent, size: 19),
                          ),
                          title: Text(entry.question, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, height: 1.6)),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(entry.category, style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
                          ),
                          children: [
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Container(
                                width: 34, height: 2,
                                decoration: BoxDecoration(color: AppTheme.accent, borderRadius: BorderRadius.circular(5)),
                              ),
                            ),
                            const SizedBox(height: 11),
                            Text(entry.answer, textAlign: TextAlign.start, style: const TextStyle(color: AppTheme.textMuted, fontSize: 12, height: 2)),
                          ],
                        ),
                      ),
                    );
                  },
                  childCount: filtered.length,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
