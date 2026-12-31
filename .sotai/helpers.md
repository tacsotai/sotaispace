# Work with a helper

The drafts of the construction issues are written without tools: by another model while you work, or by you between two sessions. Who writes sees no file, and gets only the request, `choices.md`, and the one file you write for the issue. What is not in there is missing in the draft.

## Share the parts

When you have decided how to split the request, and it becomes three issues or more, do this before the first draft. It is one step of the plan.

1. Write one file for each issue: `parts/1.md`, `parts/2.md`, and so on, in the work folder, in the order in which they are built. Each has:
   - `# <title of the issue>`
   - what has to be built, and what "Done when" has to check
   - what other issues expect from this one, and what it can expect from them, with their titles, never as "issue 5": the numbers do not exist yet. Use the same names for tables, fields, pages, and settings everywhere
   - rules that hold for every issue, such as security. Repeat them in each file
   - the facts it needs, each with its address and exact words from `sources.md`
   - the unusual cases from the [corner checklist](skills/corner-checklist/SKILL.md) that fit, and no others
2. Keep each file under 8000 bytes.
3. Run the command `share-parts`. From then on, do not change these files.

## Take one part after the other

For each issue, one step of the plan: "Create the issue of the next part".

1. Run the command `next-part`. It says which part is yours now. Never begin another one: the helper may be writing it.
2. If it names a draft, read it against the file of the part, and correct it: remove what nobody asked for, and settle what contradicts itself or other issues. Do not look up its facts again: the program compared the quotes with their pages. If there is no draft, write it yourself from the file of the part.
3. Name other issues by their numbers. `next-part` lists the ones that exist. Add the line `Depends on:`.
4. Create the issue with `create-issue`. Only then ask for the next part.
