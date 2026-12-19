---
name: security-baseline
description: Security rules for design, code, and review. Use when an issue touches input from outside, accounts, personal data, secrets, dependencies, or infrastructure.
---

# Security baseline

Apply the parts that fit what this issue adds or changes. A rule that applies and is not met blocks the pull request. A gap that was there before is not yours to fix here: report it without details that help an attacker, since the repository may be public.

## First, think like an attacker

For each new way in and each new flow of data, ask: can somebody pretend to be another user, change the data, deny what they did, read what they should not, bring it down, or gain more rights? Give each realistic answer a countermeasure and a test.

## Input and output

- Validate type, length, format, and size on the server. Limit the size of requests.
- Never build SQL, shell commands, or paths by joining strings with input. Use parameters.
- Escape output for where it goes. Never load untrusted data with a format that can run code.

## Access

- Everything needs a login unless it is meant to be public.
- Check on the server, for every object, that this user may read or change it, also in lists, search, and exports.
- Allow only known origins on endpoints that need a login. Verify a token's signature, expiry, audience, and issuer on each request.
- Hash passwords with an algorithm made for them. Slow down repeated login failures. Set `Secure`, `HttpOnly`, and `SameSite` on session cookies, and end sessions on logout.

## Secrets and personal data

- Keep secrets in a secret store or the environment, never in code, logs, or URLs.
- Collect only the data you need, say how long it is kept, and keep it out of logs.
- Encrypt data in transit, and at rest where the platform offers it.

## Errors and limits

- When a check fails or crashes, refuse. Show users a general message, and keep the details in the log.
- Give every outside call a timeout and an error path. Limit how often public endpoints can be called.
- Log security events, such as failed logins and refused access, with time and request ID.

## Web pages

- Send `Content-Security-Policy`, `Strict-Transport-Security`, `X-Content-Type-Options: nosniff`, and `Referrer-Policy`, and control who may embed the page.
- Pin scripts from other servers with an integrity hash.

## Dependencies and infrastructure

- Add a dependency only when it is needed, maintained, and under a fitting license. Check that the name is the real package. Commit the lock file, and run the project's vulnerability check.
- Give roles and tokens only the rights they use. Open only the ports that are needed. Block public access to storage unless it is meant to be public.
- Pin versions in container and CI files instead of `latest`. Leave no default password, sample page, or debug mode.
