# Architecture

Settle:
- The parts, what each one does, and how they talk to each other. One program with one database is the start. More parts need a reason.
- The data: the main things and how they belong together, where each is kept, and which copy is right. Do data have to be moved in from an old system?
- What happens at the same time: requests, threads or processes, background jobs, two users who change the same thing?
- The load from Users: how fast must the most important action be, for how many at once? Write it as "under 1 second for 95% of requests with 50 users".
- What happens with ten times the load? Say what would be changed then. Do not build it now.
- When a part or a service of others fails, what still works?

Ask the developer about what cannot be changed later without moving data: how customers are kept apart, how things are numbered, and what other programs may rely on.
