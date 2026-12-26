import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'core/config/build_mode.dart';
import 'core/router/app_router.dart';
import 'features/calls/presentation/approval_listener.dart';
import 'shell/fake_connections_banner.dart';
import 'shell/scheduled_call_alarms.dart';

class CallMateApp extends ConsumerWidget {
  const CallMateApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: '콜비',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      routerConfig: ref.watch(routerProvider),
      scaffoldMessengerKey: scaffoldMessengerKey,
      locale: const Locale('ko'),
      supportedLocales: const [Locale('ko'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // SPEC-AUTH-001 AC-023 b: a release build without a usable server address shows only the update notice.
      builder: (context, child) => ref.watch(appUpdateRequiredProvider)
          ? const _UpdateRequired()
          : FakeConnectionsBanner(
              child: ScheduledCallAlarms(
                child: ApprovalListener(
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            ),
    );
  }
}

class _UpdateRequired extends StatelessWidget {
  const _UpdateRequired();

  @override
  Widget build(BuildContext context) => const Scaffold(
    key: Key('app-update-required'),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(AppSpace.xl),
          child: Text(appUpdateLine, textAlign: TextAlign.center),
        ),
      ),
    ),
  );
}
