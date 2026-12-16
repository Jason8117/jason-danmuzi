// App dependency rules (SPEC-MODULE-001 REQ-007, REQ-008, REQ-011).
// Reads import/export lines as text, like server/src/architecture.test.ts.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Feature-to-feature imports that exist today: none since SPEC-SHELL-001 (REQ-018).
const allowedCrossFeature = <String>{};

/// Old paths of the moved files (plan.md §B.4); they must only re-export the packages.
const legacyPaths = [
  'lib/core/network/api_client.dart',
  'lib/core/network/live_channel.dart',
  'lib/core/theme/app_theme.dart',
  'lib/core/theme/tokens.dart',
  'lib/core/utils/formatters.dart',
  'lib/core/widgets/common.dart',
  'lib/features/calls/domain/call_models.dart',
  'lib/features/calls/domain/intake_models.dart',
  'lib/features/calls/domain/counterparties.dart',
  'lib/features/calls/domain/follow_up.dart',
  'lib/features/calls/domain/approval_comment.dart',
  'lib/features/calls/presentation/widgets/status_chip.dart',
  'lib/features/calls/presentation/widgets/outcome_card.dart',
  'lib/features/calls/presentation/widgets/transcript_view.dart',
  // SPEC-SHELL-001: moved into app core / the shell.
  'lib/features/calls/presentation/trust_notice.dart',
  'lib/core/router/app_router.dart',
];

/// Files under lib/core that only re-export a moved file; they alone may point outside core (SPEC-SHELL-001 REQ-018).
const coreReexportOnly = ['lib/core/router/app_router.dart'];

final _directive = RegExp(r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''');
final _feature = RegExp(r'^lib/features/([^/]+)/');

List<String> dartFiles(String root) =>
    Directory(root)
        .listSync(recursive: true)
        .whereType<File>()
        .map((f) => f.path.replaceAll(r'\', '/'))
        .where((p) => p.endsWith('.dart'))
        .toList()
      ..sort();

List<String> directiveUris(String path) => [
  for (final line in File(path).readAsLinesSync())
    ?_directive.firstMatch(line)?.group(1),
];

/// Resolves [uri] from [from] to an app path under `lib/`, or null when it points elsewhere.
String? resolveInApp(String from, String uri) {
  if (uri.startsWith('package:callmate/')) {
    return 'lib/${uri.substring('package:callmate/'.length)}';
  }
  if (uri.contains(':')) return null;
  return Uri(path: from).resolve(uri).path;
}

void main() {
  test('app does not reach into package src', () {
    final files = [...dartFiles('lib'), ...dartFiles('test')];
    expect(files, isNotEmpty, reason: 'no files checked');

    final violations = [
      for (final file in files)
        for (final uri in directiveUris(file))
          if (uri.startsWith('package:kolbi_core/src/') ||
              uri.startsWith('package:kolbi_ui/src/'))
            '$file $uri',
    ];
    expect(violations, isEmpty);
  });

  test('features do not import each other', () {
    final files = dartFiles('lib/features');
    expect(files, isNotEmpty, reason: 'no files checked');

    final found = <String>{};
    for (final file in files) {
      final from = _feature.firstMatch(file)!.group(1);
      for (final uri in directiveUris(file)) {
        final target = resolveInApp(file, uri);
        final to = target == null
            ? null
            : _feature.firstMatch(target)?.group(1);
        if (to != null && to != from) found.add('$file -> $target');
      }
    }

    expect(
      found.difference(allowedCrossFeature),
      isEmpty,
      reason: 'cross-feature import not in the allowlist',
    );
    expect(
      allowedCrossFeature.difference(found),
      isEmpty,
      reason: 'allowlist entry no longer exists; remove it',
    );
  });

  test('legacy paths only re-export', () {
    for (final path in legacyPaths) {
      final source = File(path)
          .readAsStringSync()
          .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '')
          .replaceAll(RegExp(r'//[^\n]*'), '');
      final statements = source
          .split(';')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      expect(statements, isNotEmpty, reason: path);
      for (final statement in statements) {
        expect(statement, startsWith('export '), reason: path);
      }
    }
  });

  test('every package:callmate import in the tests points at a file', () {
    final missing = <String>{
      for (final file in dartFiles('test'))
        for (final uri in directiveUris(file))
          if (uri.startsWith('package:callmate/'))
            if (!File(resolveInApp(file, uri)!).existsSync()) uri,
    };
    expect(missing, isEmpty);
  });

  test('core does not import features', () {
    final files = dartFiles('lib/core');
    expect(files, isNotEmpty, reason: 'no files checked');

    final found = <String>{};
    final reexports = <String>{};
    for (final file in files) {
      for (final uri in directiveUris(file)) {
        final target = resolveInApp(file, uri);
        if (target == null) continue;
        if (target.startsWith('lib/features/') ||
            target.startsWith('lib/shell/')) {
          (coreReexportOnly.contains(file) ? reexports : found).add(
            '$file -> $target',
          );
        }
      }
    }
    expect(found, isEmpty, reason: 'core reaches into features or the shell');
    // The pinned list is exactly the re-export files that still point outside core.
    expect({
      for (final r in reexports) r.split(' -> ').first,
    }, coreReexportOnly.toSet());
    for (final path in coreReexportOnly) {
      expect(
        legacyPaths,
        contains(path),
        reason: '$path must be re-export only',
      );
    }
  });

  test('router and tab switching live in the shell', () {
    final routers = [
      for (final file in dartFiles('lib'))
        if (File(file).readAsStringSync().contains('GoRouter(')) file,
    ];
    expect(routers, ['lib/shell/app_router.dart']);

    final tabSwitch = RegExp(r'\.go\(|goNamed\(|goBranch\(');
    final routeLiteral = RegExp(
      r"""'/(calls|plan|settings|inbox|history|me|assistant)""",
    );
    final violations = <String>[];
    for (final file in dartFiles('lib/features')) {
      final lines = File(file).readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (tabSwitch.hasMatch(lines[i])) {
          violations.add('$file:${i + 1} tab switch: ${lines[i].trim()}');
        }
        if (routeLiteral.hasMatch(lines[i])) {
          violations.add('$file:${i + 1} route literal: ${lines[i].trim()}');
        }
      }
    }
    expect(violations, isEmpty);
  });

  // SPEC-ASSIST-001 AC-013: the device recognizer and the permission plugin sit behind the speech port.
  test('speech and permission packages stay inside the assistant feature', () {
    const speech = ['package:speech_to_text/', 'package:permission_handler/'];
    final found = <String>[
      for (final file in [
        ...dartFiles('lib'),
        ...dartFiles('../packages/kolbi_ui/lib'),
        ...dartFiles('../packages/kolbi_core/lib'),
      ])
        for (final uri in directiveUris(file))
          if (speech.any(uri.startsWith)) file,
    ];
    expect(
      found,
      isNotEmpty,
      reason: 'the speech adapter imports the packages',
    );
    expect(
      found.where(
        (f) =>
            !f.startsWith('lib/features/assistant/speech/') &&
            // SPEC-SCHED-001 OD-7 (A): the contacts adapter uses permission_handler for its permission state.
            f != 'lib/features/assistant/contacts/platform_contacts.dart',
      ),
      isEmpty,
    );
  });

  // SPEC-ASSIST-001 spec §4: the platform declarations the recognizer needs, and no Bluetooth.
  test('platform files declare the microphone and speech permissions', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    for (final key in [
      'NSMicrophoneUsageDescription',
      'NSSpeechRecognitionUsageDescription',
    ]) {
      expect(plist, contains('<key>$key</key>'), reason: key);
    }
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android.permission.RECORD_AUDIO'));
    expect(manifest, contains('android.speech.RecognitionService'));
    expect(manifest, isNot(contains('BLUETOOTH')));
  });

  // SPEC-PLACE-001 AC-017 / REQ-017 (OD-8): the location package sits behind the places feature's port,
  // and the places feature asks for location through it, not through permission_handler.
  test('the location package stays inside the places feature', () {
    final found = <String>[
      for (final file in [
        ...dartFiles('lib'),
        ...dartFiles('../packages/kolbi_ui/lib'),
        ...dartFiles('../packages/kolbi_core/lib'),
      ])
        for (final uri in directiveUris(file))
          if (uri.startsWith('package:geolocator')) file,
    ];
    expect(
      found,
      isNotEmpty,
      reason: 'the location adapter imports the package',
    );
    expect(
      found.where((f) => !f.startsWith('lib/features/places/location/')),
      isEmpty,
    );
    final placesPermission = <String>[
      for (final file in dartFiles('lib/features/places'))
        for (final uri in directiveUris(file))
          if (uri.startsWith('package:permission_handler/')) file,
    ];
    expect(placesPermission, isEmpty);
  });

  // SPEC-PLACE-001 AC-018 / REQ-018: coarse, foreground location only.
  test('platform files declare coarse location only', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    final key = RegExp(
      r'<key>NSLocationWhenInUseUsageDescription</key>\s*<string>([^<]*)</string>',
    ).firstMatch(plist);
    expect(key, isNotNull);
    expect(key!.group(1), contains('콜비는 위치를 저장하지 않아요'));
    expect(plist, isNot(contains('NSLocationAlways')));
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android.permission.ACCESS_COARSE_LOCATION'));
    expect(manifest, isNot(contains('ACCESS_FINE_LOCATION')));
    expect(manifest, isNot(contains('ACCESS_BACKGROUND_LOCATION')));
  });

  // SPEC-ROUTINE-001 AC-022 / AC-023 / REQ-023: the notification and url packages sit behind the routines ports.
  test('notification packages stay behind the routines ports', () {
    const scheduler =
        'lib/features/routines/alarms/platform_notification_scheduler.dart';
    const opener = 'lib/features/routines/alarms/platform_url_opener.dart';
    List<String> importing(String prefix) => [
      for (final file in [
        ...dartFiles('lib'),
        ...dartFiles('../packages/kolbi_ui/lib'),
        ...dartFiles('../packages/kolbi_core/lib'),
      ])
        for (final uri in directiveUris(file))
          if (uri.startsWith(prefix)) file,
    ];
    final notifications = importing('package:flutter_local_notifications');
    final timezone = importing('package:timezone');
    final launcher = importing('package:url_launcher');
    expect(notifications, isNotEmpty, reason: 'the scheduler imports it');
    expect(timezone, isNotEmpty, reason: 'the scheduler imports it');
    expect(launcher, isNotEmpty, reason: 'the opener imports it');
    expect(notifications.toSet(), {scheduler});
    expect(timezone.toSet(), {scheduler});
    expect(launcher.toSet(), {opener});

    final inTests = <String>[
      for (final file in dartFiles('test'))
        for (final uri in directiveUris(file))
          if (uri.startsWith('package:flutter_local_notifications') ||
              uri.startsWith('package:url_launcher'))
            file,
    ];
    expect(inTests, isEmpty);

    // REQ-022: web and a missing plugin are reported as unsupported, never thrown.
    final source = File(scheduler).readAsStringSync();
    expect(source, contains('kIsWeb'));
    expect(source, contains('MissingPluginException'));

    // design.md D9.3: the routines feature never uses permission_handler.
    final routinesPermission = <String>[
      for (final file in dartFiles('lib/features/routines'))
        for (final uri in directiveUris(file))
          if (uri.startsWith('package:permission_handler/')) file,
    ];
    expect(routinesPermission, isEmpty);
  });

  // SPEC-SCHED-001 AC-022 / REQ-022: one adapter reads the address book; no test imports the plugin.
  test('only the contacts adapter imports flutter_contacts', () {
    const adapter = 'lib/features/assistant/contacts/platform_contacts.dart';
    final importers = <String>{
      for (final file in [
        ...dartFiles('lib'),
        ...dartFiles('../packages/kolbi_ui/lib'),
        ...dartFiles('../packages/kolbi_core/lib'),
        ...dartFiles('test'),
      ])
        for (final uri in directiveUris(file))
          if (uri.startsWith('package:flutter_contacts')) file,
    };
    expect(importers, {adapter});
    // The platform declarations (plan §B.7): read only, and on iOS the key that also turns on
    // permission_handler's contacts code in the Swift package build (plan §A.3 check 2).
    expect(
      File('ios/Runner/Info.plist').readAsStringSync(),
      contains('<key>NSContactsUsageDescription</key>'),
    );
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android.permission.READ_CONTACTS'));
    expect(manifest, isNot(contains('android.permission.WRITE_CONTACTS')));
    final source = File(adapter).readAsStringSync();
    expect(source, contains('kIsWeb'));
    expect(source, contains('MissingPluginException'));
    // The device list never reaches storage or the network from the adapter.
    for (final banned in [
      'shared_preferences',
      'http',
      'ApiClient',
      'print(',
      'debugPrint',
    ]) {
      expect(source, isNot(contains(banned)), reason: banned);
    }
  });

  // SPEC-ROUTINE-001 AC-019 / REQ-019 (OD-2): roughly-on-time alarms only.
  test('scheduling stays inexact', () {
    final source = File(
      'lib/features/routines/alarms/platform_notification_scheduler.dart',
    ).readAsStringSync();
    expect(source, contains('AndroidScheduleMode.inexactAllowWhileIdle'));
    for (final exact in [
      'AndroidScheduleMode.exact',
      'AndroidScheduleMode.alarmClock',
      'requestExactAlarmsPermission',
    ]) {
      expect(source, isNot(contains(exact)), reason: exact);
    }
  });

  // SPEC-ROUTINE-001 AC-023 / REQ-023: reboot rescheduling, no exact-alarm permission, desugaring on.
  test('platform files declare boot rescheduling without exact alarms', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android.permission.RECEIVE_BOOT_COMPLETED'));
    expect(manifest, contains('ScheduledNotificationReceiver'));
    expect(manifest, contains('ScheduledNotificationBootReceiver'));
    expect(manifest, isNot(contains('SCHEDULE_EXACT_ALARM')));
    expect(manifest, isNot(contains('USE_EXACT_ALARM')));
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('isCoreLibraryDesugaringEnabled = true'));
    expect(gradle, contains('desugar_jdk_libs:2.1.4'));
  });

  // SPEC-CHAT-005 AC-023 / REQ-023 (OD-3): the picker packages sit behind the assistant's attachment port.
  test('the picker packages stay inside the assistant attachments folder', () {
    final found = <String>[
      for (final file in [
        ...dartFiles('lib'),
        ...dartFiles('../packages/kolbi_ui/lib'),
        ...dartFiles('../packages/kolbi_core/lib'),
      ])
        for (final uri in directiveUris(file))
          if (uri.startsWith('package:image_picker') ||
              uri.startsWith('package:file_picker'))
            file,
    ];
    expect(
      found,
      isNotEmpty,
      reason: 'the picker adapter imports the packages',
    );
    expect(
      found.where((f) => !f.startsWith('lib/features/assistant/attachments/')),
      isEmpty,
    );
  });

  test('path_provider stays inside the attachment file store', () {
    final found = <String>[
      for (final file in [
        ...dartFiles('lib'),
        ...dartFiles('../packages/kolbi_ui/lib'),
        ...dartFiles('../packages/kolbi_core/lib'),
      ])
        for (final uri in directiveUris(file))
          if (uri.startsWith('package:path_provider')) file,
    ];
    expect(found, ['lib/core/chat/attachment_files.dart']);
  });

  // Form A: file_picker 13.4.1 picks through the system document picker (android_file_picker 2.2.2 declares
  // no storage permission and never asks), so READ_EXTERNAL_STORAGE is removed on every Android version.
  test('platform files: photo and camera sentences; camera and media permissions removed (form A)', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    for (final key in [
      'NSPhotoLibraryUsageDescription',
      'NSCameraUsageDescription',
    ]) {
      expect(plist, contains('<key>$key</key>'), reason: key);
    }
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(
      manifest,
      contains('xmlns:tools="http://schemas.android.com/tools"'),
    );
    final permissions = RegExp(r'<uses-permission[^>]*>')
        .allMatches(manifest)
        .map((m) => m[0]!)
        .toList();
    for (final p in permissions) {
      if (p.contains('CAMERA') || p.contains('READ_MEDIA_')) {
        expect(p, contains('tools:node="remove"'), reason: p);
      }
    }
    for (final name in ['CAMERA', 'READ_MEDIA_IMAGES', 'READ_MEDIA_VIDEO']) {
      expect(
        permissions.where(
          (p) =>
              p.contains('android.permission.$name"') &&
              p.contains('tools:node="remove"'),
        ),
        hasLength(1),
        reason: name,
      );
    }
    final storage = permissions
        .where((p) => p.contains('READ_EXTERNAL_STORAGE'))
        .toList();
    expect(storage, hasLength(1));
    expect(storage.single, contains('tools:node="remove"'));
    expect(storage.single, isNot(contains('maxSdkVersion')));
  });

  // SPEC-INTG-001 AC-023 / REQ-023: each calendar package sits in its one adapter; the token stays in the Google
  // adapter; no test imports the packages; the review flag is read in one place (AC-024); the new files hold no
  // date or time parsing of text (AC-025).
  test('connection packages, the token and the review flag stay in their one place', () {
    final sources = [
      ...dartFiles('lib'),
      ...dartFiles('../packages/kolbi_ui/lib'),
      ...dartFiles('../packages/kolbi_core/lib'),
    ];
    Set<String> importing(List<String> files, String prefix) => {
      for (final file in files)
        for (final uri in directiveUris(file))
          if (uri.startsWith(prefix)) file,
    };
    expect(importing(sources, 'package:device_calendar_plus'), {
      'lib/features/connections/calendar/device_calendar_adapter.dart',
    });
    expect(importing(sources, 'package:google_sign_in'), {
      'lib/features/connections/calendar/google_calendar_adapter.dart',
    });
    // SPEC-INTG-002 OD-5: msal_auth sits in the one Microsoft sign-in file.
    expect(importing(sources, 'package:msal_auth'), {
      'lib/features/connections/microsoft_auth.dart',
    });
    expect(importing(dartFiles('test'), 'package:msal_auth'), isEmpty);
    expect(
      importing(dartFiles('test'), 'package:device_calendar_plus'),
      isEmpty,
    );
    expect(importing(dartFiles('test'), 'package:google_sign_in'), isEmpty);

    Set<String> containing(List<String> files, String text) => {
      for (final file in files)
        if (File(file).readAsStringSync().contains(text)) file,
    };
    expect(containing(dartFiles('lib'), 'accessToken'), {
      'lib/features/connections/calendar/google_calendar_adapter.dart',
      // SPEC-INTG-002 REQ-003: the one line that hands the Microsoft token to a Graph adapter.
      'lib/features/connections/microsoft_auth.dart',
    });
    expect(containing(sources, 'KOLBI_FAKE_CONNECTIONS'), {
      'lib/shell/connections.dart',
    });

    const newFiles = [
      'lib/features/connections',
      'lib/shell/connections.dart',
      'lib/shell/connections_list.dart',
      'lib/shell/fake_connections_banner.dart',
      '../packages/kolbi_core/lib/src/connections',
    ];
    final parsing = <String>[
      for (final root in newFiles)
        for (final file in root.endsWith('.dart') ? [root] : dartFiles(root))
          if (File(file).readAsStringSync().contains('RegExp(')) file,
    ];
    expect(parsing, isEmpty);
  });

  test('platform files declare the calendar permissions', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    for (final key in [
      'NSCalendarsUsageDescription',
      'NSCalendarsFullAccessUsageDescription',
    ]) {
      expect(plist, contains('<key>$key</key>'), reason: key);
    }
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android.permission.READ_CALENDAR'));
    expect(manifest, contains('android.permission.WRITE_CALENDAR'));
  });

  // SPEC-CHAT-003 AC-001 (g): the floating tab pill sits over the branch navigators, so every bottom sheet opens on
  // the root navigator (its scrim covers the pill); dialogs keep their root default; no non-modal sheets.
  test(
    'every bottom sheet opens on the root navigator (SPEC-CHAT-003 AC-001 (g))',
    () {
      final call = RegExp(
        r'\b(showModalBottomSheet|showDialog|showDatePicker|showTimePicker|showBottomSheet)\s*(?:<[^>]*>)?\(',
      );
      var sheets = 0;
      for (final file in dartFiles('lib')) {
        final text = File(file).readAsStringSync();
        for (final match in call.allMatches(text)) {
          // The argument list up to its closing parenthesis.
          var depth = 1;
          var i = match.end;
          while (depth > 0 && i < text.length) {
            final c = text[i++];
            if (c == '(') depth++;
            if (c == ')') depth--;
          }
          final args = text.substring(match.end, i);
          final name = match.group(1)!;
          final where = '$file: $name';
          expect(name, isNot('showBottomSheet'), reason: where);
          if (name == 'showModalBottomSheet') {
            sheets++;
            expect(args, contains('useRootNavigator: true'), reason: where);
          } else {
            expect(
              args,
              isNot(contains('useRootNavigator: false')),
              reason: where,
            );
          }
        }
      }
      expect(sheets, greaterThanOrEqualTo(17));
    },
  );

  // SPEC-CHAT-003 AC-023 (REQ-023): the chips and the result block read no words. Meaning comes from the server's
  // nextActions and appointment; follow_up.dart's outgoing-text masks are a privacy gate and not checked here.
  test('the chip chooser and the result block hold no text rules (SPEC-CHAT-003 AC-023)', () {
    for (final path in [
      '../packages/kolbi_core/lib/src/chat/follow_up_chips.dart',
      'lib/features/calls/presentation/chat/task_result_block.dart',
    ]) {
      final code = File(path)
          .readAsLinesSync()
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
      expect(code, isNot(contains('RegExp(')), reason: path);
      // The one `.contains(` allowed is the index set of the chips the server paired with to-dos.
      final receivers = RegExp(r'(\w+)\.contains\(')
          .allMatches(code)
          .map((m) => m[1])
          .toSet();
      expect(receivers.difference({'paired'}), isEmpty, reason: path);
      for (final word in ['startsWith(', 'endsWith(', 'indexOf(', 'split(']) {
        expect(code, isNot(contains(word)), reason: '$path $word');
      }
    }
  });

  // SPEC-INTENT-001 plan §B.7: the intent branch, its chips, the answer block and the intake context read no words;
  // the meaning is the server AI's (AI-first rule, 12 §1.2).
  test('the intent branch, chips, answer block and context hold no text rules (SPEC-INTENT-001)', () {
    for (final path in [
      'lib/features/assistant/intent_router.dart',
      'lib/features/assistant/clarify_chips.dart',
      'lib/features/assistant/lookup_answer_block.dart',
      '../packages/kolbi_core/lib/src/chat/chat_context.dart',
      // SPEC-SRV-002: the in-call sentences carry no text rules either.
      'lib/features/assistant/in_call_chips.dart',
    ]) {
      final code = File(path)
          .readAsLinesSync()
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
      expect(code, isNot(contains('RegExp(')), reason: path);
      expect(
        RegExp(r'(\w+)\.contains\(').hasMatch(code),
        isFalse,
        reason: path,
      );
      for (final word in ['startsWith(', 'endsWith(', 'indexOf(', 'split(']) {
        expect(code, isNot(contains(word)), reason: '$path $word');
      }
    }
  });
}
