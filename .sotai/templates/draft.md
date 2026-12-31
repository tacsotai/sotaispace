Write one construction issue. Somebody will build it from your text, without reading anything else. Other models write the other issues of the same request.

Reply with the text of the issue only. You have no tools, and need none: everything is below. A program checks your text, and tells you what to correct.

The text has these parts, in this order:

- the first line, exactly: Inception: #NUMBER
- `## What`: what will be built
- `## Why`
- `## Done when`: conditions that a test or a command can check
- `## Assumptions`: what you decided yourself, with the reason. A technology, service, or limit that is not named below belongs here
- `## Out of scope`
- the line `Sources:`, exactly like this, and directly below it one line for each source:

```
Sources:
- https://example.com/docs/page: "exact words from the page"
- #NUMBER: "exact words from the request"
```

- Copy the lines below `Sources:` from your part, without any change, and add no other one. They were compared with their pages. What none of them says goes to `## Assumptions`.
- "All issues of this request" lists the other issues. Name one by its number, such as #7, or by its title when it has no number yet. Never name it "part 5" or "issue 5".
- When issues that have a number must be built before this one, end the text with an empty line and a line like `Depends on: #7, #8`, without anything else in it. Otherwise leave that line out.
- Settle the unusual cases named in your part. Add another one only when a user is likely to meet it.
- Read "What", "Done when", and "Assumptions" once more against each other: none may break another one.
- Build nothing that your part does not ask for. Short is better than complete in every detail.
