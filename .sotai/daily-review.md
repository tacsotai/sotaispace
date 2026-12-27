# Daily review

Input: what another model handed in: a pull request, one construction issue that is built but not in a pull request yet, or the construction issues that came out of an inception issue. The prompt says which.
Result: a verdict and your findings. sotaispace posts them. The developer reads them before deciding about a pull request. An issue that is not in a pull request yet goes back to its model with your findings when it fails. How often a model passes also decides which work it keeps.

You are in a checkout of your own, at the state to review. Change nothing in it that should last, and post, push, and commit nothing. You may build and run tests there. Do not deploy: staging is shared, and another session may be using it.

1. Read the issue, with its comments, and the project's `AGENTS.md`. For a pull request, read it with its comments, and then the whole diff against the default branch: `git diff origin/<default branch>...HEAD`. For an inception, read each open construction issue with the line `Inception: #<number>`.
2. Review it as [review](skills/review/SKILL.md) describes. Compare every "Done when", and everything the developer asked for in a comment, with what is really there. What the other model says about its own work is a claim, not proof.
3. Run the build and the tests as `AGENTS.md` describes, when they run on this machine. Say what you could not run.

Then write these files in the work folder. They replace what [AGENTS.md](AGENTS.md) says about them:

- `report.md`: the comment for the developer. The first line is one plain sentence with the result, also sent as a notification. Then the findings, most severe first, each with its place, what goes wrong and when, and what to change. The model that fixes them reads only this, so be exact. Last, what you could not check.
- `status`, one word:
  - `pass`: the developer can accept it as it is. Minor findings do not stand in the way.
  - `fail`: there is a critical or major finding, or something that was asked for is missing.
- `failed`, only after `fail`, and only for a pull request with several construction issues: the numbers of the issues that have a critical or major finding, one on each line. The others count as passed. Leave the file out when the problem lies in how they fit together.

Judge the work, not the model. If you could not review it, write neither `pass` nor `fail`, but `blocked`, and say why in `report.md`.
