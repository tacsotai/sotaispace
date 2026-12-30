# Technology

Settle, from the outside in:
- Language and its version
- Framework for the server, such as Spring Boot for Java
- Framework for the screens, and CSS, such as Tailwind CSS, or none
- Database, and how its schema is changed
- Services from others: sign-in, payment, mail, maps, models
- Tools: build, tests, lint

Compare two or three candidates for each open one: does it fit the task, does the developer or another project in the workspace use it already, is it maintained, how long does the version get support, its license, how easily can it be replaced? Look up the current versions.

- Prefer what the developer knows and what is common, over what is new.
- A framework brings logs, checks of input, protection of forms, and settings. Without one, each of them needs its own condition in an issue.
- Fewer parts are better. Leave out what the first release does not need.
