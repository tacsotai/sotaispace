# sotaispace

sotaispace is a workspace that moves your projects forward every day.

- It runs on a schedule, every day at 3:00 by default, and a project progresses through issue operations alone.
- You do not need to look inside the workspace, but you are welcome to.

> **Status:** Early stage. The scheduled run is in place but has seen little real use. Try it on a small project first.

## Concept

You write an issue and label it `approve`. At the next run, sotaispace picks it up: it investigates, proposes the work as new issues, builds what you approve, tests it on staging, opens a pull request, and reports on production. You read the results, merge, and decide what comes next.

The work goes through three phases, [inception](WORKFLOW.md#inception), [construction](WORKFLOW.md#construction), and [operation](WORKFLOW.md#operation), inspired by [AI-DLC](https://awslabs.github.io/aidlc-workflows/).

Nobody can see everything a project needs. So before anything is built, sotaispace looks at your request from the technical, marketing, legal, finance, and operations side, and checks it against the other projects in your workspace.

sotaispace is not an agent itself. It runs the ones you choose, such as Claude Code, or OpenCode with models on your own machines, with the rules in [.sotai/](.sotai/AGENTS.md). Like `.claude/`, that folder only holds rules, settings, and scripts.

## Workflow

```mermaid
%%{init: {'sequence': {'mirrorActors': false}}}%%
sequenceDiagram

actor d as Developer
box rgb(220, 252, 231) sotaispace
  participant s as Agent
  participant a as Repo A
end

actor A as Remote Repo A

d->>A: clone
A-->>a:
d->>A: create an issue for example "Create README.md"  with "inception" label
d->>a: create, commit, and push README.md
a-->>A:

d->>A: label "approve" to the issue
loop 3:00 daily by default
  note over d,A: Inception
  note over d,A: Construction
  note over d,A: Operation
end
d->>A: review and merge pull requests
d->>A: create and fix issues & label "approve"
```

[WORKFLOW.md](WORKFLOW.md) shows each phase in detail.

## Getting started

You need macOS or Linux, `git`, an agent that can run unattended, and the command of your [Git service](#git-services), logged in. For GitHub that is [`gh`](https://cli.github.com/).

1. Clone sotaispace and install the schedule.

   ```bash
   git clone https://github.com/tacsotai/sotaispace.git
   cd sotaispace
   .sotai/bin/install.sh
   ```

   This creates `.sotai/config.env` and prints a notification topic. Subscribe to it in the [ntfy](https://ntfy.sh/) app, or [choose another way](#notifications).

2. Add a project. This clones it into the workspace and creates the three labels in its repository.

   ```bash
   .sotai/bin/add.sh <owner>/<repo>      # GitHub
   .sotai/bin/add.sh <repository URL>    # any service
   ```

3. Open an issue in the project, and label it `inception` and `approve`.

   If the project has no `AGENTS.md`, the first construction issue adds one from [the template](.sotai/templates/AGENTS.md). Check how it builds and deploys the project before you merge it.

To start without waiting for the schedule, run `.sotai/bin/run.sh`. With `--dry-run` it only shows what it would do. To remove the schedule, run `.sotai/bin/uninstall.sh`.

## Schedule

A run starts every day at 3:00 in the time zone of the machine. Change it in `.sotai/config.env`:

```bash
TIMEZONE="Asia/Tokyo"   # empty: the time zone of the machine
RUN_AT="03:00"
RUN_EVERY="24h"         # such as 6h, 1h, 10m, or 1m, the shortest
```

- A change takes effect within a minute. `.sotai/bin/schedule.sh --show` checks the settings and prints the next start.
- If the machine was asleep or off, or another run was still going, it starts as soon as it can.
- With `1m`, sotaispace picks up an issue about a minute after you label it `approve`. Runs never overlap: while it is building something, the next issue waits.
- Short intervals call your Git service often, and its limit is shared with everything else you do there. With many projects, use `5m` or more.
- Work that stopped with an error, such as a usage limit, is tried again after an hour at the earliest. To retry at once, run `.sotai/bin/run.sh`.
- The report on production comes once a day, at the first run of the day.

## Models

Use a cloud agent, one local model, or several machines of different strength. List them in `.sotai/config.env`, and choose the order for each phase:

```bash
model machine1 step http://127.0.0.1:11434/api/tags opencode run --auto --model machine1/qwen3.6:35b-a3b
model machine2 step http://127.0.0.1:11435/api/tags opencode run --auto --model machine2/qwen3.8:latest

INCEPTION_MODELS="machine2 machine1"
CONSTRUCTION_MODELS="machine1 machine2"
OPERATION_MODELS="machine1"
```

- **`whole` or `step`:** a strong model handles an issue in one session (`whole`). A small one makes a checklist and handles one item per session (`step`).
- **Handing over:** a model that does not respond is skipped. One that stops making progress hands its branch and notes to the next. When the last one is stuck too, the issue comes back to you.
- **Waiting:** when a model that could still do the work is away, the issue keeps `approve` and waits for it.
- **Set hours:** `hours claude "22:00-07:00" "00:00-24:00"` uses a model only at night on workdays and all day on free days, such as a paid service that you use yourself during the day. Outside its hours, it is skipped like a model that does not respond. A session that is running then still finishes. `FREE_DAYS`, `HOLIDAYS`, and the dates in `.sotai/holidays.txt` say which days are free, as for a lending machine below.
- **One machine:** define one model and name it in all three phases.
- **Staying local:** list only local models, and no code goes to a cloud model. Your Git service, notifications, and web searches still use the internet.

For local models, start from [.sotai/templates/opencode.json](.sotai/templates/opencode.json), and give Ollama a context length of at least 32768, or the agent loses its instructions.

### Looking up facts

Models, small ones above all, state things that are not true: a service the README never chose, an option that does not exist. sotaispace works against that in two ways.

**MCP servers** give the agent current documentation. Local models get them from [.sotai/templates/opencode.json](.sotai/templates/opencode.json), written for OpenCode 2, and Claude Code from [.sotai/mcp.json](.sotai/mcp.json):

| Server | What it looks up | In the template |
|---|---|---|
| [Context7](https://context7.com/) | Libraries and frameworks | on |
| [Exa](https://exa.ai/) | The web | on |
| [Cloudflare](https://developers.cloudflare.com/agents/model-context-protocol/mcp-servers-for-cloudflare/), [Microsoft Learn](https://learn.microsoft.com/training/support/mcp), [AWS](https://awslabs.github.io/mcp/servers/aws-knowledge-mcp-server) | Their own documentation | off |

- They work without an account, within limits. Turn on only those your projects need, by removing `"disabled": true`: each one takes up context.
- `opencode mcp list` shows whether they are connected.
- Searches go to these companies. The agent is told to keep private code and names out of them, but nothing enforces that. Remove the servers if that is not acceptable.

**A check** compares every construction issue with the facts before the inception phase can end. Each claim needs a source with its exact words, and `.sotai/bin/check.sh` opens the file or the page and looks for them. It also checks the dependencies and the issue numbers. An error goes back to the agent. What the check cannot decide, such as a product your project does not name, is listed in a comment on the inception issue: read it before you approve. The check confirms that a source says the words, not that the conclusion is right. That stays with you.

### Reading and writing on the Git service

Small models understand an issue once they see it, but they remember tools such as `gh` only vaguely. One took a mistyped command for "there are no comments". So the prompt gives every agent a short list of commands from `.sotai/bin/hub.sh`, the same for every Git service, such as `issue 3`, `pr 11`, and `answer <file>`. Each one reads everything at once, says plainly when it could not, and checks what a program can check. Merging and approving are not among them. This costs a few lines of context, where an MCP server for the service costs thousands.

### Judging progress

sotaispace takes a new commit or a change in the checklist as progress. That misses empty commits, and steps checked off without work. A small model such as `tev1:4b` can judge each session of a `step` model instead. Set `JUDGE_MODE` in `.sotai/config.env`:

1. Start with `log`. It changes nothing, and writes each verdict next to what the commits and the checklist say: `.sotai/work/<project>/construction-<number>/judge.log`.
2. When the verdicts match what really happened, switch to `act`. Work that goes nowhere is then handed over sooner.

The judge never decides that work is finished. For that, sotaispace checks that the pull request or the closing comment exists. After a request for a change, it also checks that everything is pushed and that the agent answered; then the work is done, even when the agent forgets to say so.

### Lending a machine

Another machine, such as a laptop, can lend its model to the main machine without staying on:

1. Clone sotaispace on it too, and make sure it can log in to the main machine with an SSH key.
2. Run `.sotai/lend/install.sh`, fill in `.sotai/lend/lend.env`, and run it again.

It only connects out, over an SSH tunnel, and opens no port of its own. It starts Ollama, or another server such as `llama-server` named in `lend.env`, when it is not running, and stops what it started. To stop lending, run `.sotai/lend/install.sh --remove`. `LEND_MODE` in `lend.env` chooses one of two ways:

- **`waiting`:** a stand-in. Every five minutes, it asks the main machine whether work is waiting for it, because the model named before it did not respond or stopped with an error. If so, it connects and lets that work run.
- **`times`:** during set hours, such as nights and weekends when its owner does not use it. It stays connected and starts a run every five minutes, unless one is going on. Name it first, as in `CONSTRUCTION_MODELS="machine2 machine1"`, and it does the work during its hours, while the main machine does it the rest of the time. When its hours end, the session it runs finishes, the next one goes to the main machine, which continues from the plan, and it disconnects.

The hours are set in `lend.env`, in that machine's time zone:

```bash
LEND_MODE="times"
FREE_DAYS="Sat Sun"
WORKDAY_HOURS="19:00-08:00"   # the early morning and the evening
FREE_DAY_HOURS="00:00-24:00"
HOLIDAYS="free"               # or "work"
```

Public holidays and days off go in `.sotai/lend/holidays.txt` on that machine, one date such as `2027-01-01` per line. `HOLIDAYS` says whether they count as free days or workdays. No calendar service is needed. Either way, only one run goes on at a time: a run that the lender starts and one that the main machine's schedule starts never overlap.

## Git services

sotaispace recognizes the service from each project's `origin`, so one workspace can mix them.

| Service | What you need |
|---|---|
| GitHub | [`gh`](https://cli.github.com/) |
| GitLab | [`glab`](https://gitlab.com/gitlab-org/cli) and `jq`. New: not yet tried on a real project |
| Others | A few small files, described in [.sotai/services/](.sotai/services/README.md) |

For a server of your own, add a line such as `git_service git.example.com gitlab` to `.sotai/config.env`. On GitLab, read "merge request" wherever this page says "pull request".

## Notifications

Notifications go through [ntfy](https://ntfy.sh/) by default. Any command that reads a line of text can take its place, or run next to it. Set it in `.sotai/config.env`:

```bash
notifier ntfy
notifier mail -s sotaispace you@example.com
```

The example settings also show Slack. Without a `notifier` line, nothing is sent.

## Labels

Labels are the only commands.

| Label | Meaning |
|---|---|
| `inception` | An idea or a request to investigate and split into construction issues |
| `construction` | Work to build, test on staging, and deliver as a pull request |
| `approve` | Go ahead with this issue |

- sotaispace works on an issue only when it is labeled `approve` and was opened by an owner, member, or collaborator of the repository.
- Construction work arrives as a pull request. Merge it, and its issue closes.
- To have a pull request changed, comment on it and label its issue `approve` again. sotaispace hands the agent everything that owners, members, and collaborators wrote on it. If the agent says it is done without a new commit or an answer on the pull request, sotaispace does not believe it, and the issue comes back to you.
- A correction that will hold next time goes into the project's `AGENTS.md`, in the same pull request, so you do not have to repeat it.
- sotaispace removes `approve` from a construction issue when its pull request is ready, and from any issue it cannot finish. In that case it comments on what it needs. Answer, and label the issue `approve` again.
- A construction issue that depends on others waits until they are closed, and keeps its `approve` label.
- To drop something, close the issue.

## Structure

```
sotaispace/
├── .sotai/
│   ├── AGENTS.md            # rules for the agent in every phase
│   ├── inception.md         # rules for each phase
│   ├── construction.md
│   ├── operation.md
│   ├── steps.md             # how small models work, one step at a time
│   ├── skills/              # know-how the rules call for: review, tests, security, ...
│   ├── hooks/               # refuse what the rules forbid
│   ├── config.example.env   # settings; your copy is config.env
│   ├── mcp.json             # MCP servers for Claude Code
│   ├── bin/                 # run, schedule, check, add, install, uninstall
│   ├── services/            # GitHub, GitLab, and how to add another
│   ├── lend/                # lend another machine's model
│   ├── templates/           # AGENTS.md for your project, test-cases.yaml, opencode.json
│   └── work/                # test cases, reports, and agent logs (not committed)
├── WORKFLOW.md              # each phase in detail
├── AGENTS.md                # rules for developing sotaispace itself
├── repo-a/                  # your projects, each its own git repository
└── repo-b/
```

The schedule, the models, Git services, and notifications are set in `.sotai/config.env`. All project state lives on the issues and pull requests, so you can stop sotaispace at any time and it picks up where it left off.

## Safety

- **You merge, and you release.** sotaispace pushes only to its own `sotai/<issue number>` branches and deploys only to staging, before you review the pull request.
- It is told never to merge, push to the default branch, add `approve` itself, change production, or force-push. [Hooks](.sotai/hooks/README.md) refuse what a program can check, including pushes that contain what looks like a secret. They catch mistakes; they are not a sandbox. Protect the default branch, give the machine only the credentials the agent may use, and a read-only account for production.
- It skips a project whose clone has local changes, so your own work there is left alone. Only leftovers on its own `sotai/` branches are put aside, with `git stash`.
- Pull requests share one staging environment, so staging shows the one that was deployed last.
- Legal, tax, and similar findings are drafts. Have a qualified professional review them.

## Contributing

No workspace can anticipate every project. When yours hits a gap, open an issue that describes what it needed, then send a pull request. Please write in English, so contributors around the world can follow.

sotaispace is released under the [MIT](LICENSE) license.
