# Workflow

What happens in each phase. [README.md](README.md#workflow) shows how the phases fit together.

In the diagrams, *Agent* is the agent that sotaispace runs, such as Claude Code, with the rules in [.sotai/](.sotai/AGENTS.md).

## Inception

```mermaid
%%{init: {'sequence': {'mirrorActors': false}}}%%
sequenceDiagram

actor d as Developer
box rgb(220, 252, 231) sotaispace
  participant s as Agent
  participant a as Repo A
end

actor A as Remote Repo A
actor m as MCP

s->>A: find issues labeled "approve" and "inception"
loop hit: tech, marketing, legal, finance, operations, ...
  note over s,A: Repository Interconnection

  s->>m: investigations
  opt no AGENTS.md
    s->>A: create an issue "Add AGENTS.md"
  end
  alt the request fits in one session
    s->>A: create one issue labeled "construction"
  else
    loop split it
      s->>A: create an issue labeled "construction"
    end
  end
  s->>A: comment the result on the issue
  s-->>d: notify
end
note over s,A: Construction starts by itself
```

The developer approves the inception issue, and nothing else. To stop the work, remove "approve" from it.

### Repository Interconnection

```mermaid
%%{init: {'sequence': {'mirrorActors': false}}}%%
sequenceDiagram


box rgb(220, 252, 231) sotaispace
  participant s as Agent
  participant a as Repo A
  participant b as Repo B
end

actor A as Remote Repo A
actor B as Remote Repo B

s->>A: read the issue
s->>a: read repo
s->>B: read the issue
s->>b: read repo
s->>s: check Repository Interconnection

```

## Construction

All "construction" issues of one "inception" issue N are built on the same branch, sotai/N. Then the whole is tested, checked against the request, and corrected, and only after that the developer gets it. Nobody has to do anything in between.

### Build

```mermaid
%%{init: {'sequence': {'mirrorActors': false}}}%%
sequenceDiagram

box rgb(220, 252, 231) sotaispace
  participant s as Agent
  participant a as Repo A
end
actor A as Remote Repo A
actor c as Container (stg)

s->>A: find the "construction" issues of N
s->>a: branch sotai/N
loop each issue, in order of dependency (often there is only one)
  s->>a: gen dir, doc, code, ...
  loop until build and unit test pass
    s->>a: commit, build, unit test, bug fix
  end
  s->>A: push the branch, comment on the issue: built
end
loop until the whole works
  s->>A: deploy the branch
  A-->>c:
  s->>c: test-cases.yaml, server test, bug fix
end
s->>A: open one pull request (closes all the issues)
```

### Check and correct

The check starts as soon as the pull request is open, at any hour. The approval stays on until the check is over, and the developer is notified then. The [strong model](README.md#the-check-and-the-strong-model) does it. Without one, the model that built it does it in a new session, and the pull request says so.

```mermaid
%%{init: {'sequence': {'mirrorActors': false}}}%%
sequenceDiagram

actor d as Developer
box rgb(220, 252, 231) sotaispace
  participant l as Agent
  participant k as Checker
end
actor A as Remote Repo A

loop until it passed, or 3 corrections were made
  k->>A: read the request the developer approved, and the result
  k->>k: use it, as the request describes
  k->>A: comment: passed, or at most 5 serious findings, each with an example
  alt passed
    k->>k: break
  else serious findings, and corrections are left
    l->>A: fix them, test, push, answer
  end
end
l->>A: remove "approve" from the "inception" issue
l-->>d: notify: passed, or what is still open

d->>A: review the pull request
alt OK
  d->>A: merge (all the issues are closed)
else changes needed
  d->>A: comment & label "approve" to the "inception" issue again
  note over l,A: fix, and check again
end
```

- **Serious** is a wrong result, or a problem that a normal user would meet. Everything smaller is left out, so that it does not cost another round.
- **When findings are left** after the third correction, the work stops there. The developer sees them in the pull request, and decides.
- **When the checker is away**, such as at its usage limit, the pull request waits for it, and the developer is told once a day.

When an issue cannot be finished, sotaispace comments on it what is needed, removes "approve" from the inception issue, and notifies the developer. The work goes on when the developer answers and labels the inception issue "approve" again.

A "construction" issue that the developer labels "approve" by itself takes the same way alone, with a branch and a pull request of its own.

## Operation

```mermaid
%%{init: {'sequence': {'mirrorActors': false}}}%%
sequenceDiagram

actor d as Developer
box rgb(220, 252, 231) sotaispace
  participant s as Agent
end
actor A as Remote Repo A
actor c as Container (prd)


actor u as User

d->>c: release the merged work
loop any timing
  u->>c: access
end
s->>c: check log, DB
c-->>s: data
s->>s: analysis
s-->>d: notify

opt any problem
  d->>c: administration
  d->>A: create an issue labeled "construction" or "inception"
end
```
