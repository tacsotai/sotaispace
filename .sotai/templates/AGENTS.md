# AGENTS.md

<!-- Copy this file to the top of your project and fill it in. sotaispace reads
     it to build, deploy, and watch the project. Remove a section that does not
     apply: without "## Staging" nothing is deployed, and without
     "## Production" the operation phase is skipped. Never write secrets here;
     say where they are kept. -->

## Build and test

<!-- Use commands that leave the lock file as it is, where there are any: npm ci,
     cargo build --locked, uv sync --locked, dotnet restore --locked-mode,
     composer install. -->

- Build: `...`
- Unit test: `...`
- Lint and type check: `...`

## Staging

- URL: `https://stg.example.com`
- Deploy a branch: `...`
- Check that the deployment finished: `...`

## Production

- URL: `https://example.com`
- Read logs: `...`
- Read the database (read-only account): `...`

## Decisions

<!-- The basic choices of the project, with the reason: users, business,
     marketing, legal, security, technology, architecture, infrastructure,
     operation. sotaispace asks you when one is open, adds a line here in a pull
     request, and does not ask again. -->

## Corrections

<!-- sotaispace adds a line here, in a pull request, when you correct it in a way
     that will hold next time. Edit or remove them as you like. -->
