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

## Home folder and host paths

- Inside the container, `~` and `$HOME` are the project's `.apptainer-home`, not the user's home on the host. A file `THIS_IS_NOT_THE_REAL_HOME_OF_THE_HOST` in `~` is a reminder of this.
- Folders mounted from the host keep their host path. When a user mentions a path such as `~/Nextcloud/data`, they mean their host home: inside the container, use `~/host/Nextcloud/data`, `$HOST_HOME/Nextcloud/data` or the full path.
- `~/host` is a link to the host home path, and `$HOST_HOME` contains that path. Only mounted folders appear there; the rest of the host home is not available. If a folder is missing, ask the user to mount it (`start_agent.sh <agent> --bind-ro <path>`) instead of searching for it elsewhere.
- Extra mounted folders are listed in `binds.txt` (read-write) and `binds-ro.txt` (read-only) in the project folder, if present. Do not try to write to read-only folders.
- Avoid commands that follow links through `~/host`, such as `find -L ~`, which can see the project twice.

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
