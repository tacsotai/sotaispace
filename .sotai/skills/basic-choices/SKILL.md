---
name: basic-choices
description: Look at a request from every side, and let the developer make the choices that everything is built on. Use in inception, before construction issues are created.
---

# Basic choices

The developer makes the basic choices, because changing them later means building again. You find out what is settled, look up facts, and recommend.

## 1. Which kind is it?

Write the first line of `choices.md` in the work folder, such as `Kind: internal`:

| Kind | When | How deep |
|---|---|---|
| `change` | The project exists, and the request changes none of its basic choices | Only the sides that the request touches, and always Security |
| `private` | Only the developer and people they know use it, and nobody pays | Each side in one line |
| `internal` | The staff of one organization uses it | Each side. Business is the benefit and the cost, not a market |
| `public` | Anybody may use it, or somebody pays for it | Each side in full |

When the request does not say it, take the kind that fits best, and ask about it in step 3.

## 2. Go through the sides

One side after the other: read its file, look up what it asks for, and write one line for it to `choices.md`. Write each fact with its source to `sources.md` as soon as you have it, before you look up the next one: a long search is forgotten.

| Side | About |
|---|---|
| [Users](users.md) | Who uses it, how many, on what |
| [Business](business.md) | Is it worth building? |
| [Marketing](marketing.md) | Why this one, and how do people find it? |
| [Legal](legal.md) | Rights of others, laws, contracts |
| [Security](security.md) | What an attacker wants, and what stops them |
| [Technology](technology.md) | Language, frameworks, services |
| [Architecture](architecture.md) | Parts, data, load |
| [Infrastructure](infrastructure.md) | Where it runs, and what that costs |
| [Operation](operation.md) | What happens after the release |

- `- [x] <side>: ...` when it is settled, or does not matter. Say where that comes from, or why.
- `- [ ] <side>: ...` when something is open. Say what, and what you recommend.

```
Kind: internal
- [x] Users: about 50 employees, on their phones (the request)
- [x] Marketing: does not matter, only our own staff uses it
- [ ] Technology: Java (README.md). The framework is open
```

A choice is settled when the request, a comment of the developer, or the project says it, or when the code uses it already. Your own recommendation does not settle it, however clear it is: write `[ ]`. Security always matters.

## 3. Ask once

If the request says that you may choose, choose yourself, change `[ ]` to `[x]`, and go on. If no `[ ]` is left, go on too.

Otherwise write one comment for the developer, short enough to read in five minutes:

1. **Is it worth building?** One or two sentences. Say it plainly when the facts speak against it.
2. **Please decide:** a table with at most seven rows: the choice, two or three candidates, your recommendation, and the reason. The framework, the database, and where it runs are always in it when they are open. Then take what only the developer can know or want: goal, money, risk, taste, and what is hard to change later.
3. **I will do this unless you object:** everything else, one line for each side.
4. **How to answer:** label the issue `approve` again to accept all recommendations. To change something, comment before that.

Others may read the issue. Leave out weaknesses in security and suspicions that a right is infringed: write only that there is something to read in `sources.md`, and put them there. It stays on this machine.

Post it with the command `ask`, and stop.

## 4. Use the answer

When the developer has approved again, read the comments below your question. What they do not mention goes as you recommended. Change `[ ]` to `[x]`, with the decision. Ask again only when the answer contradicts itself.

Then write the decisions where they are used:

- into each construction issue, those it needs
- under **Done when**, what can be tested, above all from Security and Operation
- into the first issue: add them to the **Decisions** section of the project's `AGENTS.md`, one line for each side, with the reason

## Facts

- Look up at most five pages for one side, then write its line. Read web pages only, and download no files such as spreadsheets.
- A number that is roughly right is enough, from one page you can trust: 200,000 or 250,000 shops lead to the same choice. When you do not find it, write an estimate, and say how you got there.
- You have no way to search: write "not looked up", and never fill the gap from memory.
- Search for the kind of product, not for the developer's idea. Searches leave this machine.
- You cannot decide whether a right is infringed or a law is met. Write what you searched and what you found, and that a professional has to look at it.
