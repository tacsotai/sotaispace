# Daily review

Input: what another model handed in: a pull request for a construction issue, or the construction issues that came out of an inception issue. The prompt says which.
Result: a verdict and your findings. sotaispace posts them, and the developer reads them before deciding. How often a model passes also decides which work it keeps.

You are in a checkout of your own, at the state to review. Change nothing in it that should last, and post, push, and commit nothing. You may build and run tests there. Do not deploy: staging is shared, and another session may be using it.

1. Read the issue, with its comments, and the project's `AGENTS.md`. For a pull request, read it with its comments, and then the whole diff against the default branch: `git diff origin/<default branch>...HEAD`. For an inception, read each open construction issue with the line `Inception: #<number>`.
2. Review it as [review](skills/review/SKILL.md) describes. Compare every "Done when", and everything the developer asked for in a comment, with what is really there. What the other model says about its own work is a claim, not proof.
3. Run the build and the tests as `AGENTS.md` describes, when they run on this machine. Say what you could not run.

Then write two files in the work folder. They replace what [AGENTS.md](AGENTS.md) says about them:

- `report.md`: the comment for the developer. The first line is one plain sentence with the result, also sent as a notification. Then the findings, most severe first, each with its place, what goes wrong and when, and what to change. The model that fixes them reads only this, so be exact. Last, what you could not check.
- `status`, one word:
  - `pass`: the developer can accept it as it is. Minor findings do not stand in the way.
  - `fail`: there is a critical or major finding, or something that was asked for is missing.

Judge the work, not the model. If you could not review it, write neither `pass` nor `fail`, but `blocked`, and say why in `report.md`.
