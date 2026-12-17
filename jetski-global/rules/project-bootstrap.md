---
trigger: always_on
description: Require every new workspace or project to get a consistent name and bootstrap from the jetski-project-bootstrap template via the project-bootstrap skill.
---

# New Workspace & Project Bootstrap (`project-bootstrap`)

Anytime the user creates, starts, or initializes a new workspace or project — or opens a brand-new empty local folder (outside `/google/src/` and `/google/cog/`) with no `.git` directory — follow `~/.gemini/config/skills/project-bootstrap/SKILL.md`:

- **Require one `name` first:** Use the same `<name>` for the local project folder (`~/Projects/<name>`), the GitHub repository (`<user>/<name>`), the `README.md` project title, and `~/.config/<name>/.env` (when secrets are needed). Default to the current empty folder name if the user already opened one, or ask them to pick a name.
- **Always use the template:** Bootstrap every new repo from `<template-owner>/jetski-project-bootstrap` (`private` by default unless the user asks for `public`). Resolve `<template-owner>` from the local `~/Projects/jetski-project-bootstrap` `origin` remote or the URL the user provides.
- **Scope guard:** Do not trigger on existing populated repos, google3 CitC/Cog workspaces, or `jetski-project-bootstrap` itself.
