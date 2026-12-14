# Security Policy

## Supported versions

Security fixes go into the latest release. There are no long-term support
branches yet.

## Reporting a vulnerability

Please do not open a public issue. Report it privately by either:

- GitHub's private vulnerability reporting, on the repository's **Security**
  tab ("Report a vulnerability"), or
- email to commercial@durableprogramming.com with "SECURITY" in the subject.

Include the version and a minimal script that shows the problem. We reply
within 48 hours, agree on a disclosure date with you, and credit you in the
changelog unless you would rather we didn't.

## What counts

The library parses and edits source strings; it never evaluates them and
never touches the file system. Running code from a parsed source, or an edit
that changes bytes outside its target, is a vulnerability. Other wrong
results are bugs; please open a normal issue.
