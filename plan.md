# CliCodingAgents Plan

## Goal

Provide a safe, sandboxed way to try and compare CLI-based LLM coding agents (Copilot CLI, Codex CLI, Mistral Vibe CLI, Claude Code, Antigravity CLI, Lumo Code CLI), each packaged as an Apptainer container, so they can be evaluated without risking the host system or exposing more data than intended. See [README.md](README.md) for full rationale.


Shared infrastructure already in place across all containers:
- Isolated `.apptainer-home` per container, host cwd mounted at the same absolute path as on the host
- `pixi` for Python/R/native package management inside containers
- X11/`DISPLAY` passthrough for GUI tools (e.g. matplotlib)
- NVIDIA GPU passthrough (`--nv`) auto-detected via `nvidia-smi`
- `build.sh` / `clean.sh` for building all containers and resetting state

## Check after making changes

- **Keep launcher scripts in sync.** The `bash_<agent>.sh` scripts share a common pattern (mount, home isolation, X11, `--nv` GPU detection); when one is fixed or improved, check whether the fix applies to the others.
- **Do containers still compile cleanly** Note that this cannot be done from within a container. Prompt me (user) to check this.

## Out of scope (for now)

- Non-CLI agents (VSCode extensions, web-based chat) — this repo is specifically about the CLI/container story.
- Deep evaluation/benchmarking harness — current testing is manual.
- Aider or other agents not already listed in the status tables above, unless a specific need arises.

## TODO / Next steps

- [x] **Define generic first-run bootstrap behavior for mounted workspaces**
  - [x] **Create draft for bootstrap script for github-copilot**
  - [x] **add python and a pixi run python shortcut to ~/bin**
  - [x] **work on a generic AGENTS.md**
- [x] **Make container working directories match the host `pwd`**
  - [x] **Modify `copilot-cli/bash_copilot.sh` so the container starts in the same working directory as the host `pwd`**
  - [x] **Add support for binding additional folders, with optional read-only mounts**
- [x] **Fix the other agents, based on copilot template**
  - [x] claude
  - [x] codex
  - [x] mistral
  - [x] antigravity
- [x] **make installation easier**
  - [x] **generate container images and push them to ghcr.io**
  - [x] **automatically pull image if missing**
  - [x] **test curl install and add it to the README.md**
- [x] **Add Proton Lumo Code CLI (`lumo-cli/`)**
  - [x] **Create Apptainer.def, build, launcher and push scripts from the claude-cli template**
  - [x] **Build image and test that `lumo` runs**
  - [x] **Document in README.md and CONTAINER_IMAGES.md**
  - [x] **Push image to ghcr.io and make the package public**
  - [x] **Test curl quick install of `bash_lumo.sh`**
  - [x] **Test `lumo login` inside the container**
  - [x] **Check whether Lumo reads AGENTS.md (yes, at startup — no symlink needed)**
- [ ] **Move domain knowledge into installable skills**
  - [x] **Add `gh` for skill management**
  - [x] **Create a dummy skill and document it**
  - [ ] **Move Delft3D-specific skills to an external repo**
  - [ ] **Install skills after container startup using `gh`**
