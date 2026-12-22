"""Run the Lua behavior suite without launching the game."""
from pathlib import Path
import argparse
import os
import runpy
import sys

# Resolve from the script path so the caller's working directory does not matter.
ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--deps", type=Path, help="Directory containing an existing Lupa installation.")
args = parser.parse_args()
if args.deps:
    dependencies = args.deps.expanduser().resolve()
    if not dependencies.is_dir():
        parser.error("The dependency directory does not exist. Choose a directory containing Lupa.")
    sys.path.insert(0, str(dependencies))
try:
    from lupa.lua54 import LuaRuntime
except ImportError:
    parser.exit(1, "Lupa is unavailable, so the tests could not start. Install requirements-dev.txt in your Python environment or select an installation with --deps.\n")

os.chdir(ROOT)
runpy.run_path(str(ROOT / "tests/test_managed_calls.py"), run_name="__main__")
runpy.run_path(str(ROOT / "tests/test_package_mod.py"), run_name="__main__")
runpy.run_path(str(ROOT / "tests/test_comparison_viewer.py"), run_name="__main__")
for suite in ("test_managed.lua", "test_settings.lua", "test_persistence.lua", "test_preset_camera.lua", "test_preset_files.lua", "test_mod.lua", "test_sharpening.lua", "test_scenery_fade.lua", "test_stage_dissolve.lua", "test_hooks.lua", "test_character_fade.lua", "test_character_fill.lua", "test_camera.lua", "test_buff_glow.lua", "test_gather_glow.lua", "test_shadows.lua", "test_shadow_tweaks.lua", "test_shadow_distances.lua", "test_shadow_distance_errors.lua", "test_prebaked.lua", "test_shadow_lifetime.lua", "test_menu.lua", "test_lut.lua", "test_atmosphere.lua", "test_lut_catalog.lua", "test_custom_luts.lua", "test_environment.lua", "test_interval.lua", "test_environment_areas.lua"):
    runtime = LuaRuntime()
    runtime.execute("package.path = 'reframework/autorun/?.lua;' .. package.path")
    runtime.execute("REManagedObject = assert(loadfile('tests/managed_host.lua'))()")
    runtime.execute((ROOT / "tests" / suite).read_text(encoding="utf-8"))
