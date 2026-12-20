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

- **Launcher changes go in `start_agent.sh`.** It handles all agents; the per-agent `bash_<agent>.sh` scripts are deprecated.
- **Keep the `Apptainer.def` files in sync.** Shared parts (bwrap wrapper, epiphany, robot-say) are repeated in each one.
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
- [ ] **One launcher for all agents (`start_agent.sh`)**
  - [x] **Create `start_agent.sh` and document it in README.md**
  - [x] **Add `robot-say` welcome message**
  - [ ] **Remove the deprecated `bash_<agent>.sh` scripts and update AGENTS.md**
- [ ] **Browser and sandbox fixes in all images**
  - [x] **Fix library path clashes**
  - [x] **Add epiphany browser and the `bwrap` wrapper to every `Apptainer.def`**
  - [x] **Test robot-say and epiphany in the claude image**
  - [x] **Rebuild the other images with robot-say**
  - [ ] **Test the rebuilt images**
  - [ ] **Clear the npm cache in `codex-cli/Apptainer.def` (saves about 156 MiB)**
  - [ ] **Push the updated images to ghcr.io**
- [ ] **Multi-agent container (`multi-cli/`): one agent starts another, e.g. as a judge**
  - [x] **Create Apptainer.def, build and push scripts, and add `multi` to `start_agent.sh`**
  - [x] **First version with Claude, Codex and Mistral: built, tested that Claude can start the others, pushed (934 MiB)**
  - [x] **Change to all agents except Codex, rebuild and test that it works (899 MiB)**
  - [x] **Push the new image to ghcr.io (public)**
  - [ ] **Check how `copilot`, `agy` and `lumo` run non-interactively, and whether Claude can start them**
  - [ ] **Extend `agent-runner` (in `local_library_skills`): Mistral and Copilot adapters first, separate judge vendor, read-only judge, correct vendor when nested, depth limit**
  - [ ] **First experiment: Claude as subject with Mistral as judge, then swap the roles**
  - [ ] **Later: add Codex too (about 1.1 GB), e.g. by building with GitHub Actions. If Codex has to start Claude, its sandbox needs `network_access = true`**
- [ ] **Move domain knowledge into installable skills** (Delft3D part on hold since 2026-12-13)
  - [x] **Add `gh` for skill management**
  - [x] **Create a dummy skill and document it**
  - [ ] **Move Delft3D-specific skills to an external repo**
  - [ ] **Install skills after container startup using `gh`**
