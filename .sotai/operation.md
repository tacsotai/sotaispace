# Operation

Input: a project whose `AGENTS.md` has a **Production** section.
Result: a report to the developer. The developer decides what happens next.

1. Read the **Production** section. It says how to reach the logs and the database. If it does not say how, or the access fails, report that.
2. Collect what happened since the previous report. Earlier work folders of this project are next to yours. If there is none, look at the last 24 hours.
3. Read only. Run no command that writes, restarts, deploys, or changes settings, and keep database queries light: read-only transactions, with limits.
4. Analyze: errors and their causes, performance, unusual access, resource use and cost, how people use the product, and what changed since the last report.
5. Write `report.md` in the work folder:
   - the first line: whether there is a problem, and the most important finding
   - findings, with numbers and the queries or commands behind them
   - for each problem, how bad it is: critical (down, data lost or exposed), major (many users affected, no way around it), minor (few affected, or there is a way around it), or low (no user notices)
   - for each problem, what the developer should do: administration work in production, or an issue to open. For an issue, give a title, a body, and the label (`construction` when the fix is clear, `inception` when it needs investigation)

Do not create issues in this phase, and do not change the project. Do not copy personal data into the report; use counts or masked values.
