// SPEC-AGENT-001 REQ-001 (AC-001c): the restart order index.ts runs before listen(). CallService recovery first (it
// hangs up calls a previous process left and leaves awaiting_approval tasks); then run recovery, which marks
// interrupted runs and cancels the call tasks those runs made.
export async function recoverAfterRestart(deps: {
  calls: { recoverInterruptedTasks(): Promise<void> };
  runs?: { recover(): Promise<void> };
}): Promise<void> {
  await deps.calls.recoverInterruptedTasks();
  await deps.runs?.recover();
}
