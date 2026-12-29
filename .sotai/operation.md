# Operation

Input: a project whose `AGENTS.md` has a **Production** section.
Result: one issue for each problem, and a report to the developer. The developer edits and labels the issues, or closes them.

1. Read the **Production** section. It says how to reach the logs and the database. If it does not say how, or the access fails, report that.
2. Collect what happened since the previous report. Earlier work folders of this project are next to yours. If there is none, look at the last 24 hours.
3. Read only. Run no command that writes, restarts, deploys, or changes settings, and keep database queries light: read-only transactions, with limits.
4. Analyze: errors and their causes, performance, unusual access, resource use and cost, how people use the product, and what changed since the last report.
5. Create an issue for each problem, as described below.
6. Write `report.md` in the work folder:
   - the first line: whether there is a problem, the most important finding, and the numbers of its issues. When all is well, say so with one or two numbers, such as requests and errors
   - findings, with numbers and the queries or commands behind them
   - for each problem, how bad it is: critical (down, data lost or exposed), major (many users affected, no way around it), minor (few affected, or there is a way around it), or low (no user notices)
   - for each problem, its issue, or the administration work in production that the developer should do

Do not change the project. Do not copy personal data into the report or an issue; use counts or masked values.

## Issues

A problem is something that went wrong for users, or will soon. When you are not sure that it is one, write it in the report only. When there is no problem, create no issue.

You have a question about a problem, such as its cause or how to fix it? Create the issue all the same, and write the question into it. The developer answers there; nobody can answer in a report.

Before you create one, run the command behind the finding again, and look whether the problem is known: in the open issues, and in the reports of the earlier work folders.

- **An open issue is about it:** comment there what is new, such as today's numbers. Do not comment when nothing is new.
- **The developer closed its issue:** that was a decision. Do not create it again, unless the problem came back after a fix or got much worse.
- **It is new, or only an earlier report describes it:** write the text to a file, and create the issue with the command `report-issue`. One problem for each issue.

The text says what happens, since when and how often, how bad it is, how to see it, and the cause if you know it. Say what is an assumption. End with the label you propose: `construction` when the fix is clear, `inception` when it needs investigation. The developer sets it.

Never write a security hole into an issue: others may read it. Say in the report that there is one, and the details only below its first line.
