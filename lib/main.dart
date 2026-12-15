import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/db/db_connection.dart';
import 'core/db/db_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Draw behind the status and navigation bars; the theme keeps them transparent.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // The splash stays up while the encrypted database opens.
  final db = await openLenDenDatabase();
  runApp(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const LenDenApp(),
    ),
  );
}
