# AGENTS.md

This repository is sotaispace itself. These rules are for agents that develop it.

- The rules for the agent that sotaispace runs are in `.sotai/`. Edit them as part of sotaispace, but do not follow them while working on this repository.
- The Workflow section of [README.md](README.md#workflow) and [WORKFLOW.md](WORKFLOW.md) are the specification. Do not change them unless the maintainer asks. When `.sotai/` disagrees with them, fix `.sotai/`.
- What lies at the top of the repository is constant, and what varies is in `.sotai/`. `README.md` and `WORKFLOW.md` say what the developer sees and does. Limits, settings, mechanisms, and results of trials go into [.sotai/DESIGN.md](.sotai/DESIGN.md), so that improving them changes nothing outside `.sotai/`.
- Top-level folders other than `.sotai/` are projects placed in the workspace. Each one is its own git repository. Do not edit or commit them from here.
- Every commit belongs to an issue. End its first line with the issue number, such as `Create README.md #1`. If you do not know the number, or no issue fits, ask before you commit.
- Split the work into commits that a reviewer can read one by one: one purpose for each commit, in an order that builds up, and nothing broken in between. Keep a refactoring, a change in behavior, and the documents apart. The message says why. Before you push, read the commits as the reviewer will, and split or reorder them if needed.
- Never push to `master`. Every change goes through a pull request.
- Keep what is specific to one Git service in `.sotai/services/`.
- Scripts must run on both macOS and Linux, including the bash 3.2 that ships with macOS.
- Write everything in this repository in English: documents, code comments, commit messages, issues, and pull requests.
