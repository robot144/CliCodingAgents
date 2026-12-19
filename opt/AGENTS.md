# AGENTS.md

This workspace is intended to be used with CLI coding agents inside the Apptainer containers from `CliCodingAgents`.

## Workspace bootstrap defaults

- Python environments are managed with `pixi`.
- If no `pixi.toml` exists, the container bootstrap may create a minimal default one.
- If no `.pixi` environment exists yet, the bootstrap may run `pixi install`.
- The container bootstrap also installs `python` and `python3` shims in `$HOME/bin` that forward to `pixi run python`.

## Working assumptions for agents

- Prefer working with files in the current mounted project directory.
- Treat user files and local changes as authoritative; do not overwrite them casually.
- If an `AGENTS.md`, `pyproject.toml`, or `pixi.toml` already exists in the project, prefer that project-specific configuration over container defaults.

## Julia via pixi and juliaup

- Julia is not pre-installed. Install it per project through `pixi` with `juliaup`:

  ```bash
  pixi add juliaup        # adds juliaup to pixi.toml
  pixi run julia          # first run downloads the latest Julia release
  pixi run juliaup add 1.11 && pixi run juliaup default 1.11   # optional: pin a version
  ```

- Julia versions and packages are stored under `$HOME/.julia`, which lives in `.apptainer-home` and persists across container sessions.
- Run Julia scripts with `pixi run julia script.jl`, or start a `pixi shell` first.

## Web browser

- The Epiphany web browser is installed. Open a page or a local file with `epiphany <url>` or `x-www-browser <url>` (for example `epiphany file://$PWD/plot.html`). `xdg-open` may not be available.
- It needs a graphical display. If it does not open, pass the session variables explicitly, for example:
  `DISPLAY="$DISPLAY" XAUTHORITY="$XAUTHORITY" DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" epiphany <url> &`
- Start it in the background (`&`) so it does not block, and only open files from the mounted project folders.
- If no display is available, say so and give the user the path or URL to open themselves.

## Useful commands

```bash
pixi install
pixi run python script.py
pixi shell
pixi run julia script.jl
epiphany file://$PWD/index.html &
```
