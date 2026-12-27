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
  loop create "construction" issues
    s->>A: create an issue labeled "construction"
  end
  s->>A: comment the result on the issue
  s-->>d: notify
end
d->>A: label "approve" to "construction" issues
```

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

```mermaid
%%{init: {'sequence': {'mirrorActors': false}}}%%
sequenceDiagram

actor d as Developer
box rgb(220, 252, 231) sotaispace
  participant s as Agent
  participant a as Repo A
end
actor A as Remote Repo A
actor c as Container (stg)

s->>A: find issues labeled "approve" and "construction"
loop hit: approved issues whose dependencies are closed
  s->>a: branch sotai/N
  s->>a: gen dir, doc, code, ...
  loop Construction
    s->>a: commit
    s->>a: build and unit test
    alt bug
      s->>a: bug fix
    else
      s->>s: break
    end

    s->>a: push the branch
    a-->>A:
    s->>A: deploy the branch
    A-->>c:
    s->>s: create test-cases.yaml
    s->>c: server test
    alt bug
      s->>a: bug fix
    else
      s->>s: break
    end
  end
  alt finished
    s->>A: open a pull request (closes the issue)
  else cannot finish
    s->>A: comment what is needed on the issue
  end
  s->>A: remove "approve" from the issue
  s-->>d: notify
end

d->>A: review the pull request
alt OK
  d->>A: merge (the issue is closed)
else changes needed
  d->>A: comment & label "approve" to the issue again
end

opt all "construction" issues of an "inception" issue are closed
  s->>A: close the "inception" issue
  s-->>d: notify
end
```

## Daily review

With a [strong model](README.md#the-daily-review-and-the-strong-model), every morning, before the developer looks at the results.

```mermaid
%%{init: {'sequence': {'mirrorActors': false}}}%%
sequenceDiagram

actor d as Developer
box rgb(220, 252, 231) sotaispace
  participant l as Local models
  participant s as Strong model
end
actor A as Remote Repo A

loop all the time
  l->>A: construction issues, pull requests
end
loop 6:00 to 8:00: everything handed in and not reviewed yet
  s->>A: read the issue and the result
  s->>A: comment: passed, or what is wrong
  s-->>d: notify
end
note over d,A: after 8:00
d->>A: merge, or comment & label "approve" to the issue again
opt the issue failed twice, or the success rate is too low
  s->>A: take over the work
end
```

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
