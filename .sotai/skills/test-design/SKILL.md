---
name: test-design
description: Decide what to test and how. Use when writing unit tests or staging test cases.
---

# Test design

- Trace both ways: every "Done when" condition has at least one test, and every test belongs to a condition or to existing behavior that the change could break.
- For each behavior, test the normal case, at least one error, and the limits. Take the unusual cases from the [corner checklist](../corner-checklist/SKILL.md).
- A test must be able to fail. Break the code for a moment, or run the test before the fix, and see it fail.
- Fix the code, not the test. Never delete, skip, or loosen a test, a lint rule, or a coverage limit to get a pass. When the test itself is wrong, say why in the commit.
- Each test prepares its own data, cleans up, and passes alone and in any order. Use no real personal data.
- Never report a test you did not run as passed.

## Properties

When the project has a property-based testing library, or the logic is worth adding one, test rules over generated inputs as well as examples:

| Property | Example |
|---|---|
| Round trip | Reading back what was written gives the same value |
| Invariant | Sorting keeps every element; a balance never goes below zero |
| Same result twice | Removing duplicates again changes nothing |
| Any order | Adding a and b equals adding b and a |
| Second opinion | The fast version agrees with a simple, slow one |

When one fails, keep the smallest failing input as an ordinary test.
