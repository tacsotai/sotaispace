# Skills

Know-how the phase rules call for. Each one is a folder with a `SKILL.md`, in the [Agent Skills](https://agentskills.io/) format. The rules link to the file, so any agent that can read files can use them, and a small model loads only what its step needs.

| Skill | Phase | Based on, in AI-DLC |
|---|---|---|
| [explore-codebase](explore-codebase/SKILL.md) | inception, construction | `code-analysis-guide.md`, `brownfield.md` |
| [basic-choices](basic-choices/SKILL.md) | inception | `market-research-methods.md`, `nfr-requirements-guide.md`, the scopes |
| [corner-checklist](corner-checklist/SKILL.md) | inception, construction | `corner-checklist.md` |
| [test-design](test-design/SKILL.md) | construction | `construction.md` guardrails, v1 `property-based-testing.md` |
| [security-baseline](security-baseline/SKILL.md) | inception, construction | v1 `security-baseline.md`, `threat-modelling-stride.md` |
| [review](review/SKILL.md) | inception, construction | the two `reviewing.md` guides, `stage-protocol-reviewer.md` |

They are adapted from [AI-DLC](https://github.com/awslabs/aidlc-workflows) (MIT-0), version 2 at commit `4bb4942` and version 1 at `188482a`. Other ideas from there are in the phase rules (corrections, severity) and in [hooks/](../hooks/README.md).

Left out: the workflow engine and its state, approval menus, and question files, because issues and labels do that here; the agent personas and team guides; and the AWS guides, because a project may run anywhere.

## Adding a skill

Add one when real work showed a gap, not in advance. Keep it short, name no single language or cloud, and link it from the phase rule that needs it: a skill nothing links to is never read. What holds for one project only belongs in that project's `AGENTS.md`.
