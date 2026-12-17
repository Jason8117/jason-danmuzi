import { existsSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { parseArgs } from "node:util";
import { evidenceDirs, loadConfig } from "../../config.js";
import type { Logger } from "../../logger.js";
import { type Movable, moveWithEvidence, readMovable } from "./moveRecords.js";

// SPEC-AUTH-001 AC-014 c: `npm run move-records` prints counts only; `-- --apply --user <account id>` moves. It reads
// the same settings as the server (DATA_FILE, RUNS_FILE, ROUTINES_FILE, DATABASE_FILE, TERMS_VERSION, PRIVACY_VERSION).

const TABLES = ["tasks", "runs", "routines"] as const;

function countLine(table: (typeof TABLES)[number], movable: Movable): string {
  const { records, unfinished, otherOwner } = movable[table];
  const parts = [`${records.length} to move`];
  if (unfinished > 0) parts.push(`${unfinished} unfinished (not moved)`);
  if (otherOwner > 0) parts.push(`${otherOwner} of another owner (not moved)`);
  return `${table}: ${parts.join(", ")}`;
}

export async function main(args: string[], env: NodeJS.ProcessEnv, out: (line: string) => void): Promise<number> {
  // Counts and codes only, as everywhere: no names, numbers or requests.
  const tell = (obj: object, msg: string) => out(`${msg} ${JSON.stringify(obj)}`);
  const logger: Logger = { info: () => {}, warn: tell, error: tell };
  try {
    const { values } = parseArgs({ args, options: { apply: { type: "boolean", default: false }, user: { type: "string" } } });
    const config = loadConfig(env);
    const files = { DATA_FILE: config.DATA_FILE, RUNS_FILE: config.runsFile, ROUTINES_FILE: config.routinesFile };
    const missing = Object.entries(files).filter(([, path]) => !existsSync(path));
    if (missing.length === Object.keys(files).length) {
      throw new Error("No records file was found; check DATA_FILE and the folder this command runs in");
    }
    for (const [name] of missing) out(`${name}: not found, counted as no records`);
    const movable = await readMovable(config, logger);
    for (const table of TABLES) out(countLine(table, movable));
    if (!values.apply) {
      out("Nothing was moved. Add --apply --user <account id> to move them.");
      return 0;
    }
    if (!values.user) throw new Error("--apply needs --user <account id>");
    const dirs = evidenceDirs(config.runsFile, config.databaseFile);
    const { moved, evidenceFiles } = await moveWithEvidence(values.user, movable, config.databaseFile, config.consentVersions, logger, {
      from: dirs.static,
      to: dirs.accounts,
    });
    for (const table of TABLES) out(`${table}: ${moved[table].moved} moved, ${moved[table].skipped} skipped (moved before)`);
    out(`evidence: ${evidenceFiles} files copied`);
    return 0;
  } catch (error) {
    // A JSON error quotes the file, which holds names and numbers.
    const reason = error instanceof SyntaxError ? "a records file is not valid JSON" : (error as Error).message;
    out(`Stopped, nothing was moved: ${reason}`);
    return 1;
  }
}

if (process.argv[1] !== undefined && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = await main(process.argv.slice(2), process.env, (line) => console.log(line));
}
