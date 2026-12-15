import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../money/money.dart';
import 'database.dart';

/// The open database. `main.dart` overrides this after opening the encrypted
/// file; tests override it with an in-memory database.
final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('databaseProvider must be overridden'),
);

typedef HomeTotals = ({Money get, Money owe, int getFrom, int oweTo});

/// You'll get / You owe totals for Home, live from the database.
final homeTotalsProvider = StreamProvider<HomeTotals>(
  (ref) => ref.watch(databaseProvider).watchTotals(),
);
