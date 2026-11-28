# wpfidelity

A harness-agnostic testbench that reports where a `wp_pivot_flutter` control
differs from the real Windows Phone control, in units an agent can act on:
node, property, expected, actual and time. Tracking issue: #68.

- **Interface**: [CONTRACT.md](CONTRACT.md). Every command prints exactly one
  JSON object on stdout and exits 0 (pass), 1 (fidelity failures) or
  2 (tool or environment error).
- **Configuration**: [wpfidelity.toml](wpfidelity.toml). Put machine paths
  (for example `glance_app`) in `wpfidelity.local.toml`, which git ignores.

## Run

```sh
pip install -e tools/wpfidelity         # once; or set PYTHONPATH=tools/wpfidelity
python -m wpfidelity doctor
python -m wpfidelity check toggle-switch
```

## Test

```sh
python -m unittest discover -s tools/wpfidelity -p "test_*.py"
```
