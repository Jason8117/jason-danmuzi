import { existsSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { CompareRefused, EVAL_TASKS, type EvalTask, compareRecorded, formatCompare, formatScores, recordedDir, runLive, runOffline, taskFile } from "./eval.js";
import { PROMPT_IDS, PromptLoadError, loadPromptSet, type PromptSet } from "../promptFiles.js";
import { parseRouteValue } from "./routes.js";

/**
 * `npm run eval -- --offline` scores the recorded answers in server/eval/recorded/synthetic with no network.
 * `npm run eval -- --live --task <task> --route <provider:model,…>` is for the owner only: it calls real providers
 * with the keys in the environment and saves their answers under server/eval/recorded/<provider>-<model>/.
 * `npm run eval -- --check-prompts [--prompts <dir>]` only checks the prompt files (SPEC-PROMPT-001 REQ-016): no model,
 * no network; exit 0 with the tags, or 1 with one `<file>: <reason>` line per problem. Run it before restarting a server.
 */
const USAGE = `usage: npm run eval -- --offline [--task <${EVAL_TASKS.join("|")}>] [--prompts <dir>] [--recorded <name|path>]
       npm run eval -- --live --task <task> --route <provider:model,...> [--prompts <dir>] [--runs <n> (call, agent_inject and mail_read default 3, intent, agent_plan and web_compare default 1)] [--mail-connected <true|false> (intent only)] [--flag-variant (intent and agent tasks)]
       npm run eval -- --compare <recordedA> <recordedB> --task <task>
       npm run eval -- --check-prompts [--prompts <dir>]`;

function flag(args: string[], name: string): string | undefined {
  const at = args.indexOf(name);
  return at === -1 ? undefined : args[at + 1];
}

/** REQ-016: the start-up check alone, on the bundled files plus an optional override folder. */
export function checkPrompts(overrideDir: string | undefined, out: (line: string) => void): number {
  try {
    const set = loadPromptSet({ overrideDir });
    const tags = set.tags();
    for (const id of PROMPT_IDS) out(`${tags[id]}${set.overrides.includes(id) ? "  (override)" : ""}`);
    out(`fixed8 ${set.fixed8}`);
    out(`set8 ${set.setHash8}`);
    out(`prompts ok: ${PROMPT_IDS.length} files`);
    return 0;
  } catch (error) {
    for (const line of error instanceof PromptLoadError ? error.lines : [(error as Error).message]) out(line);
    out("prompts invalid");
    return 1;
  }
}

/** `--prompts <dir>`: undefined when absent, null when the flag has no folder after it. */
function promptsFlag(args: string[]): string | undefined | null {
  if (!args.includes("--prompts")) return undefined;
  const dir = flag(args, "--prompts");
  return !dir || dir.startsWith("--") ? null : dir;
}

export async function main(args: string[], env: NodeJS.ProcessEnv, out: (line: string) => void): Promise<number> {
  const evalDir = fileURLToPath(new URL("../../../eval/", import.meta.url));
  const task = flag(args, "--task");
  if (task !== undefined && !(EVAL_TASKS as readonly string[]).includes(task)) {
    out(USAGE);
    return 2;
  }
  if (args.includes("--compare")) {
    const at = args.indexOf("--compare");
    const [a, b] = [args[at + 1], args[at + 2]];
    if (!a || !b || a.startsWith("--") || b.startsWith("--") || !task) {
      out(USAGE);
      return 2;
    }
    try {
      out(formatCompare(await compareRecorded(evalDir, task as EvalTask, a, b)));
    } catch (error) {
      if (!(error instanceof CompareRefused)) throw error;
      out(`compare refused: ${error.message}`);
      return 1;
    }
    return 0;
  }
  if (args.includes("--check-prompts")) {
    const dir = flag(args, "--prompts");
    if (args.includes("--prompts") && (!dir || dir.startsWith("--"))) {
      out(USAGE);
      return 2;
    }
    return checkPrompts(dir, out);
  }
  // REQ-016: another prompt set for --offline (tags only) and --live, with the same checks as PROMPTS_DIR.
  const promptsDir = promptsFlag(args);
  if (promptsDir === null) {
    out(USAGE);
    return 2;
  }
  let prompts: PromptSet;
  try {
    prompts = loadPromptSet({ overrideDir: promptsDir });
  } catch (error) {
    for (const line of error instanceof PromptLoadError ? error.lines : [(error as Error).message]) out(line);
    out("prompts invalid");
    return 1;
  }
  if (args.includes("--offline")) {
    // --recorded re-scores a saved run (e.g. a --live folder) with the current grader; the record is only read.
    const recorded = flag(args, "--recorded");
    if (args.includes("--recorded") && (!recorded || recorded.startsWith("--"))) {
      out(USAGE);
      return 2;
    }
    const name = recorded ?? "synthetic";
    // A saved live run holds only the tasks that were run; without --task, score those.
    const tasks = task ? [task as EvalTask] : EVAL_TASKS.filter((t) => [taskFile(t), t].some((file) => existsSync(join(recordedDir(evalDir, name), `${file}.jsonl`))));
    out(formatScores(await runOffline(evalDir, tasks, name, prompts)));
    return 0;
  }
  if (args.includes("--live")) {
    const route = flag(args, "--route");
    if (!task || !route) {
      out(USAGE);
      return 2;
    }
    const runsText = flag(args, "--runs");
    const runs = runsText === undefined ? undefined : Number(runsText);
    if (runs !== undefined && (!Number.isInteger(runs) || runs < 1 || runs > 10)) {
      out(USAGE);
      return 2;
    }
    // SPEC-INTG-002 plan §D.2 (라): the base intent rows measured with mailConnected true and false.
    const mailText = args.includes("--mail-connected") ? flag(args, "--mail-connected") : undefined;
    if (args.includes("--mail-connected") && (task !== "intent" || (mailText !== "true" && mailText !== "false"))) {
      out(USAGE);
      return 2;
    }
    const mailConnected = mailText === undefined ? undefined : mailText === "true";
    // SPEC-MEM-001 acceptance (마): the older rows measured with an empty context and the new flags on.
    const flagVariant = args.includes("--flag-variant");
    if (flagVariant && !["intent", "agent_plan", "agent_inject", "web_compare"].includes(task)) {
      out(USAGE);
      return 2;
    }
    const scores = await runLive({ evalDir, task: task as EvalTask, route: parseRouteValue("--route", route), env, out, prompts, runs, mailConnected, ...(flagVariant && { flagVariant }) });
    out(`prompts set8 ${prompts.setHash8}${prompts.overrides.length ? ` (override: ${prompts.overrides.join(", ")})` : ""}`);
    out(formatScores(scores));
    return 0;
  }
  out(USAGE);
  return 2;
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  process.exitCode = await main(process.argv.slice(2), process.env, (line) => console.log(line));
}
