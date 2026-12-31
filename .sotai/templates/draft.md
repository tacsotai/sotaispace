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

- Quote only words that stand below, with the address that stands there. `#NUMBER` is the request: quote it only from the section "The request".
- The numbers of the other issues are not known yet: name them by their title, never as "issue 5", and write no line "Depends on:".
- Settle the unusual cases named in your part. Add another one only when a user is likely to meet it.
- Read "What", "Done when", and "Assumptions" once more against each other: none may break another one.
- Build nothing that your part does not ask for. Short is better than complete in every detail.
