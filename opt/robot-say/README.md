# robot-say

Shows the child robot from the [robot family](https://github.com/robot144/robots/blob/main/robot-family.md) saying a text.

This is a copy of `robot-say/` from [robot144/robots](https://github.com/robot144/robots).
The prebuilt binary `robot-say` in this folder is copied into every container as
`/usr/local/bin/robot-say`, for the welcome messages (see the `%files` section of
each `Apptainer.def`).

## Usage

```bash
robot-say "Hello, world!"
```

Several arguments are joined with spaces, long text is wrapped, and line breaks
in the text are kept.

## Rebuilding the binary

After changing the code, rebuild the binary and commit it together with the
source. You need Rust (`cargo`); the current binary was built with Rust from
conda-forge through pixi, for example from a pixi workspace with `rust` as a
dependency:

```bash
cd opt/robot-say
cargo build --release --locked      # or: pixi run --manifest-path /path/to/pixi.toml cargo ...
cp target/release/robot-say robot-say
./robot-say "it works"
```

The binary must run on the containers' Ubuntu 24.04 (glibc 2.39). The current one
needs glibc 2.28 or newer and uses the system `libgcc_s`. Rust from conda-forge
builds against an old glibc, so its binaries run there; a binary built on a system
with a newer glibc than the containers' may not.
