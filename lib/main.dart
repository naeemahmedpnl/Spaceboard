import 'package:flutter/material.dart';

import 'platform/native.dart';
import 'ui/app_state.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(NativeServices.forThisOs());
  runApp(SpaceboardApp(state: state));
}

class SpaceboardApp extends StatelessWidget {
  const SpaceboardApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => AppScope(
        state: state,
        child: MaterialApp(
          title: 'Spaceboard',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          darkTheme: buildTheme(),
          themeMode: ThemeMode.dark,
          home: const Scaffold(body: Shell()),
        ),
      );
}
