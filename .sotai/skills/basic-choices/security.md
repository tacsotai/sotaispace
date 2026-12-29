# Security

This side always matters, also for a small tool. Attacks run by themselves, so everything that can be reached from the internet is attacked, not only what is famous.

Settle:
- What is worth stealing, changing, or stopping? Personal data, money, accounts, secrets, computing power, the name of the company.
- Who could attack: anybody on the internet, a user, a former employee, a program it depends on?
- Every way in: pages, APIs, uploads, admin screens, webhooks, messages, imported files, texts given to a model. Close those that are not needed.
- Who may do what? Name the roles, and what each may see and change. Everything else is refused.
- How do users sign in? Prefer a proven service or library, with passkeys or a second factor for administrators. Never build it yourself.
- Where are secrets kept, and how are they changed?
- What happens after a break-in: how is it noticed, who is told, how is it stopped, and from where are the data restored?

Do not collect data that is not needed: what is not there cannot be stolen.

Follow the [security baseline](../security-baseline/SKILL.md) for how to build it. Write each protection as a condition that a test can check, such as "a user who asks for the invoice of another one gets 404". With personal data of many people, health data, or money, recommend a test by a professional before the release.
