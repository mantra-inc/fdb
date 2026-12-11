import 'dart:convert';

import 'package:fdb_helper/src/handlers/wait_handler.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'describe_refs.dart';

/// Runs `fdb wait --route [route]` once and returns the decoded response.
Future<Map<String, dynamic>> waitForRoute(
  WidgetTester tester,
  String route,
) async {
  final response = await tester.runAsync(
    () => handleWaitFor('ext.fdb.waitFor', {
      'condition': 'present',
      'route': route,
      'timeout': '0',
    }),
  );
  return jsonDecode(response!.result!) as Map<String, dynamic>;
}

void main() {
  late GlobalKey<NavigatorState> navigatorKey;
  late int homeBuilds;

  setUp(() {
    navigatorKey = GlobalKey<NavigatorState>();
    homeBuilds = 0;
  });

  Widget app() => MaterialApp(
        navigatorKey: navigatorKey,
        initialRoute: '/',
        routes: {
          '/': (_) => Scaffold(body: _BuildCounter(onBuild: () => homeBuilds++)),
          '/detail': (_) => Scaffold(
                appBar: AppBar(title: const Text('Detail')),
                body: const Text('Body'),
              ),
        },
      );

  testWidgets(
    'describe reports the outer route when its widgets follow a nested navigator',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          initialRoute: '/',
          routes: {
            '/': (_) => Scaffold(
                  body: Column(
                    children: [
                      Expanded(
                        child: Navigator(
                          onGenerateRoute: (_) => MaterialPageRoute<void>(
                            settings: const RouteSettings(name: 'inner'),
                            builder: (_) => const Text('Inner'),
                          ),
                        ),
                      ),
                      ElevatedButton(onPressed: () {}, child: const Text('Outer')),
                    ],
                  ),
                ),
          },
        ),
      );

      expect((await describe(tester))['route'], '/');
    },
  );

  final reads = <String, Future<void> Function(WidgetTester tester, String route)>{
    'describe': (tester, route) async => expect((await describe(tester))['route'], route),
    'wait --route': (tester, route) async => expect(
          await waitForRoute(tester, route),
          containsPair('status', 'Success'),
        ),
  };

  for (final MapEntry(key: name, value: read) in reads.entries) {
    testWidgets(
      '$name leaves the app able to push and pop without exceptions',
      (tester) async {
        await tester.pumpWidget(app());
        await read(tester, '/');

        navigatorKey.currentState!.pushNamed('/detail');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await read(tester, '/detail');

        navigatorKey.currentState!.pop();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await read(tester, '/');
      },
    );

    testWidgets('$name does not make widgets rebuild when the route changes', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      await read(tester, '/');
      final buildsBefore = homeBuilds;

      navigatorKey.currentState!.pushNamed('/detail');
      await tester.pumpAndSettle();
      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();

      expect(homeBuilds, buildsBefore);
    });
  }
}

class _BuildCounter extends StatefulWidget {
  const _BuildCounter({required this.onBuild});

  final VoidCallback onBuild;

  @override
  State<_BuildCounter> createState() => _BuildCounterState();
}

class _BuildCounterState extends State<_BuildCounter> {
  @override
  Widget build(BuildContext context) {
    widget.onBuild();
    return const Text('Home');
  }
}
