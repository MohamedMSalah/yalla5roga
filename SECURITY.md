# Security policy

[December hardening report](docs/audit/SECURITY_HARDENING_2026_12.md) · [Authorization matrix](docs/audit/SECURITY_AUTHORIZATION_MATRIX.md) · [Private chat proposal](docs/audit/CHAT_E2EE_PROPOSAL.md)

## Reporting a vulnerability

Contact the repository maintainers through a private channel you already use with them. If GitHub private vulnerability reporting is enabled for the repository, use that channel. Include the affected revision, the impact, and minimal redacted evidence. Keep credentials, personal data, location coordinates, and sensitive logs out of issues, pull requests and attachments.

## Handling credentials and data

- Copy [the blank environment example](.env.example) into a private profile. Put deployed credentials in the host's secret store. Keep database exports, signing keys, service-account files and recovery artifacts out of Git.
- Use the Android wrapper to forward the allowlisted client values. Use the matching native Firebase registrations with appropriate API restrictions.
- Use dedicated development targets and roles. Check the configured Firebase project, database, R2 buckets and ingress before using hosted credentials.
- For a suspected credential disclosure, restrict access, rotate or revoke the credential at its provider, review relevant access logs, and coordinate repository-history remediation with the maintainer.

[Environment and service setup](docs/development/ENVIRONMENT_CONFIGURATION.md) · [Deployment checks](docs/development/PRODUCTION_DEPLOYMENT.md)
