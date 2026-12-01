import { fileURLToPath } from "node:url";
import { EVAL_TASKS, type EvalTask, formatScores, runLive, runOffline } from "./eval.js";
import { parseRouteValue } from "./routes.js";

/**
 * `npm run eval -- --offline` scores the recorded answers in server/eval/recorded/synthetic with no network.
 * `npm run eval -- --live --task <task> --route <provider:model,…>` is for the owner only: it calls real providers
 * with the keys in the environment and saves their answers under server/eval/recorded/<provider>-<model>/.
 */
const USAGE = `usage: npm run eval -- --offline [--task <${EVAL_TASKS.join("|")}>]
       npm run eval -- --live --task <task> --route <provider:model,...>`;

function flag(args: string[], name: string): string | undefined {
  const at = args.indexOf(name);
  return at === -1 ? undefined : args[at + 1];
}

export async function main(args: string[], env: NodeJS.ProcessEnv, out: (line: string) => void): Promise<number> {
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
