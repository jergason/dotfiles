import { execFile } from "node:child_process";
import { homedir } from "node:os";
import { join } from "node:path";
import { promisify } from "node:util";
import { cliCommand, defineCli, type BbPluginApi, type ExperimentalPluginProviderEnvContext } from "@get-bb/plugin-sdk";

const run = promisify(execFile);
const rules = join(homedir(), "code/dotfiles/ai/ai_account.zsh");

async function checkoutPath(bb: BbPluginApi, { threadId, projectId, hostId }: ExperimentalPluginProviderEnvContext) {
  if (threadId) {
    const thread = await bb.sdk.threads.get({ threadId, include: "environment" });
    if ("environment" in thread && thread.environment?.hostId === hostId && thread.environment.path) {
      return thread.environment.path;
    }
  }
  if (projectId) {
    const project = await bb.sdk.projects.get({ projectId });
    return project.sources.find(source => source.hostId === hostId)?.path;
  }
}

export default function register(bb: BbPluginApi) {
  async function accountEnv(context: ExperimentalPluginProviderEnvContext) {
    if (!context.projectId && !context.threadId) return [];
    // Files and logins belong to the Mac running this plugin.
    if (context.hostId !== (await bb.sdk.system.config()).primaryHostId) return [];
    const checkout = await checkoutPath(bb, context);
    if (!checkout) return [];

    const { stdout } = await run("/bin/zsh", [
      "-fc", 'source "$1" && _ai_account_for_dir "$2"', "bb-ai-accounts", rules, checkout,
    ], { timeout: 2000 });
    const account = stdout.trim();
    if (account !== "work" && account !== "personal") throw new Error("Unexpected account from ai_account.zsh");
    const suffix = account === "work" ? "-work" : "";
    const reason = `ai_account.zsh selected ${account}`;
    bb.log.debug(`${reason} for ${checkout}`);
    return [
      { name: "CODEX_HOME", value: join(homedir(), ".codex" + suffix), reason },
      { name: "CLAUDE_CONFIG_DIR", value: join(homedir(), ".claude" + suffix), reason },
    ];
  }

  bb.providers.experimental_contributeEnv("codex", accountEnv);
  bb.providers.experimental_contributeEnv("claude-code", accountEnv);

  bb.cli.register(defineCli({
    name: "ai-accounts",
    summary: "Show the login directories BB selects on this Mac.",
    commands: {},
    root: cliCommand({
      summary: "Check this thread or a project's default checkout.",
      options: { project: { type: "string", description: "BB project ID" } },
      async run({ options }, current) {
        const { primaryHostId: hostId } = await bb.sdk.system.config();
        const projectId = options.project ?? current.projectId ?? null;
        const threadId = options.project ? null : current.threadId ?? null;
        if (!hostId || (!projectId && !threadId)) {
          return { exitCode: 1, stderr: "Run in a BB thread or pass --project <id>." };
        }
        const entries = await accountEnv({ projectId, threadId, hostId });
        if (!entries.length) return { exitCode: 1, stderr: "No checkout on this Mac." };
        return { exitCode: 0, stdout: entries.map(({ name, value }) => `${name}=${value}`).join("\n") + "\n" };
      },
    }),
  }));
}
