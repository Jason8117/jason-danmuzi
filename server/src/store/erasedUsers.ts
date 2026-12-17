// SPEC-AUTH-001 design.md §7.1 step 5: the users whose records were erased, and their runs. Memory only: a save that
// comes late (a summary, a web read, an evidence file) is refused by the store that would write it. A restart ends
// that work too, and a user id is never given out again.

export class ErasedUsers {
  private readonly users = new Set<string>();
  private readonly runs = new Set<string>();

  markUser(userId: string): void {
    this.users.add(userId);
  }

  markRun(runId: string): void {
    this.runs.add(runId);
  }

  hasUser(userId: string | undefined): boolean {
    return userId !== undefined && this.users.has(userId);
  }

  hasRun(runId: string): boolean {
    return this.runs.has(runId);
  }
}
