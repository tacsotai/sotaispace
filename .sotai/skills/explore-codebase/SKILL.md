---
name: explore-codebase
description: Understand an existing project before planning or changing it. Use when an issue touches code that is already there.
---

# Explore the codebase

## Find your way

1. Start from the files that declare the project: the README, `AGENTS.md`, the package or build file, the container file, the CI settings. They name the language, the framework, and the commands.
2. Skip what nobody wrote by hand: dependencies, build output, caches, and whatever `.gitignore` names.
3. Follow the request through the code, from where it enters (a page, an endpoint, a command, a job) to where the data is kept.
4. Note the conventions next to the place you will change: naming, structure, error handling, tests.

## Before you change anything

1. **Blast radius:** list the files you will change, and for each one who uses it: callers, tests, settings, other projects. Pay most attention to shared functions, public APIs, and data formats.
2. **Baseline:** run the build and the tests before the first change, and write down what already fails. Afterwards, a new failure is yours; an old one goes into the pull request description.

## While you change it

- Match the code around it, even if you would do it another way.
- Leave unrelated code alone. Report what you notice instead.
- Keep existing signatures, formats, and settings working. Give a new setting a default that keeps today's behavior.
- When you change what a function returns or a schema, update every user of it, and add the migration.
