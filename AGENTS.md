# SKYLON Competition Update

Continue work in this repository. Preserve accounts, balances, operations, gifts, achievements and administrative rights.

- Make routine implementation, design and tooling decisions independently.
- Carry each feature through the existing web and Android entry points where applicable. Use server-side validation, RLS and idempotent transactions for payments and rewards.
- Use the supplied artwork first. Create missing assets or use resources with an appropriate license. Keep unapproved financial parameters out of production.
- Verify implementation against Staging. Diagnose and retry failures. Report which tests ran and what they demonstrated.
- Keep production deployment gated on verification and a backup. Keep credentials out of code and client bundles. Confirm real payments only through verified provider notifications.
- When an external requirement blocks a feature, finish its independent work and continue with other requirements. Consolidate requests only for actions that require the owner.
- Update PROJECT_STATUS.md after significant work, including exact deployment and test status. Treat signed builds as intermediate until release criteria are met.
