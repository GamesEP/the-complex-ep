# .claude/skills/

Project skills, one folder per skill with a `SKILL.md` inside. Claude Code discovers them
automatically; nothing has to be registered.

**This is the canonical location, and opencode reads it too** — `opencode.json` lists both this
folder and `.opencode/skills/` under `skills.paths`, so a skill written once is available in
both. Two hand-maintained copies of the same instructions drift the first time one is edited,
which is the same reason `AGENTS.md` points at `CLAUDE.md` instead of repeating it.

| | |
|---|---|
| `design-doc` | Interview the user and write `plans/gdd/` — the first thing a new game does |
| `doc-drift` | Check `docs/` and `plans/gdd/` against the code, and report what disagrees |
| `blender-*` | 32 vendored Blender skills (see below) — start from `blender-core` |

Good candidates for a new one are the repeatable, get-it-wrong-once procedures a project
accumulates: importing a map export, re-sampling spawns, cutting a release. Anything that is a
*rule* rather than a *procedure* belongs in `CLAUDE.md`, which is always loaded.

## Vendored: `blender-*`

The `blender-*` folders are [EL4CTEO/blender-skills](https://github.com/EL4CTEO/blender-skills)
v2.0.0 (commit `ab56338`, MIT, see `blender-skills.LICENSE`), for authoring the Blender-owned
enemy rigs and other `assets/` work. They are **third-party and never hand-edited**, so they are
the one exception to "one copy": the same folders are mirrored into `.agents/skills/`, which is
where Antigravity (and Codex) look, and which cannot be a symlink for the Windows reason in
`AGENTS.md`. Update both copies together by re-running the upstream installer from a checkout of
the new tag:

```bash
./install/install.sh --agent claude --agent agents --project <this repo> --copy
```

They need Python 3.9+ and Blender 5.2 LTS/5.3 on the machine (`BLENDER_EXE` picks the binary).
