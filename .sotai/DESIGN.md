# Design

How sotaispace does what [README.md](../README.md) and [WORKFLOW.md](../WORKFLOW.md) describe, and why. Those two say what the developer sees and does, and stay as they are. This page changes with the scripts and the rules.

All settings are in `config.env`, and `config.example.env` explains each one. The numbers here are the defaults.

## From a folder to a pull request

```
bin/install.sh        asks for your agent, writes config.env, and registers schedule.sh
      │
      ▼
bin/schedule.sh       called every minute by launchd (macOS) or systemd (Linux).
      │               Starts a run when one is due and none is going on
      ▼
bin/run.sh            goes through the folders of the workspace, again and again
      │               until there is nothing left to do
      ├─ new folder?  see "New folders"
      ▼
issue with approve?   asked from the Git service, through services/<name>.sh
      │
      ▼
model for the phase   from config.env, such as CONSTRUCTION_MODELS
      │
      ▼
agent                 Claude Code or OpenCode, with the rules in AGENTS.md and
      │               inception.md, construction.md, or operation.md.
      │               It reads and writes issues with bin/hub.sh
      ▼
pull request          checked, and then a notification to you, by bin/notify.sh
```

### New folders

To add a repository, clone it into the workspace, or move a clone there. Nothing else is registered anywhere: the folders are the list of projects. To take one out, move it away.

For each folder, `run.sh` does this:

| It looks at | If so | If not |
|---|---|---|
| Is it a clone? | goes on | leaves it alone. Once it has a `README.md`, asks you one time whether that is finished. Then `add.sh <folder>` asks where the repository should be, and creates a private one with only the README. A run never does that by itself: the README may still be in the making |
| Is the server of its `origin` known? `github.com` and `gitlab.com` are, and those with a `git_service` line | goes on | asks the server whether it is Forgejo or GitLab, without a login, and adds the line to `config.env`. If it is neither, says so once |
| Are you logged in there? | goes on | says once how to log in, and looks again in the next round |
| Is it new here? | creates the missing labels, and notes that in `work/<folder>/joined` | goes on |
| Is there an issue with `approve`? | works on it | goes to the next folder |

- **When:** at the start of a run, after every task, and every five minutes while there is nothing to do. A model in the middle of a long session does not see a new folder before that ends.
- **A server behind SSH:** it is asked over `https://` at the same name. When its web address is another one, such as with a port, add the `git_service` line yourself.
- **At once, by command:** `.sotai/bin/add.sh <owner>/<repo>`, or a URL, clones a repository and creates its labels.

## Runs

- A run starts every ten minutes (`RUN_EVERY`), unless one is still going on, and lasts until no model finds anything to do.
- Within a run, every model looks for new work when it finishes a task, and every five minutes while it has none.
- Work that stopped with an error, such as a usage limit, is tried again after an hour at the earliest. To retry at once, run `.sotai/bin/run.sh`.
- The report on production comes once a day. Each problem in it becomes an issue without a label, so nothing is built before the developer has read it. One that is known gets a comment instead of a second issue, and one that the developer closed stays closed. A day without a problem brings only the notification.
- A change to the schedule takes effect within a minute, and any other change at the next run. `.sotai/bin/schedule.sh --show` checks the settings and prints the next start.
- If the machine was asleep or off, or another run was still going, it starts as soon as it can.
- Short intervals call your Git service often, and its limit is shared with everything else you do there. With many projects, use `5m` or more.
- On a Mac, a run keeps the machine from idle sleep. To keep it awake between runs too, turn that on in its energy settings. A laptop sleeps when somebody closes the lid, and continues when it is open again.

## Models at work

- **`whole` or `step`:** `whole` handles an issue in one session. `step` makes a checklist and handles about one item per session, for small models.
- **Building in one session:** a request of up to about 1000 lines (`ONE_ISSUE_LINES`) becomes one issue, and a `whole` model builds it at once, from the code to the pull request. In our trials this was faster than parts and steps, also with a local model of 35B, and the [check](#the-check-and-the-strong-model) found what it missed. To let such a model plan in steps and build at once, give it two `model` lines with the same health URL, and name the `whole` one in `CONSTRUCTION_MODELS`.
- **Working at the same time:** every model works all the time, each on another project. One project gets one task at a time, because its clone and its staging environment are shared. Models with the same health URL are on one server, and take turns.
- **Handing over:** a model that stops making progress hands its branch and notes to another one. When the last one is stuck too, the issue comes back to you.
- **Order:** a construction issue that depends on others is built after them. When they belong to another inception issue, it waits until they are closed.
- **Waiting:** when every model that could do the work is away, the issue keeps `approve` and waits.

## Local models

The name of a local model stands in two files, and has to be the same in both:

```
config.env       CONSTRUCTION_MODELS="local"
                      └─ model local ... opencode run ... --model local/<model>
opencode.json                  └─ provider "local": the address of the server, and <model>
```

With a local model, `install.sh` asks the server which model it has, and writes the `model` line in `config.env` and the settings of OpenCode in `.sotai/opencode.json`, from [templates/opencode.json](templates/opencode.json). OpenCode reads that file in addition to your own settings. `install.sh local <server> <model>` does the same without a question. To change the model later, change it in both: a name that OpenCode does not know ends every session with "Model unavailable". `OPENCODE_CONFIG=.sotai/opencode.json opencode models --standalone` prints the names it knows. Give Ollama a context length of at least 32768 (`OLLAMA_CONTEXT_LENGTH`), or the agent loses its instructions. Keep `--standalone` in the line of the model: without it, OpenCode 2 may hand the work to its background service, which goes on after sotaispace ended the session, and takes the model away from the next one.

## Helpers

`HELPERS` names models that write drafts of the construction issues while another model works on the same inception issue. It is empty by default. A helper needs a health URL on a server of its own, and does no other work.

1. **The model that works on the issue shares the parts.** It writes one file for each construction issue, with all that is needed to write it, as [helpers.md](helpers.md) says. A program compares every quote with its source, and refuses the parts until all are right.
2. **It takes the parts from the first to the last**, because later issues need the numbers of earlier ones.
3. **The helper takes them from the last backwards**, and only a part whose draft will be ready before the other model gets there. sotaispace estimates that from the measured speeds, and from the time that earlier parts of the request took.
4. **Nobody waits.** What a helper has not finished when its part is needed is dropped. When a helper stops, the other model goes on alone.

**Without tools:** a helper gets one text and sends one back. It sees no file and runs no command. The program checks the answer, and sends the errors back, at most twice. A `step` model writes its own parts, and corrects those of the helper, in the same way, and the program creates the issues. A session with tools gets only what failed. A `whole` model does this work in its session.

What the trials showed, with nine issues of one request and a model of 35B:

| Who wrote, and how | Issues | Minutes for each |
|---|---|---|
| The faster machine, in sessions with tools | 3 in five hours, one of them spent on the parts | 133 for the first, then 20 to 30. The fourth was not ready after 50 |
| The same without tools | 4, then one failed | 14 to 18 |
| The slower machine without tools, from sources that were checked before | all 9 in two and a half hours | 13 to 24 |
| The same machine, correcting two drafts of a helper | both | 11 and 13 |

- **Tools were the slow part, not the machine.** With them the model read the same rules, sources, and scripts again, even when a finished draft lay there.
- **Sources have to be right before the writing starts.** The parts of the first trial mixed quotes with notes of the model's own. The writer quoted the notes as if the request said them, and two issues failed. From checked sources, eight of nine passed at once.
- **Thinking needs a limit** (`HELPER_THINKS`). Without one, a model thought for 19 minutes and had no room left for the text. The limit is known to work with llama.cpp.
- **The program checks form and quotes, not sense.** Among the nine issues, one left out a dependency, and one named a database function that does not take the type of its key. A draft that kept personal data off staging, and copied the backup of production there, was corrected and still said both. The review at the end of the phase has to find such things.

Not measured yet: two helpers at once, and helpers for construction or operation.

## Time and output limits

**The first limit:** with `SESSION_TIMEOUT=auto`, sotaispace measures how fast a local model reads and writes before its first work, in a minute or two, and sets the time for a session from that: from two to six hours. It measures again when the server has another model loaded.

**More time when it is needed:** two sessions in a row of a model in one phase that were stopped while they were getting on make the limit half as long again, up to six hours. Each new session reads the issue and the files again, which took about 20 minutes of two hours in a trial. Two in a row that had nothing to show take one such step back. A `step` model gets smaller work first. Set a number to choose the time yourself.

**How much one session does:** with `WORK_SIZE=auto`, a `step` model gets work that fits its machine, for each phase.

| Size | One session does | When |
|---|---|---|
| small | one small step, or one question of a review | The measured speed is low: a long session needs more than 40 minutes. Or two sessions were stopped at the time limit |
| normal | one step | At the start |
| large | up to three steps, but no session reviews its own work | Five sessions in a row moved on, each within a quarter of the time limit |

After sessions were stopped at the limit, the size does not grow again until the model or its command changes. A review that was cut off goes on one question at a time at any size, because its answers were lost when a model kept them for the end. For the same reason each result is written down at once, and a question ends at half of the time limit: in a trial, one question took two hours, was answered in the conversation, and never reached the notes. The questions themselves stay the same: only how they are spread changes. `.sotai/bin/run.sh --sessions` shows the size. Set `WORK_SIZE` to choose it yourself.

How long until the size fits, for each model and phase:

| What | Needs |
|---|---|
| A first value | the measurement, a minute or two |
| More work, on a fast machine | five sessions |
| Less work | two sessions that were stopped, so two time limits: at least four hours |

In a trial on the faster of two machines, five sessions took about an hour. `--sessions` says how many sessions are missing, and about how long they take at the pace so far. This is about the amount of work only. Whether a model builds well takes more: five issues that you merged or sent back (`RATE_MIN`).

**No subagents on a local model:** a model with a health URL is told to review by itself. In a trial, a reviewer ran next to the agent that built, on a server with one slot. The server kept only one of the two conversations, so it read all of it again for each reply: 4 to 15 minutes, where it had been 10 to 20 seconds. Two sessions of two hours ended that way, without one finding. Fresh eyes come from the [check](#the-check-and-the-strong-model), which is a session of its own.

**Long files in parts:** the [rules](AGENTS.md#where-you-write) ask for at most about 100 lines with each call. In trials on two machines, a model tried to write a whole file in one reply, met the limit of 8192 tokens, and lost all of it: 14 minutes on the faster machine. On the slower one, the session ended with an error after three such replies.

**Finding the right limits:** sotaispace records how long each session takes and how it ends. `.sotai/bin/run.sh --sessions` shows it for each model and phase, names the sessions that changed the time limit, and proposes a setting when two or more sessions met the same other limit. Only the time limit and the amount of work change by themselves, and not when you set `SESSION_TIMEOUT` or `WORK_SIZE`. The records stay on the machine, in `.sotai/sessions.tsv`, and hold no text from your issues or code. They count only as long as the command of the model stays the same: when you change its model or context elsewhere, such as in the model server, delete the file. Replies that met the output limit are recognized for OpenCode only, and only when it reports them.

## The check and the strong model

A local model says that it is done, but it does not notice everything. So every pull request is checked against your request before you get it. With `STRONG_MODEL="claude"`, a strong model does this, and takes over what the others cannot do:

1. **At once, at any hour**, it checks each pull request as soon as it is open, and comments: passed, or at most five serious findings, each with an example. It changes nothing itself. To use its limits only at certain times, set `REVIEW_HOURS`, such as `06:00-08:00`. The pull requests wait until then.
2. **The model that built it corrects it**, and the check runs again. After three corrections (`CHECK_ROUNDS`) you get it with what is still open. You do nothing in between, and the issue keeps `approve` until then.
3. **You review**, after the notification: merge, or comment and label the inception issue `approve` again.
4. **sotaispace keeps count.** The work passes when you merge it. It fails when you ask for a change or close the pull request, when findings are left after the last correction, or when the model gets stuck.

**Without a strong model**, a new session of the local model does the check, and the pull request says so. It finds less, because it often makes the same mistake twice. Look more closely then.

The strong model takes over:

- **an issue**, when work on it failed twice (`HAND_OVER_AFTER`)
- **a phase of a project**, such as construction in `repo-a`, from every model of which less than 70% (`PASS_RATE`) of the last 10 results there passed. It takes at least 5 results to say so. Results older than 14 days no longer count, so the model then gets another chance.

As long as another model may still do the work, that one gets it. `.sotai/bin/run.sh --results` prints the success rates. What the strong model built or finished itself is checked too, by a new session of it, and the comment on the pull request says so. It is not rated. It is never used because the others are busy or away.

When the strong model is away, such as at its usage limit, the pull request waits for it, and the developer is told once a day. **Serious** is a wrong result, or a problem that a normal user would meet. Everything smaller is left out, so that it does not cost another round.

**Proof for "no finding":** in the review of construction issues, a model has to quote the words that settle a question. In a trial, nine issues held three serious problems. A local model reviewed them with a question for each of the three, looked at the right places, and passed them all the same: it filled the gaps with what it expected. Once it had to quote, it found all three, in two runs of two. Each run answered only these three questions and took almost two and a half hours, so the review takes longer than before. How well this works on other issues is not measured yet.

## Facts

Models, small ones above all, state things that are not true: a service the README never chose, an option that does not exist. sotaispace works against that in two ways.

**MCP servers** give the agent current documentation. Local models get them from [templates/opencode.json](templates/opencode.json), written for OpenCode 2, and Claude Code from [mcp.json](mcp.json):

| Server | What it looks up | In the template |
|---|---|---|
| [Context7](https://context7.com/) | Libraries and frameworks | on |
| [Exa](https://exa.ai/) | The web | on |
| [Cloudflare](https://developers.cloudflare.com/agents/model-context-protocol/mcp-servers-for-cloudflare/), [Microsoft Learn](https://learn.microsoft.com/training/support/mcp), [AWS](https://awslabs.github.io/mcp/servers/aws-knowledge-mcp-server) | Their own documentation | off |

- They work without an account, within limits. Turn on only those your projects need, by removing `"disabled": true`: each one takes up context.
- Searches go to these companies. The agent is told to keep private code and names out of them, but nothing enforces that. Remove the servers if that is not acceptable.

**A check** compares every construction issue with the facts before the inception phase can end. Each claim needs a source with its exact words, and `.sotai/bin/check.sh` opens the file or the page and looks for them. It also checks the dependencies and the issue numbers. An error goes back to the agent, and nothing is built before it is fixed. What the check cannot decide, such as a product your project does not name, is listed in a comment on the inception issue. The work goes on meanwhile: if you do not agree, remove `approve` and say so there. The check confirms that a source says the words, not that the conclusion is right. That stays with you.

## Reading and writing on the Git service

Small models understand an issue once they see it, but they remember tools such as `gh` only vaguely. One took a mistyped command for "there are no comments". So the prompt gives every agent a short list of commands from `.sotai/bin/hub.sh`, the same for every Git service, such as `issue 3`, `pr 11`, and `answer <file>`. Each one reads everything at once, says plainly when it could not, and checks what a program can check. Merging and approving are not among them. This costs a few lines of context, where an MCP server for the service costs thousands.

Trials with a Forgejo 15 server showed what its service file has to watch for:

- A list of issues filtered by a label that the project does not have comes back unfiltered. An issue would look approved. So the file looks at the labels itself.
- The people an issue can be assigned to are those who can push, but in an organization also some who can only read. There, only an administrator of the project may ask what somebody else can do, so the token has to be from one.
- A token that can write to the repository can also merge. What stops the agent is an account of its own that is not an administrator, and a protected default branch that names who may merge. Forgejo then refuses the merge, and the change of that rule. In an organization this does not work, because of the point above.
- The token is in `~/.config/sotaispace/`, readable only by you, and Git reads it from there. The clone does not hold it.

## Noticing progress

sotaispace takes a new commit or a change in the checklist as progress. A `step` model that shows none for three sessions (`STALL_STEPS`) hands the work over. A `whole` model that is stopped at the time limit goes on in a new session, at most five in all, and hands over in the same way. That misses empty commits, and steps checked off without work.

So the end is checked, not believed: sotaispace looks whether the pull request or the closing comment exists. After a request for a change, it also checks that everything is pushed and that the agent answered; then the work is done, even when the agent forgets to say so.

## Files

```
.sotai/
├── AGENTS.md            # rules for the agent in every phase
├── DESIGN.md            # this page
├── inception.md         # rules for each phase
├── construction.md
├── operation.md
├── final-check.md       # how a pull request is checked against the request
├── steps.md             # how small models work, one step at a time
├── helpers.md           # how a model shares the issues of one request with a helper
├── skills/              # know-how the rules call for: review, tests, security, ...
├── hooks/               # refuse what the rules forbid
├── generated.txt        # what the tools of each language create, and nobody commits
├── config.example.env   # settings; your copy is config.env
├── opencode.json        # the server and the name of your local model (not committed)
├── mcp.json             # MCP servers for Claude Code
├── bin/
│   ├── install.sh       # settings and schedule; uninstall.sh removes the schedule
│   ├── schedule.sh      # starts a run when it is due
│   ├── run.sh           # a run: finds projects and work, and starts the agents
│   ├── add.sh           # clones a repository and prepares it at once
│   ├── hub.sh           # the commands the agent uses for issues and pull requests
│   ├── check.sh         # compares construction issues with the facts
│   ├── settings.sh      # loads config.env for the others, with these:
│   ├── services.sh      #   which Git service a folder is on
│   ├── models.sh        #   the model lines, and hours.sh: when the strong one checks
│   ├── notify.sh        #   notifications
│   ├── files.sh         #   which files are leftovers of tools
│   ├── sessions.sh      # how sessions ended, and the limits that follow
│   ├── speed.sh         # how fast a local model is
│   ├── results.sh       # how often the work of a model passed
│   └── parts.sh, text.pl, session.pl   # drafts of helpers; a session with a time limit
├── services/            # GitHub, GitLab, Forgejo, and how to add another
├── templates/           # AGENTS.md for your project, test-cases.yaml, opencode.json, the question for a draft
├── work/                # test cases, reports, and agent logs (not committed)
└── run.log              # what every run did (not committed)
```
