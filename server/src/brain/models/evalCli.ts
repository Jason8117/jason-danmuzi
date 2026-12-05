import { fileURLToPath } from "node:url";
import { EVAL_TASKS, type EvalTask, formatScores, runLive, runOffline } from "./eval.js";
import { PROMPT_IDS, PromptLoadError, loadPromptSet } from "../promptFiles.js";
import { parseRouteValue } from "./routes.js";

/**
 * `npm run eval -- --offline` scores the recorded answers in server/eval/recorded/synthetic with no network.
 * `npm run eval -- --live --task <task> --route <provider:model,…>` is for the owner only: it calls real providers
 * with the keys in the environment and saves their answers under server/eval/recorded/<provider>-<model>/.
 * `npm run eval -- --check-prompts [--prompts <dir>]` only checks the prompt files (SPEC-PROMPT-001 REQ-016): no model,
 * no network; exit 0 with the tags, or 1 with one `<file>: <reason>` line per problem. Run it before restarting a server.
 */
const USAGE = `usage: npm run eval -- --offline [--task <${EVAL_TASKS.join("|")}>]
       npm run eval -- --live --task <task> --route <provider:model,...>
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

export async function main(args: string[], env: NodeJS.ProcessEnv, out: (line: string) => void): Promise<number> {
  if (args.includes("--check-prompts")) {
    const dir = flag(args, "--prompts");
    if (args.includes("--prompts") && (!dir || dir.startsWith("--"))) {
      out(USAGE);
      return 2;
    }
    return checkPrompts(dir, out);
  }
  const evalDir = fileURLToPath(new URL("../../../eval/", import.meta.url));
  const task = flag(args, "--task");
  if (task !== undefined && !(EVAL_TASKS as readonly string[]).includes(task)) {
    out(USAGE);
    return 2;
  }
  if (args.includes("--offline")) {
    out(formatScores(await runOffline(evalDir, task ? [task as EvalTask] : EVAL_TASKS)));
    return 0;
  }
  if (args.includes("--live")) {
    const route = flag(args, "--route");
    if (!task || !route) {
      out(USAGE);
      return 2;
    }
    const scores = await runLive({ evalDir, task: task as EvalTask, route: parseRouteValue("--route", route), env, out });
    out(formatScores(scores));
    return 0;
  }
  out(USAGE);
  return 2;
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  process.exitCode = await main(process.argv.slice(2), process.env, (line) => console.log(line));
}
