"""Guard managed-object call sites while allowing reviewed metadata and value APIs."""
from pathlib import Path
import re
from collections import Counter

ROOT = Path(__file__).resolve().parents[1]
PATTERN = re.compile(r":\s*(get_address|get_type_definition|get_field|set_field|read_qword)\s*\(")

# Full source lines keep these exceptions tied to the reviewed receivers:
# RETypeDefinition metadata, buff Color ValueType, and LUT REResource.
ALLOWED = {'reframework/autorun/RiseRehydrated/buff_glow.lua|color:set_field("x",x*factor+0.0);color:set_field("y",y*factor+0.0);color:set_field("z",z*factor+0.0)': 3,
 'reframework/autorun/RiseRehydrated/buff_glow.lua|local function field(t,name) return t and t:get_field(name) end': 1,
 'reframework/autorun/RiseRehydrated/camera.lua|local function field(t,name) return t and t:get_field(name) end': 1,
 'reframework/autorun/RiseRehydrated/character_fade.lua|local function field(t,name) return t and t:get_field(name) end': 1,
 'reframework/autorun/RiseRehydrated/character_fill.lua|local field=control and control:get_field("<Intensity_PL>k__BackingField")': 1,
 'reframework/autorun/RiseRehydrated/environment.lua|local function field(td,name) return td and td:get_field(name) end': 1,
 'reframework/autorun/RiseRehydrated/environment_areas.lua|local function field(t,name) return t and t:get_field(name) end': 1,
 'reframework/autorun/RiseRehydrated/gather_glow.lua|local function field(t,name) return t and t:get_field(name) end': 1,
 'reframework/autorun/RiseRehydrated/image.lua|local ok, result = pcall(function() return td:get_field(name) end)': 1,
 'reframework/autorun/RiseRehydrated/lut.lua|if id==0 or id~=new_resource:get_address() then': 1,
 'reframework/autorun/RiseRehydrated/lut.lua|source_fields[i]=scene_type and scene_type:get_field("_ColorCube"..i)': 1,
 'reframework/autorun/RiseRehydrated/scene_protection.lua|instance_field=parent and parent:get_field("_Instance")': 1,
 'reframework/autorun/RiseRehydrated/scene_protection.lua|local field=enum:get_field(name)': 1,
 'reframework/autorun/RiseRehydrated/scene_protection.lua|status_field=manager:get_field("_CurrentStatus")': 1,
 'reframework/autorun/RiseRehydrated/scenery_fade.lua|descriptors[i]=td:get_field(name)': 1,
 'reframework/autorun/RiseRehydrated/stage_dissolve.lua|local function field(t,name) return assert(t:get_field(name),"Missing field "..name) end': 1,
 'reframework/autorun/RiseRehydrated/shadow_tweaks.lua|local function field(t,name) return t and t:get_field(name) end': 1}

def code_mask(source):
    """Preserve offsets and newlines while excluding Lua strings and comments."""
    chars = list(source)
    i = 0
    while i < len(source):
        start = i
        comment = source.startswith("--", i)
        token = i + 2 if comment else i
        long = re.match(r"\[(=*)\[", source[token:])
        if long:
            close = "]" + long[1] + "]"
            end = source.find(close, token + len(long[0]))
            i = len(source) if end < 0 else end + len(close)
        elif comment:
            end = source.find("\n", token)
            i = len(source) if end < 0 else end
        elif source[i] in ("'", '"'):
            quote = source[i]
            i += 1
            while i < len(source):
                if source[i] == "\\":
                    i += 2
                elif source[i] == quote:
                    i += 1
                    break
                else:
                    i += 1
        else:
            i += 1
            continue
        for n in range(start, min(i, len(source))):
            if chars[n] != "\n":
                chars[n] = " "
    return "".join(chars)


def violations(files):
    found = []
    counts = Counter()
    for path, source in files.items():
        lines = source.splitlines()
        for match in PATTERN.finditer(code_mask(source)):
            index = source.count("\n", 0, match.start())
            key = path + "|" + lines[index].strip()
            counts[key] += 1
            if counts[key] > ALLOWED.get(key, 0):
                found.append(f"{path}:{index + 1}: uncached managed call {match[1]}")
    return found


def main():
    files = {p.relative_to(ROOT).as_posix(): p.read_text(encoding="utf-8")
             for p in (ROOT / "reframework/autorun").rglob("*.lua")}
    assert not violations(files), "\n".join(violations(files))
    print("PASS managed call sites: runtime uses reviewed receiver APIs")
    for name in ("get_address", "get_type_definition", "get_field", "set_field", "read_qword"):
        assert violations({"new.lua": f"return object:{name}()"}), name
    print("PASS managed call sites: new per-object lookups are rejected")
    sample = '-- object:get_address()\nlocal s="object:get_field()"\nlocal t=[=[x:read_qword()]=]\n--[[x:set_field()]]'
    assert not violations({"sample.lua": sample})
    print("PASS managed call sites: comments and strings are excluded")
    for key, limit in ALLOWED.items():
        path, line = key.split("|", 1)
        assert violations({path: (line + "\n") * (limit + 1)}), key
    print("PASS managed call sites: exceptions cannot be duplicated freely")
    print("4 managed call site tests passed")


if __name__ == "__main__":
    main()
