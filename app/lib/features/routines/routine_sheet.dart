import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'notification_consent_sheet.dart';
import 'routine_form_fields.dart';

export 'routine_form_fields.dart'
    show routineTimePickerProvider, RoutineTimePicker;

const _savedToast = '업무의 반복에 넣었어요';

/// SCR-H06 over the current screen (REQ-016): empty from the tasks tab, filled from the assistant ([draft]),
/// or the values of [editing] from the routine detail. Returns the saved routine, or null when closed.
Future<Routine?> showRoutineSheet(
  BuildContext context, {
  RoutineDraft? draft,
  Routine? editing,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final saved = await showModalBottomSheet<Routine>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => RoutineSheet(draft: draft, editing: editing),
  );
  if (saved == null) return null;
  if (editing == null) {
    messenger.showSnackBar(const SnackBar(content: Text(_savedToast)));
    if (context.mounted) await afterRoutineCreated(context);
  }
  return saved;
}

/// The sheet around [RoutineForm]; it pops with the saved routine.
class RoutineSheet extends StatelessWidget {
  const RoutineSheet({super.key, this.draft, this.editing});

  final RoutineDraft? draft;
  final Routine? editing;

  @override
  Widget build(BuildContext context) => Padding(
    key: const Key('routine-sheet'),
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: RoutineForm(
      title: draft?.title,
      schedule: draft?.schedule,
      openUrl: draft?.openUrl,
      editing: editing,
      onSaved: (saved) => Navigator.of(context).pop(saved),
    ),
  );
}
