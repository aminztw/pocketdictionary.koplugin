# Repository Guidelines

## Commit Message & Git Policy

- Write **all** git commit messages, pull request titles, and tag annotations in **English**.
- Use Conventional Commits prefixes (`feat:`, `fix:`, `docs:`, `refactor:`, `test:`, `chore:`, `release:`).
- Do **not** include Chinese/CJK characters in commit messages (enforced locally by `.githooks/commit-msg` and in CI by `.github/workflows/ci.yml`).
- When cloning this repository on a new machine, enable the shared git hook once:

```sh
git config core.hooksPath .githooks
```
