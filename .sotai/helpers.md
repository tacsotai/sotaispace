# Work with a helper

Another model, the helper, writes drafts of the construction issues while you work. It sees no file, and gets only the request, `choices.md`, the titles of all issues, and the one file you write for the issue. What is not in there is missing in the draft. When you work one step at a time, you get no more than that either: between two sessions, sotaispace lets you write or correct each issue from it, without tools, and creates the issue.

## Share the parts

When you have decided how to split the request, and it becomes three issues or more, do this before the first draft. It is one step of the plan.

1. Write one file for each issue: `parts/1.md`, `parts/2.md`, and so on, in the work folder, in the order in which they are built. Each has:
   - `# <title of the issue>`
   - what has to be built, and what "Done when" has to check
   - what other issues expect from this one, and what it can expect from them, with their titles, never as "issue 5": the numbers do not exist yet. Use the same names for tables, fields, pages, and settings everywhere
   - rules that hold for every issue, such as security. Repeat them in each file
   - the unusual cases from the [corner checklist](skills/corner-checklist/SKILL.md) that fit, and no others
   - at the end the line `Sources:`, and below it one line for each fact, in the form that [Inception](inception.md#3-construction-issues) shows, with exact words from `sources.md`. `choices.md` and `sources.md` themselves are no sources
2. Keep each file under 8000 bytes.
3. Run the command `share-parts`. It compares every quote with its page, file, or issue, and says what to correct: whoever writes the draft cannot look anything up. When the parts are shared, do not change these files any more.

## Take one part after the other

When you work one step at a time, this is a single step of the plan: "Create the issues of all parts". sotaispace has done it before your session, except for a part that failed. When you handle an issue in one session, you do all of it.

1. Run the command `next-part`. It says which part is yours now. Never begin another one: the helper may be writing it.
2. If it names a draft, read it against the file of the part, and correct it: remove what nobody asked for, and settle what contradicts itself or other issues. Do not look up its facts again: the program compared the quotes with their pages. If there is no draft, write it yourself from the file of the part.
3. Name other issues by their numbers. `next-part` lists the ones that exist. Add the line `Depends on:`.
4. Create the issue with `create-issue`. Only then ask for the next part.
