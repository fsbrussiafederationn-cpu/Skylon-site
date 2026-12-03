# SKYLON

- Record each completed SKYLON change in **Developer Environment → Changelog**. Include the affected area, reason, changed files, verification results, and commit or version when available.
- State where the change was verified or deployed. Distinguish local checks, staging migrations, and production releases. Update the existing entry when the rollout status changes.
- In release notes, show who made the change, date and time with a time zone, tools used, elapsed execution time, and an operation ID. Keep the same ID when updating the release record.
- To show a release's metadata in the Changelog details panel, end its description with a separate Markdown list using the labels `Исполнитель`, `Начало работы`, `Выкладка проверена`, `Длительность работы`, `Инструменты`, `ID операции`, and optionally `ID выкладки Vercel`. Format each list item as `- **Label** value` and use a UUID in backticks for the operation ID.
- Use an authorized workspace account. If access is blocked, prepare the entry and report its publication as pending. Do not copy secrets, player data, or sensitive implementation details into the changelog.
