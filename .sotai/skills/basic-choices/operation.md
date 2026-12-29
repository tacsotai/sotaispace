# Operation

Settle:
- How is a release made, and how is it taken back?
- How long may it be down, and how much data may be lost? For most small products: a few hours, and one day.
- Backup: what, how often, where, how long. When was restoring tried?
- Logs: every line with time, level, and what belongs together, on errors too. No personal data. How long are they kept?
- What shows that it works: a health check, and the few numbers to look at every day?
- Who is told when something breaks, and who fixes it at night? "Nobody, the next morning" is an answer.
- Every call to another service has a time limit and says what happens when it fails.
- Who answers the users? Who updates the libraries, and how often?
- What happens to the data when the product ends?

These basics go into the first issues, not into a later one. The operation phase of sotaispace needs the logs and the health check.
