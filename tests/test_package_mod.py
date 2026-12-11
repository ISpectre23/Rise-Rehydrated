"""Check packager contents and rejection of invalid production bytecode."""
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


def check_production_guards():
    packager = runpy.run_path(str(ROOT / "tools/package_mod.py"))
    build = packager["build_archive"]
    autorun = packager["AUTORUN"]
    header = packager["LUA_HEADER"]
    name = autorun / "RiseRehydrated/lut.lua"
    relative = name.relative_to(autorun).as_posix()
    chunkname = ("@" + relative).encode("utf-8")
    good_chunk = header + b"\x01" + bytes([0x80 | (len(chunkname) + 1)]) + chunkname
    version_check = packager["compiler"]
    with patch("shutil.which", return_value=sys.executable), \
         patch.dict(version_check.__globals__, run_luac=lambda *_: "Lua 5.3.6"):
        try:
            version_check("luac")
        except ValueError as error:
            assert "must report Lua 5.4" in str(error)
        else:
            raise AssertionError("A Lua 5.3 compiler was accepted")
    print("PASS package bytecode: wrong luac version fails")

    check_path_leaks = packager["check_path_leaks"]
    check_path_leaks(good_chunk + b"\x00HTTPS://example.org/mod", relative, {})
    print("PASS package bytecode: URLs are not Windows drive paths")

    with tempfile.TemporaryDirectory(prefix="rise-bytecode-test-") as directory:
        root = Path(directory)
        source = root / name
        source.parent.mkdir(parents=True)
        source.write_bytes(b"return {}\n")
        target = root / "dist/release.zip"
        leaks = (
            (b"D:\\somewhere", "absolute path"),
            (b"x:/.hidden", "absolute path"),
            (b"/uSeRs/sample", "absolute path"),
            (b"\\HoMe\\sample", "absolute path"),
            (b"/LOCAL/Account-dir", "home directory"),
            (b"BUILD_ACCOUNT", "username"),
            (b"\\Work\\Repo", "repository path"),
        )
        invalid = (
            (b"return {}", "expected Lua 5.4 bytecode"),
            (good_chunk.replace(header, header[:-1] + bytes([header[-1] ^ 1]), 1), "expected Lua 5.4 bytecode"),
            (header + b"\x01\x80", "retain its relative source name"),
        )
        for compiled, message in (*invalid, *((good_chunk + b"\x00" + leak, label) for leak, label in leaks)):
            def fake_compile(executable, args, cwd):
                assert cwd != root / autorun
                assert args == ["-o", relative, relative], args
                (cwd / relative).write_bytes(compiled)

            with patch.dict(build.__globals__, run_luac=fake_compile, ROOT=Path("/work/repo")), \
                 patch("pathlib.Path.home", return_value=Path("/local/account-dir")), \
                 patch("getpass.getuser", return_value="build_account"):
                try:
                    build(root, [name], target, None, "luac")
                except ValueError as error:
                    assert relative in str(error) and message in str(error), error
                else:
                    raise AssertionError(f"Invalid bytecode passed the build guard: {message}")
            assert not list(target.parent.rglob("*.zip"))
            assert source.read_bytes() == b"return {}\n"
    print("PASS package bytecode: invalid chunks and path leaks stop the build before writing a ZIP")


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
        packager = runpy.run_path(str(tool))
        package = packager["main"]
        header = packager["LUA_HEADER"]

        def fake_luac(executable, args, cwd):
            if args[0] == "-o":
                _, output, relative = args
                assert output == relative and not Path(relative).is_absolute()
                chunkname = ("@" + relative).encode("utf-8")
                (cwd / relative).write_bytes(header + b"\x01" + bytes([0x80 | (len(chunkname) + 1)]) + chunkname)
            else:
                assert args[0] == "-p" and (cwd / args[1]).read_bytes().startswith(header)

        metadata = b"Name=Rise Rehydrated\nVersion=1.3.0\nScreenshot=thumbnail.png\n"
        (root / "modinfo.ini").write_bytes(metadata)
        for preview in (False, True):
            version = "1.3.0-preview.1" if preview else "1.3.0"
            lua_source = f'local VERSION = "{version}"\n'.encode("utf-8")
            (root / entrypoint).write_bytes(lua_source)
            argv = [str(tool), "--preview"] if preview else [str(tool)]
            with patch.object(sys, "argv", argv), \
                 patch.dict(package.__globals__, compiler=lambda _: ("luac", "Lua 5.4.3"), run_luac=fake_luac), \
                 patch("pathlib.Path.home", return_value=Path("/fixture/home-dir")), \
                 patch("getpass.getuser", return_value="fixture_account"):
                package()
            folder = root / "dist"
            if preview:
                folder = folder / "previews" / "1.3.0"
            with ZipFile(folder / f"RiseRehydrated-v{version}.zip") as archive:
                names = archive.namelist()
                assert len(names) == len(expected) and set(names) == {n.as_posix() for n in expected}, (
                    "Unexpected ZIP entries or missing required files", names)
                for name in expected:
                    payload = archive.read(name.as_posix())
                    if name == license_entry:
                        assert payload == license_bytes, "Packaged license must match the repository LICENSE byte for byte"
                    elif name.suffix == ".lua" and not preview:
                        assert payload.startswith(header)
                    elif name == Path("modinfo.ini") and preview:
                        assert payload == metadata.replace(b"Name=Rise Rehydrated", b"Name=Rise Rehydrated - Preview").replace(
                            b"Version=1.3.0", b"Version=1.3.0-preview.1")
                    else:
                        assert payload == (root / name).read_bytes()
            assert (root / entrypoint).read_bytes() == lua_source
            assert (root / "modinfo.ini").read_bytes() == metadata
    print("PASS package contents: release and preview contain the same exact distribution files")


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
    check_production_guards()
    check_archive_contents()
    check_removed_nexus_option()
    print("7 package tests passed")


if __name__ == "__main__":
    main()
