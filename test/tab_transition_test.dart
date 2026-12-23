import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cinestream_android/core/router/app_router.dart';

void main() {
  testWidgets('AnimatedBranchContainer hides inactive tabs offstage after transition',
      (tester) async {
    Widget buildShell(int index) {
      return MaterialApp(
        home: Scaffold(
          body: AnimatedBranchContainer(
            currentIndex: index,
            children: const [
              Text('Tab Home'),
              Text('Tab Search'),
              Text('Tab Watchlist'),
              Text('Tab Profile'),
            ],
          ),
        ),
      );
    }

    await tester.pumpWidget(buildShell(0));
    expect(find.text('Tab Home'), findsOneWidget);
    expect(find.text('Tab Search'), findsNothing);
    expect(find.text('Tab Watchlist'), findsNothing);
    expect(find.text('Tab Profile'), findsNothing);

    // Switch 0 -> 1 -> 2 -> 3 like rapid navigation
    await tester.pumpWidget(buildShell(1));
    await tester.pumpAndSettle();
    expect(find.text('Tab Home'), findsNothing);
    expect(find.text('Tab Search'), findsOneWidget);

    await tester.pumpWidget(buildShell(2));
    await tester.pumpAndSettle();
    expect(find.text('Tab Search'), findsNothing);
    expect(find.text('Tab Watchlist'), findsOneWidget);

    await tester.pumpWidget(buildShell(3));
    await tester.pumpAndSettle();
    expect(find.text('Tab Home'), findsNothing);
    expect(find.text('Tab Search'), findsNothing);
    expect(find.text('Tab Watchlist'), findsNothing);
    expect(find.text('Tab Profile'), findsOneWidget);

    // Verify all 4 children remain mounted in tree (offstage preserves scroll state)
    expect(find.text('Tab Home', skipOffstage: false), findsOneWidget);
    expect(find.text('Tab Search', skipOffstage: false), findsOneWidget);
    expect(find.text('Tab Watchlist', skipOffstage: false), findsOneWidget);
    expect(find.text('Tab Profile', skipOffstage: false), findsOneWidget);
  });
}
