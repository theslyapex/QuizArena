import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quiz_arena/app/quiz_arena_app.dart';

void main() {
  testWidgets('home screen renders the primary match modes', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: QuizArenaApp()));

    expect(find.text('میدان رقابت'), findsOneWidget);
    expect(find.text('دوئل سریع'), findsOneWidget);
    expect(find.text('نبرد گروهی'), findsOneWidget);
    expect(find.text('چالش غیرهم‌زمان'), findsOneWidget);
  });
}
