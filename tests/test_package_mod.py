"""Check packager contents and that a failed build leaves existing ZIPs alone."""
from io import StringIO
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
from unittest.mock import patch
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "tools/package_mod.py").read_text(encoding="utf-8")
MODULE = "reframework/autorun/RiseRehydrated/stage_dissolve.lua"


def rejected(source, modules, mode, missing):
    with tempfile.TemporaryDirectory(prefix="rise-package-test-") as directory:
        root = Path(directory)
        (root / "tools").mkdir()
        (root / "tools/package_mod.py").write_text(source, encoding="utf-8")
        version = "1.3.0-preview.1" if mode == "--preview" else "1.3.0"
        (root / "reframework/autorun/RiseRehydrated").mkdir(parents=True)
        (root / "reframework/autorun/RiseRehydrated.lua").write_text(
            f'local VERSION = "{version}"\n', encoding="utf-8")
        (root / "modinfo.ini").write_text(
            f"Name=Rise Rehydrated\nVersion={version}\nScreenshot=thumbnail.png\n", encoding="utf-8")
        for name in modules:
            (root / name).write_text("return {}\n", encoding="utf-8")
        folder = "previews/1.3.0" if mode == "--preview" else ""
        archive = root / "dist" / folder / f"RiseRehydrated-v{version}.zip"
        archive.parent.mkdir(parents=True)
        original = b"existing archive must survive a failed contents check"
        archive.write_bytes(original)
        result = subprocess.run([sys.executable, str(root / "tools/package_mod.py"),
            *([mode] if mode else [])], capture_output=True, text=True, encoding="utf-8")
        assert result.returncode == 2, result.stderr
        assert "Lua modules missing from package list:" in result.stderr, result.stderr
        for name in missing:
            assert name in result.stderr, (name, result.stderr)
        assert archive.read_bytes() == original, "A missing module must not overwrite the existing ZIP"
        assert list((root / "dist").rglob("*.zip")) == [archive], "No other ZIP should be created"


def check_archive_contents(source=SOURCE):
    autorun = Path("reframework/autorun")
    entrypoint = autorun / "RiseRehydrated.lua"
    luts = Path("natives/STM/rise_rehydrated")
    fonts = Path("reframework/fonts/RiseRehydrated")
    license_entry = autorun / "RiseRehydrated/LICENSE.txt"
    license_bytes = (ROOT / "LICENSE").read_bytes()
    expected = {
        Path("modinfo.ini"), license_entry, Path("thumbnail.png"), entrypoint,
        fonts / "RiseRehydratedTitle.ttf", fonts / "OFL.txt", luts / "custom_lut/README.txt",
        *(luts / f"lut/ColorBoost_{size}.tex.28" for size in ("010", "025", "050")),
        *(path.relative_to(ROOT) for path in (ROOT / autorun / "RiseRehydrated").glob("*.lua")),
    }
    excluded = {Path("README.md"), Path("CHANGELOG.md"),
                *(path.relative_to(ROOT) for path in (ROOT / "docs").rglob("*") if path.is_file())}

    with tempfile.TemporaryDirectory(prefix="rise-distribution-test-") as directory:
        root = Path(directory)
        tool = root / "tools/package_mod.py"
        tool.parent.mkdir()
        tool.write_text(source, encoding="utf-8")
        for name in (expected - {license_entry}) | excluded:
            path = root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b"return {}" if name.suffix == ".lua" else b"fixture")
        (root / "LICENSE").write_bytes(license_bytes)
        package = runpy.run_path(str(tool))["main"]
        metadata = b"Name=Rise Rehydrated\nVersion=1.3.0\nScreenshot=thumbnail.png\n"
        (root / "modinfo.ini").write_bytes(metadata)
        for preview in (False, True):
            version = "1.3.0-preview.1" if preview else "1.3.0"
            lua_source = f'local VERSION = "{version}"\n'.encode("utf-8")
            (root / entrypoint).write_bytes(lua_source)
            argv = [str(tool), "--preview"] if preview else [str(tool)]
            with patch.object(sys, "argv", argv):
                package()
            folder = root / "dist"
            if preview:
                folder = folder / "previews" / "1.3.0"
            target = folder / f"RiseRehydrated-v{version}.zip"
            with ZipFile(target) as archive:
                names = archive.namelist()
                assert len(names) == len(expected) and set(names) == {n.as_posix() for n in expected}, (
                    "Unexpected ZIP entries or missing required files", names)
                for name in expected:
                    payload = archive.read(name.as_posix())
                    if name == license_entry:
                        assert payload == license_bytes, "Packaged license must match the repository LICENSE byte for byte"
                    elif name == Path("modinfo.ini") and preview:
                        assert payload == metadata.replace(b"Name=Rise Rehydrated", b"Name=Rise Rehydrated - Preview").replace(
                            b"Version=1.3.0", b"Version=1.3.0-preview.1")
                    else:
                        assert payload == (root / name).read_bytes()
            assert (root / entrypoint).read_bytes() == lua_source
            assert (root / "modinfo.ini").read_bytes() == metadata

            # A listed file that can't be read must not touch the ZIP that was just built.
            built = target.read_bytes()
            font_license = root / fonts / "OFL.txt"
            original = font_license.read_bytes()
            font_license.unlink()
            try:
                with patch.object(sys, "argv", argv), patch("sys.stderr", StringIO()):
                    package()
            except SystemExit as error:
                assert error.code == 2, error
            else:
                raise AssertionError("A missing listed file did not stop the build")
            font_license.write_bytes(original)
            assert target.read_bytes() == built, "A failed build must not overwrite the existing ZIP"
            assert not list(folder.glob(".package-*")), "A failed build must clean up its temporary folder"
    print("PASS package contents: release and preview ship the same files, with the Lua source unchanged")
    print("PASS package contents: a missing listed file stops the build and keeps the existing ZIP")


def check_verification():
    name = Path("reframework/autorun/RiseRehydrated.lua")
    build = runpy.run_path(str(ROOT / "tools/package_mod.py"))["build_archive"]

    class AlteredContents(ZipFile):
        def write(self, path, entry):
            super().writestr(entry, Path(path).read_bytes() + b" ")

    class MissingEntry(ZipFile):
        def namelist(self):
            return super().namelist()[1:]

    class DamagedEntry(ZipFile):
        def testzip(self):
            return name.as_posix()

    with tempfile.TemporaryDirectory(prefix="rise-verification-test-") as directory:
        root = Path(directory)
        (root / name).parent.mkdir(parents=True)
        (root / name).write_bytes(b"return {}")
        target = root / "dist/release.zip"
        target.parent.mkdir()
        target.write_bytes(b"existing archive")
        for altered, message in ((AlteredContents, "ZIP contents differ"),
                                 (MissingEntry, "verification failed"), (DamagedEntry, "verification failed")):
            with patch.dict(build.__globals__, ZipFile=altered):
                try:
                    build(root, [name], target, None)
                except ValueError as error:
                    assert message in str(error), error
                else:
                    raise AssertionError(f"{altered.__name__} passed verification")
            assert target.read_bytes() == b"existing archive", "A failed build must not overwrite the existing ZIP"
    print("PASS package contents: altered, missing or damaged entries stop the build and keep the existing ZIP")


def check_removed_nexus_option(source=SOURCE):
    with tempfile.TemporaryDirectory(prefix="rise-removed-option-test-") as directory:
        root = Path(directory)
        (root / "tools").mkdir()
        tool = root / "tools/package_mod.py"
        tool.write_text(source, encoding="utf-8")
        result = subprocess.run([sys.executable, str(tool), "--nexus"],
                                capture_output=True, text=True, encoding="utf-8")
        assert result.returncode == 2, result.stderr
        assert "unrecognized arguments: --nexus" in result.stderr, result.stderr
        assert not list(root.rglob("*.zip"))
    print("PASS package arguments: --nexus is rejected before creating a ZIP")


def main():
    entry = next(line for line in SOURCE.splitlines(keepends=True) if f'root / "{MODULE}"' in line)
    assert SOURCE.count(entry) == 1
    mutated = SOURCE.replace(entry, "")
    for mode in ("", "--preview"):
        rejected(mutated, [MODULE], mode, [MODULE])
    print("PASS package contents: omitted listed module is named before writing release or preview ZIPs")
    additions = ["reframework/autorun/RiseRehydrated/unlisted_one.lua",
        "reframework/autorun/RiseRehydrated/unlisted_two.lua"]
    rejected(SOURCE, additions, "--preview", additions)
    print("PASS package contents: newly added Lua modules must be included and all missing paths are reported")
    check_archive_contents()
    check_verification()
    check_removed_nexus_option()
    print("6 package tests passed")


if __name__ == "__main__":
    main()
