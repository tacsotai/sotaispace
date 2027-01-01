# sotaispace

sotaispace is a workspace that moves your projects forward every day.

- It works around the clock, whenever there is something to do, and a project progresses through issue operations alone.
- You do not need to look inside the workspace, but you are welcome to.

> **Status:** Early stage. The scheduled run is in place but has seen little real use. Try it on a small project first.

## Concept

You write an issue and label it `approve`. Within minutes, unless its models are busy, sotaispace picks it up: it investigates, writes down what to build, builds it, tests it on staging, checks the result against your request, corrects it, and hands you one pull request. Larger work is split into several issues first. You approve once, at the start, and review once, at the end. When basic choices are open, such as the framework or where it runs, it asks you about all of them before anything is built. Then you merge, and decide what comes next. sotaispace also reports on production.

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
  note over d,A: Check: compare with the request, correct
  note over d,A: Operation: report on production
end
s-->>d: notify: the pull request is checked and ready
d->>A: review and merge the pull request
d->>A: create "inception" issues & label "approve"
```

[WORKFLOW.md](WORKFLOW.md) shows each phase, and [.sotai/DESIGN.md](.sotai/DESIGN.md) how it is done.

## Getting started

You need macOS or Linux, `git`, and [`gh`](https://cli.github.com/), logged in. For a project that is not on GitHub, see [Git services](#git-services).

1. Install sotaispace, with one of two agents.

   ```bash
   git clone https://github.com/tacsotai/sotaispace.git
   cd sotaispace
   ```

   With [Claude Code](https://claude.com/claude-code), logged in:

   ```bash
   .sotai/bin/install.sh
   ```

   Or with a local model, through [OpenCode](https://opencode.ai/). Start the model server first, and give the model [enough context](.sotai/DESIGN.md#local-models):

   ```bash
   .sotai/bin/install.sh local                          # Ollama on this machine
   .sotai/bin/install.sh local http://127.0.0.1:8080    # another server with the OpenAI API
   ```

   This starts the schedule, and prints a topic for notifications. Subscribe to it in the [ntfy](https://ntfy.sh/) app, or [choose another way](#notifications).

2. Add a project. This clones it into the workspace and creates the three labels in its repository.

   ```bash
   .sotai/bin/add.sh <owner>/<repo>
   ```

3. Open an issue in the project, and label it `inception` and `approve`. Work starts within ten minutes. To start it now:

   ```bash
   .sotai/bin/run.sh
   ```

That is all you approve, unless sotaispace asks you to decide basic choices first. Label the issue `approve` again to accept what it recommends, or comment before that. The next thing you review is the pull request.

If the project has no `AGENTS.md`, the first construction issue adds one from [the template](.sotai/templates/AGENTS.md). Check how it builds and deploys the project before you merge it. Until it is merged, nothing is deployed to staging.

If nothing happens, `.sotai/bin/run.sh --dry-run` shows what it would do, and why it skips a project. What happened before is in `.sotai/run.log`. To remove the schedule, run `.sotai/bin/uninstall.sh`.

## Schedule

sotaispace looks for work around the clock, every ten minutes unless you change it in `.sotai/config.env`:

```bash
TIMEZONE="Asia/Tokyo"   # empty: the time zone of the machine
RUN_EVERY="10m"         # such as 24h, 6h, 1h, or 1m, the shortest
RUN_AT="03:00"          # start times are counted from here
```

- A change to the schedule takes effect within a minute, and any other change at the next run. `.sotai/bin/schedule.sh --show` checks the settings and prints the next start.
- If the machine was asleep or off, or another run was still going, it starts as soon as it can.
- Short intervals call your Git service often, and its limit is shared with everything else you do there. With many projects, use `5m` or more.

## Models

Use a cloud agent, a local model, or both. `install.sh` sets up one. `.sotai/config.env` has a `model` line for each, and names the ones for each phase:

```bash
INCEPTION_MODELS="local"
CONSTRUCTION_MODELS="local"
OPERATION_MODELS="local"
STRONG_MODEL="claude"   # checks its work, and takes over what is beyond it
```

A local model is set in two files, and its name has to be the same in both:

```
.sotai/config.env      INCEPTION_MODELS="local"
                         └─ model local ... opencode run ... --model local/<model>
.sotai/opencode.json                                                 │
                         provider "local": address of the server ────┘
                                           and its models
```

`install.sh local` writes both. OpenCode also reads your own `~/.config/opencode/opencode.json`, so the provider can be there instead.

- **A local model** works in small steps, or at once when it is good enough for that. [DESIGN.md](.sotai/DESIGN.md#local-models) says what it needs.
- **The strong model** checks every pull request against your request before you get it, and takes over what the others cannot do.
- **Staying local:** list only local models and leave `STRONG_MODEL` empty, and no code goes to a cloud model. The local model then does the check itself, in a new session, and the pull request says so. It finds less, so look more closely. Your Git service, notifications, and web searches still use the internet.
- **Web searches** go to the companies whose MCP servers are turned on. The agent is told to keep private code and names out of them, but nothing enforces that. [Remove the servers](.sotai/DESIGN.md#facts) if that is not acceptable.

[.sotai/DESIGN.md](.sotai/DESIGN.md) explains the rest: how models share the work and hand it over, the limits, and how facts are checked.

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
| [Forgejo](https://forgejo.org/) | `curl`, `jq`, and an access token. New |
| Others | A few small files, described in [.sotai/services/](.sotai/services/README.md) |

Name a server of your own before you add its projects. Forgejo always needs this. `add.sh` says how to log in.

```bash
echo 'git_service https://git.example.com forgejo' >> .sotai/config.env    # or gitlab
.sotai/bin/add.sh https://git.example.com/<owner>/<repo>
```

On GitLab, read "merge request" wherever this page says "pull request".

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
├── .sotai/                  # rules, settings, and scripts; DESIGN.md explains them
├── WORKFLOW.md              # what happens in each phase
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
