# Infrastructure

Settle:
- Where does it run: a cloud such as AWS or Cloudflare, a rented server, own machines? What does the developer have already, with an account?
- In which country or region are the data? Ask Legal.
- How much CPU, memory, and storage does the load from Architecture need?
- What does it cost each month, at the start and with ten times the users? Take the prices from the official page, with the date.
- Which environments: at least staging and production. How do they differ?
- Domain, certificates, mail: who owns them, and when do they run out?
- How hard is it to leave this provider?

Set a limit and a warning for the costs. An attack or a mistake can cost more than the product earns.

`private` and `internal`: a machine that is there already is often enough.
