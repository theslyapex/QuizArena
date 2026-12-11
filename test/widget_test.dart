import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quiz_arena/app/quiz_arena_app.dart';

void main() {
  testWidgets('shows setup guidance when Supabase is not configured',
      (tester) async {
    await tester.pumpWidget(const ProviderScope(child: QuizArenaApp()));

    expect(
      find.textContaining('اتصال به سرور بازی هنوز پیکربندی نشده است'),
      findsOneWidget,
    );
  });
}
