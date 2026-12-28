# sotaispace

sotaispace is a workspace that moves your projects forward every day.

- It works around the clock, whenever there is something to do, and a project progresses through issue operations alone.
- You do not need to look inside the workspace, but you are welcome to.

> **Status:** Early stage. The scheduled run is in place but has seen little real use. Try it on a small project first.

## Concept

You write an issue and label it `approve`. Within minutes, unless its models are busy, sotaispace picks it up: it investigates, writes down what to build, builds it, tests it on staging, checks the result against your request, corrects it, and hands you one pull request. Larger work is split into several issues first. You approve once, at the start, and review once, at the end. Then you merge, and decide what comes next. sotaispace also reports on production.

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
loop all the time
  note over d,A: Inception: one construction issue, or several for larger work
  note over d,A: Construction: build all, one pull request
  note over d,A: Check: compare with the request, correct at most 3 times
  note over d,A: Operation: report on production
end
s-->>d: notify: the pull request is checked and ready
d->>A: review and merge the pull request
d->>A: create "inception" issues & label "approve"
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

   That is all you approve. The next thing you review is the pull request.

   If the project has no `AGENTS.md`, the first construction issue adds one from [the template](.sotai/templates/AGENTS.md). Check how it builds and deploys the project before you merge it. Until it is merged, nothing is deployed to staging.

To start without waiting for the schedule, run `.sotai/bin/run.sh`. With `--dry-run` it only shows what it would do. To remove the schedule, run `.sotai/bin/uninstall.sh`.

## Schedule

A run starts every ten minutes, unless one is still going on, and lasts until no model finds anything to do. Change it in `.sotai/config.env`:

```bash
TIMEZONE="Asia/Tokyo"   # empty: the time zone of the machine
RUN_EVERY="10m"         # such as 24h, 6h, 1h, or 1m, the shortest
RUN_AT="03:00"          # start times are counted from here
```

- A change to the schedule takes effect within a minute, and any other change at the next run. `.sotai/bin/schedule.sh --show` checks the settings and prints the next start.
- If the machine was asleep or off, or another run was still going, it starts as soon as it can.
- Within a run, every model looks for new work when it finishes a task, and every five minutes while it has none.
- Short intervals call your Git service often, and its limit is shared with everything else you do there. With many projects, use `5m` or more.
- Work that stopped with an error, such as a usage limit, is tried again after an hour at the earliest. To retry at once, run `.sotai/bin/run.sh`.
- The report on production comes once a day.

## Models

Use a cloud agent, a local model, or both. List them in `.sotai/config.env`, and choose the ones for each phase:

```bash
model claude whole - claude -p ...   # the full line is in config.env
model local step http://127.0.0.1:11434/api/tags opencode run --standalone --auto --model local/qwen3.8:latest

INCEPTION_MODELS="local"
CONSTRUCTION_MODELS="local"
OPERATION_MODELS="local"
STRONG_MODEL="claude"   # checks its work, and takes over what is beyond it
```

- **`whole` or `step`:** `whole` handles an issue in one session. `step` makes a checklist and handles one item per session, for small models.
- **Building in one session:** a request of up to about 1000 lines (`ONE_ISSUE_LINES`) becomes one issue, and a `whole` model builds it at once, from the code to the pull request. In our trials this was faster than parts and steps, also with a local model of 35B, and the [check](#the-check-and-the-strong-model) found what it missed. To let such a model plan in steps and build at once, give it two `model` lines with the same health URL, and name the `whole` one in `CONSTRUCTION_MODELS`.
- **Working at the same time:** every model works all the time, each on another project. One project gets one task at a time, because its clone and its staging environment are shared. Models with the same health URL are on one server, and take turns.
- **Handing over:** a model that stops making progress hands its branch and notes to another one. When the last one is stuck too, the issue comes back to you.
- **Waiting:** when every model that could do the work is away, the issue keeps `approve` and waits.
- **One model:** name it in all three phases.
- **Staying local:** list only local models and leave `STRONG_MODEL` empty, and no code goes to a cloud model. A new session of the local model does the [check](#the-check-and-the-strong-model) then. Your Git service, notifications, and web searches still use the internet.

For local models, start from [.sotai/templates/opencode.json](.sotai/templates/opencode.json), and give Ollama a context length of at least 32768, or the agent loses its instructions. Keep `--standalone` in the line of the model: without it, OpenCode 2 may hand the work to its background service, which goes on after sotaispace ended the session, and takes the model away from the next one.

**The first limit:** with `SESSION_TIMEOUT=auto`, sotaispace measures how fast a local model reads and writes before its first work, in a minute or two, and sets the time for a session from that: from two to six hours. It measures again when the server has another model loaded. Set a number to choose the time yourself.

**Finding the right limits:** sotaispace records how long each session takes and how it ends. `.sotai/bin/run.sh --sessions` shows it for each model and phase, and proposes a setting when two or more sessions met the same limit. It changes nothing by itself. The records stay on the machine, in `.sotai/sessions.tsv`, and hold no text from your issues or code. They count only as long as the command of the model stays the same: when you change its model or context elsewhere, such as in the model server, delete the file. Replies that met the output limit are recognized for OpenCode only, and only when it reports them.

### The check and the strong model

A local model says that it is done, but it does not notice everything. So every pull request is checked against your request before you get it. With `STRONG_MODEL="claude"`, a strong model does this, and takes over what the others cannot do:

1. **At once, at any hour**, it checks each pull request as soon as it is open, and comments: passed, or at most five serious findings, each with an example. It changes nothing itself. To use its limits only at certain times, set `REVIEW_HOURS`, such as `06:00-08:00`. The pull requests wait until then.
2. **The model that built it corrects it**, and the check runs again. After three corrections (`CHECK_ROUNDS`) you get it with what is still open. You do nothing in between, and the issue keeps `approve` until then.
3. **You review**, after the notification: merge, or comment and label the inception issue `approve` again.
4. **sotaispace keeps count.** The work passes when you merge it. It fails when you ask for a change or close the pull request, when findings are left after the last correction, or when the model gets stuck.

**Without a strong model**, a new session of the local model does the check, and the pull request says so. It finds less, because it often makes the same mistake twice. Look more closely then.

The strong model takes over:

- **an issue**, when work on it failed twice (`HAND_OVER_AFTER`)
- **a phase of a project**, such as construction in `repo-a`, from every model of which less than 70% (`PASS_RATE`) of the last 10 results there passed. It takes at least 5 results to say so. Results older than 14 days no longer count, so the model then gets another chance.

As long as another model may still do the work, that one gets it. `.sotai/bin/run.sh --results` prints the success rates. What the strong model did itself is not reviewed by it, only by you. It is never used because the others are busy or away.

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

**A check** compares every construction issue with the facts before the inception phase can end. Each claim needs a source with its exact words, and `.sotai/bin/check.sh` opens the file or the page and looks for them. It also checks the dependencies and the issue numbers. An error goes back to the agent, and nothing is built before it is fixed. What the check cannot decide, such as a product your project does not name, is listed in a comment on the inception issue. The work goes on meanwhile: if you do not agree, remove `approve` and say so there. The check confirms that a source says the words, not that the conclusion is right. That stays with you.

### Reading and writing on the Git service

Small models understand an issue once they see it, but they remember tools such as `gh` only vaguely. One took a mistyped command for "there are no comments". So the prompt gives every agent a short list of commands from `.sotai/bin/hub.sh`, the same for every Git service, such as `issue 3`, `pr 11`, and `answer <file>`. Each one reads everything at once, says plainly when it could not, and checks what a program can check. Merging and approving are not among them. This costs a few lines of context, where an MCP server for the service costs thousands.

### Noticing progress

sotaispace takes a new commit or a change in the checklist as progress. A `step` model that shows none for three sessions (`STALL_STEPS`) hands the work over. That misses empty commits, and steps checked off without work.

So the end is checked, not believed: sotaispace looks whether the pull request or the closing comment exists. After a request for a change, it also checks that everything is pushed and that the agent answered; then the work is done, even when the agent forgets to say so.

### Several machines

Each machine works on its own. Install sotaispace on each one, with its own `config.env`, its own models, and its own projects. They do not connect to each other, and do not know of each other.

Put each project on one machine only. Two machines with the same project would both take up the same issue.

On a Mac, a run keeps the machine from idle sleep. To keep it awake between runs too, turn that on in its energy settings. A laptop sleeps when somebody closes the lid, and continues when it is open again.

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
| `construction` | One piece of the work. sotaispace creates these |
| `approve` | Go ahead with this issue, and with every construction issue that comes out of it |

- sotaispace works on an issue only when it is labeled `approve` and was opened by an owner, member, or collaborator of the repository.
- You approve inception issues only. Their construction issues need no label from you. They are built on one branch, `sotai/<number of the inception issue>`, and arrive as one pull request. Merge it, and all the issues close.
- To stop, remove `approve` from the inception issue. What is running ends first. Label it again to go on.
- To drop or correct a part before it is built, close or edit its construction issue. After the pull request is open, a new wish is a new inception issue.
- For a small fix that needs no investigation, open an issue labeled `construction` and `approve` yourself. It gets a pull request of its own.
- To have a pull request changed, comment on it and label its inception issue `approve` again. sotaispace hands the agent everything that owners, members, and collaborators wrote on it. If the agent says it is done without a new commit or an answer on the pull request, sotaispace does not believe it, and the issue comes back to you.
- A correction that will hold next time goes into the project's `AGENTS.md`, in the same pull request, so you do not have to repeat it.
- sotaispace removes `approve` when the pull request is ready, and when it cannot go on. In that case it comments on what it needs. Answer, and label the inception issue `approve` again.
- A construction issue that depends on others is built after them. When they belong to another inception issue, it waits until they are closed.
- To drop something, close the issue.

## Structure

```
sotaispace/
├── .sotai/
│   ├── AGENTS.md            # rules for the agent in every phase
│   ├── inception.md         # rules for each phase
│   ├── construction.md
│   ├── operation.md
│   ├── final-check.md       # how a pull request is checked against the request
│   ├── steps.md             # how small models work, one step at a time
│   ├── skills/              # know-how the rules call for: review, tests, security, ...
│   ├── hooks/               # refuse what the rules forbid
│   ├── generated.txt        # what the tools of each language create, and nobody commits
│   ├── config.example.env   # settings; your copy is config.env
│   ├── mcp.json             # MCP servers for Claude Code
│   ├── bin/                 # run, schedule, check, add, install, uninstall
│   ├── services/            # GitHub, GitLab, and how to add another
│   ├── templates/           # AGENTS.md for your project, test-cases.yaml, opencode.json
│   └── work/                # test cases, reports, and agent logs (not committed)
├── WORKFLOW.md              # each phase in detail
├── AGENTS.md                # rules for developing sotaispace itself
├── repo-a/                  # your projects, each its own git repository
└── repo-b/
```

The schedule, the models, Git services, and notifications are set in `.sotai/config.env`. All project state lives on the issues and pull requests, so you can stop sotaispace at any time and it picks up where it left off.

## Safety

- **You merge, and you release.** Between your approval and the pull request, nobody but sotaispace looks at the work. It pushes only to its own `sotai/<issue number>` branches and deploys only to staging.
- It is told never to merge, push to the default branch, add `approve` itself, change production, or force-push. [Hooks](.sotai/hooks/README.md) refuse what a program can check, including pushes that contain what looks like a secret. They catch mistakes; they are not a sandbox. Protect the default branch, give the machine only the credentials the agent may use, and a read-only account for production.
- It skips a project whose clone has local changes, so your own work there is left alone. Only leftovers on its own `sotai/` branches are put aside, with `git stash`.
- Pull requests of a project share one staging environment, so staging shows the one that was deployed last.
- Legal, tax, and similar findings are drafts. Have a qualified professional review them.

## Contributing

No workspace can anticipate every project. When yours hits a gap, open an issue that describes what it needed, then send a pull request. Please write in English, so contributors around the world can follow.

sotaispace is released under the [MIT](LICENSE) license.
