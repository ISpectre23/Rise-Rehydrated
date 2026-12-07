"""Check the shipped mod's API contract against selected blocks of the supplied dump."""
import argparse
import json
import mmap
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("dump", type=Path, help="Path to a Monster Hunter Rise il2cpp_dump.json.")
parser.add_argument("--output", type=Path, default=ROOT / ".local/api_contract.json",
                    help="Destination for selected type metadata (default: .local/api_contract.json).")
args = parser.parse_args()
DUMP = args.dump.expanduser().resolve()
if not DUMP.is_file():
    parser.error("The Rise dump was not found. Supply the path to il2cpp_dump.json.")

# Type selection -------------------------------------------------------------
NAMES = [
    "snow.SnowPostEffectParam",
    "snow.SnowPostEffectParam.SnowToneMapping",
    "via.render.DisplaySettings",
    "via.render.ToneMapping.AutoExposure",
    "via.render.ToneMapping",
    "via.render.Renderer", "via.render.RenderConfig", "via.render.RenderConfig.SharpnessType",
    "snow.SnowPostEffectParam.PostEffectBase`1<via.render.ToneMapping>",
    "snow.camera.CameraDissolveStage",
    "via.render.LDRPostProcess", "via.render.LDRColorCorrect", "via.render.LDRPath",
    "via.render.TextureResourceHolder", "via.ResourceHolder", "snow.SnowPostEffectParam.SnowLDRPostProcess",
    "snow.SnowPostEffectParam.PostEffectBase`1<via.render.LDRPostProcess>",
    "snow.SnowPostEffectParam.SnowSoftBloom", "snow.SnowPostEffectParam.SnowFog",
    "snow.SnowPostEffectParam.PostEffectBase`1<via.render.SoftBloom>",
    "snow.SnowPostEffectParam.PostEffectBase`1<via.render.Fog>",
    "via.render.SoftBloom", "via.render.Fog", "via.Float3",
    "via.SceneManager", "via.Scene", "via.Camera", "via.render.DirectionalLight",
    "snow.StmOptionManager", "snow.StmOptionDataContainer", "snow.StmOptionDef.DynamicShadowOption",
    "via.render.LightRenderer", "via.render.ShadowResolution", "via.Float4",
    "snow.stage.StageLightManager", "snow.stage.StageLightManager.MainDirectionalLight",
    "System.Collections.Generic.List`1<snow.stage.StageLightManager.MainDirectionalLight>",
    "snow.player.PlayerEffectControl", "snow.player.PlayerEffectControl.PowerUpID",
    "snow.player.PlayerBase", "snow.player.PlayerQuestBase", "snow.player.PlayerMaterialCtrl",
    "snow.player.PlayerUserDataQuestCommon",
    "snow.otomo.OtomoEffectCtrl", "snow.otomo.OtomoEffectCtrl.PowerUpID",
    "snow.otomo.OtomoBase", "snow.otomo.OtomoQuestBase", "snow.otomo.OtomoMaterialCtrl",
    "snow.otomo.OtomoDef.OtVariation", "snow.otomo.OtBaseUserData", "snow.otomo.OtCommonFreeUseParam",
    "snow.stage.props.PopMaterialController", "snow.stage.props.PopMaterialControlSettingData",
    "snow.stage.StageDef.MaterialParamGroup", "System.Collections.Generic.List`1<snow.stage.StageDef.MaterialParamGroup>",
    "System.Collections.Generic.List`1<System.String>",
    "System.Array", "via.Component[]", "via.Component", "via.GameObject",
    "via.vec3", "snow.CameraManager", "snow.CameraManager.CameraType",
    "snow.camera.PlayerCamera", "snow.camera.CameraSuggestion_PlayerCamera", "snow.camera.AimModeCamera",
    "snow.camera.PlayerCameraActionCtrl", "snow.camera.PlayerCameraActionCtrl.ActionId",
    "snow.camera.FsmCameraParamData_Base.DataType", "snow.player.PlayerManager",
    "snow.camera.CameraParam_UserData", "snow.camera.CameraParam_UserData.ReflectCameraOffset",
    "snow.camera.CameraUserData_OptionMenuCameraOffset",
    "snow.SnowGameManager", "snow.SnowGameManager.StatusType", "snow.eventcut.EventManager",
    "snow.player.DissolveControlType", "snow.otomo.OtomoQuestParam",
    "snow.otomo.OtomoMaterialCtrl.DissolveMode", "snow.otomo.OtomoMaterialCtrl.DissolveType",
    "snow.otomo.OtomoDef.DogRideState", "snow.npc.NpcDissolve",
    "snow.SnowSingletonBehaviorRoot`1<snow.player.PlayerManager>",
]

# Metadata extraction --------------------------------------------------------
# Byte offsets avoid parsing the entire dump just to inspect these types.
pattern = '^    "(' + '|'.join(re.escape(n) for n in NAMES) + ')": \\{'
result = subprocess.run(
    ["rg", "--byte-offset", "--only-matching", "--no-heading", "--color", "never", pattern,
     str(DUMP)],
    check=True, capture_output=True, encoding="utf-8",
)
types = {}
offsets = {}
for line in result.stdout.splitlines():
    offset, text = line.split(":", 1)
    offsets[re.search(r'"([^"]+)"', text)[1]] = int(offset)
with DUMP.open("rb") as file:
    with mmap.mmap(file.fileno(), 0, access=mmap.ACCESS_READ) as data:
        for name in NAMES:
            start = offsets[name]
            end = data.find(b'\n    },', start)
            assert end > start, name
            types[name] = json.loads(b'{' + data[start:end+6] + b'}')[name]

# API contracts --------------------------------------------------------------
root, tone, display, enum = (types[n] for n in NAMES[:4])
for data, key, expected in [
    (root,"_SnowToneMapping",NAMES[1]),
    (tone,"_Enable","System.Boolean"),
    (tone,"_Contrast","System.Single"), (tone,"_Ev","System.Single"),
    (tone,"_AutoExposure",NAMES[3]),
]:
    assert data["fields"][key]["type"] == expected, key

def method(data, name, params=None):
    matches = [v for k,v in data["methods"].items() if re.fullmatch(re.escape(name)+r"\d+", k)
               and (params is None or [p["type"] for p in v.get("params", [])] == params)]
    assert len(matches) == 1, name
    return matches[0]

late = method(root,"lateUpdate")
assert late["returns"]["type"] == "System.Void"
assert "Static" not in late["flags"]
for prop in ["Gamma","OutputLowerLimit","OutputUpperLimit"]:
    getter, setter = method(display,"get_"+prop), method(display,"set_"+prop)
    assert "Static" in getter["flags"] and "Static" in setter["flags"]
    assert getter["returns"]["type"] == "System.Single"
    assert [p["type"] for p in setter["params"]] == ["System.Single"]
hdr = method(display,"get_HDRMode")
assert "Static" in hdr["flags"] and hdr["returns"]["type"] == "System.Boolean"
assert {key:enum["fields"][key]["default"] for key in ("Enable","FixedEnable","Disable")} == {
    "Enable":0,"FixedEnable":1,"Disable":2,
}
def signature(type_name, name, params, returns, static=False):
    m=method(types[type_name],name,params)
    assert [p["type"] for p in m.get("params",[])]==params,(type_name,name,"params")
    assert m["returns"]["type"]==returns,(type_name,name,"returns")
    assert ("Static" in m.get("flags",""))==static,(type_name,name,"static")

for prop,typ in [("Sharpness","System.Single")]:
    signature("via.render.ToneMapping","get_"+prop,[],typ)
    signature("via.render.ToneMapping","set_"+prop,[typ],"System.Void")
signature("via.render.Renderer","get_RenderConfig",[],"via.render.RenderConfig",True)
signature("via.render.RenderConfig","get_DynamicShadowEnable",[],"System.Boolean")
assert types["snow.StmOptionManager"]["parent"]=="snow.SnowSingletonBehaviorRoot`1<snow.StmOptionManager>"
signature("snow.StmOptionManager","get_StmOptionDataContainer",[],"snow.StmOptionDataContainer")
signature("snow.StmOptionDataContainer","getDynamicShadowOption",[],"snow.StmOptionDef.DynamicShadowOption")
assert {key:types["snow.StmOptionDef.DynamicShadowOption"]["fields"][key]["default"]
        for key in ("OFF","ON")}=={"OFF":0,"ON":1}
for prefix,params,returns in [("get_",[],"via.render.RenderConfig.SharpnessType"),("set_",["via.render.RenderConfig.SharpnessType"],"System.Void")]:
    signature("via.render.RenderConfig",prefix+"SharpnessSetting",params,returns)
for component in ("ToneMapping",):
    signature("snow.SnowPostEffectParam.PostEffectBase`1<via.render."+component+">","getComponent",[],"via.render."+component)
for type_name,key,value in [
    ("via.render.RenderConfig.SharpnessType","Custom",0),
]:
    assert types[type_name]["fields"][key]["default"]==value
signature("snow.camera.CameraDissolveStage","CalcDissolve",[],"System.Void")
for flag in ("_IsUseDissolve", "_IsUseDissolve_Marionette"):
    assert types["snow.camera.CameraDissolveStage"]["fields"][flag]["type"]=="System.Boolean"
holder="via.render.TextureResourceHolder"
signature("via.render.LDRPostProcess","get_ColorCorrect",[],"via.render.LDRColorCorrect")
for i in range(3):
    signature("via.render.LDRColorCorrect","get_ColorCube"+str(i),[],holder)
signature("snow.SnowPostEffectParam.SnowLDRPostProcess","applyParameters",[],"System.Void")
signature("snow.SnowPostEffectParam.PostEffectBase`1<via.render.LDRPostProcess>","getComponent",[],"via.render.LDRPostProcess")
assert types[holder]["parent"]=="via.ResourceHolder"
assert int(types[holder]["size"],16)==int(types["via.ResourceHolder"]["size"],16)==24
signature("via.ResourceHolder","get_ResourcePath",[],"System.String")
scene=types["snow.SnowPostEffectParam.SnowLDRPostProcess"]
for i in range(3):
    assert scene["fields"]["_ColorCube"+str(i)]["type"]==holder
for key in ("_Enable","_ColorCorrectEnable"):
    assert scene["fields"][key]["type"]=="System.Boolean"
assert types["snow.SnowPostEffectParam.PostEffectBase`1<via.render.LDRPostProcess>"]["fields"]["_ApplyEnable"]["type"]=="System.Boolean"
for component,scene in [("SoftBloom","SnowSoftBloom"),("Fog","SnowFog")]:
    assert root["fields"]["_"+scene]["type"]=="snow.SnowPostEffectParam."+scene
    signature("snow.SnowPostEffectParam.PostEffectBase`1<via.render."+component+">","getComponent",[],"via.render."+component)
    assert types["snow.SnowPostEffectParam.PostEffectBase`1<via.render."+component+">"]["fields"]["_ApplyEnable"]["type"]=="System.Boolean"
for native,scene,properties in [
    ("SoftBloom","SnowSoftBloom",{"Enabled":("_Enable","System.Boolean"),"OutputRatio":("_OuputRatio","System.Single"),
        "Threshold":("_Threshould","System.Single")}),
    ("Fog","SnowFog",{"Enabled":("_Enable","System.Boolean"),"Density":("_Density","System.Single"),
        "FMTDensity":("_FMTDensity","System.Single"),"MaxOpacity":("_MaxOpacity","System.Single"),
        "FMTMaxOpacity":("_FMTMaxOpacity","System.Single"),"SkyMaxOpacity":("_SkyMaxOpacity","System.Single"),
        "StartDistance":("_StartDistance","System.Single"),"FMTStartDistance":("_FMTStartDistance","System.Single"),
        "BlendEnabled":("_BlendEnabled","System.Boolean"),
        "BlendEndDistance":("_BlendEndDistance","System.Single"),"BlendRange":("_BlendRange","System.Single"),
        "InscatteringColor":("_InscatteringColor","via.Float3"),"FMTInscatteringColor":("_FMTInscatteringColor","via.Float3"),
        "BlendInscatteringColor":("_BlendInscatteringColor","via.Float3")}),
]:
    for prop,(field,typ) in properties.items():
        signature("via.render."+native,"get_"+prop,[],typ)
        signature("via.render."+native,"set_"+prop,[typ],"System.Void")
        assert types["snow.SnowPostEffectParam."+scene]["fields"][field]["type"]==typ
signature("via.render.RenderConfig","get_BloomEnable",[],"System.Boolean")
signature("via.render.RenderConfig","set_BloomEnable",["System.Boolean"],"System.Void")
for axis in ("x","y","z"):
    assert types["via.Float3"]["fields"][axis]["type"]=="System.Single"
signature("via.SceneManager","get_CurrentScene",[],"via.Scene",True)
signature("via.Scene","findComponents",["System.Type"],"via.Component[]")
signature("via.Component","get_GameObject",[],"via.GameObject")
signature("via.GameObject","getComponent",["System.Type"],"via.Component")
assert types["via.Component[]"]["parent"]=="System.Array"
signature("System.Array","get_Length",[],"System.Int32")
signature("System.Array","GetValue",["System.Int32"],"System.Object")
for prop in ("ShadowMinimumAreaSize", "MinimumFarPlane", "MaximumNearPlane"):
    signature("via.render.DirectionalLight", "get_"+prop, [], "System.Single")
for prop in ("NearClipPlane", "FarClipPlane"):
    signature("via.Camera", "get_"+prop, [], "System.Single")
for prop, typ in [("ShadowVariance", "System.Single"), ("Partition", "via.Float4"), ("CullingScaler","via.Float4"),
    ("ShadowDepthBias","System.Single"), ("ShadowBias","System.Single"), ("ShadowSlopeBias","System.Single")]:
    signature("via.render.DirectionalLight", "get_"+prop, [], typ)
    signature("via.render.DirectionalLight", "set_"+prop, [typ], "System.Void")
stage_lights="System.Collections.Generic.List`1<snow.stage.StageLightManager.MainDirectionalLight>"
assert types["snow.stage.StageLightManager"]["fields"]["_MainDirectionalLight"]["type"]==stage_lights
assert types["snow.stage.StageLightManager.MainDirectionalLight"]["fields"]["_Component"]["type"]=="via.render.DirectionalLight"
signature(stage_lights,"get_Count",[],"System.Int32")
signature(stage_lights,"get_Item",["System.Int32"],"snow.stage.StageLightManager.MainDirectionalLight")
for axis in ("x","y","z","w"):
    assert types["via.Float4"]["fields"][axis]["type"]=="System.Single"
signature("via.render.LightRenderer","get_ShadowResolution",[],"via.render.ShadowResolution",True)
signature("via.render.LightRenderer","set_ShadowResolution",["via.render.ShadowResolution"],"System.Void",True)
assert {k:types["via.render.ShadowResolution"]["fields"][k]["default"]
        for k in ("Lowest","Low","Normal","High","Highest","Ultra")} == {
            "Lowest":384,"Low":512,"Normal":768,"High":1024,"Highest":2048,"Ultra":4096}
for family, effect, owner, ctrl, palette in [
    ("hunter","snow.player.PlayerEffectControl","snow.player.PlayerQuestBase",
     "snow.player.PlayerMaterialCtrl","snow.player.PlayerUserDataQuestCommon"),
    ("buddy","snow.otomo.OtomoEffectCtrl","snow.otomo.OtomoQuestBase",
     "snow.otomo.OtomoMaterialCtrl","snow.otomo.OtCommonFreeUseParam"),
]:
    signature(effect,"lateUpdateQuest",[owner],"System.Void")
    signature(ctrl,"setBodyPowerUpEffect",["via.Float4"],"System.Void")
    assert types[effect]["fields"]["_PowUpEffectDispID"]["type"]=="System.Int32"
    assert types[palette]["fields"]["_EffectControlPowUpColor"]["type"]=="via.Float4[]"
    enum=types[effect+".PowerUpID"]
    assert enum["fields"]["Attack"]["default"]==0 and enum["fields"]["Defence"]["default"]==1
for name in ("isMasterPlayer","isServant"):
    signature("snow.player.PlayerBase",name,[],"System.Boolean")
signature("snow.otomo.OtomoBase","get_RefMaterialCtrl",[],"snow.otomo.OtomoMaterialCtrl")
signature("snow.otomo.OtomoMaterialCtrl","get_Variation",[],"snow.otomo.OtomoDef.OtVariation")
for name, expected in {"OtAirou":0,"OtDog":1}.items():
    assert types["snow.otomo.OtomoDef.OtVariation"]["fields"][name]["default"]==expected
for axis in "xyzw":
    assert types["via.Float4"]["fields"][axis]["type"]=="System.Single"
string_list="System.Collections.Generic.List\x601<System.String>"
group_list="System.Collections.Generic.List\x601<snow.stage.StageDef.MaterialParamGroup>"
signature(string_list,"get_Count",[],"System.Int32")
signature(string_list,"get_Item",["System.Int32"],"System.String")
signature(group_list,"get_Count",[],"System.Int32")
signature(group_list,"get_Item",["System.Int32"],"snow.stage.StageDef.MaterialParamGroup")
signature("snow.stage.props.PopMaterialController","start",[],"System.Void")
signature("snow.stage.StageDef.MaterialParamGroup","setParam",["System.Single"],"System.Void")
for type_name, fields in {
    "snow.player.PlayerBase":{"_RefPlayerMaterialCtrl":"snow.player.PlayerMaterialCtrl"},
    "snow.player.PlayerQuestBase":{"_PlayerUserDataQuestCommon":"snow.player.PlayerUserDataQuestCommon"},
    "snow.otomo.OtomoBase":{"<RefUserData>k__BackingField":"snow.otomo.OtBaseUserData"},
    "snow.otomo.OtBaseUserData":{"_CommonFreeUseParam":"snow.otomo.OtBaseFreeUseParam"},
    "snow.stage.props.PopMaterialController":{"_OldIntensity":"System.Single","_GroupNum":"System.Int32",
        "_CtrlSettingData":"snow.stage.props.PopMaterialControlSettingData","_ParamGroupList":group_list},
    "snow.stage.props.PopMaterialControlSettingData":{"_ControlParameterNameList":string_list},
    "snow.stage.StageDef.MaterialParamGroup":{"<ParamNum>k__BackingField":"System.Int32"},
}.items():
    for name, expected in fields.items(): assert types[type_name]["fields"][name]["type"]==expected
# Proximity fade contracts ---------------------------------------------------
for type_name,fields in {
    "snow.player.PlayerMaterialCtrl":{"_CameraDissolve":"System.Single",
        "<DissolveControlType>k__BackingField":"snow.player.DissolveControlType", "_RefPlayerBase":"snow.player.PlayerBase"},
    "snow.otomo.OtomoMaterialCtrl":{"<DissolveNowMode>k__BackingField":"snow.otomo.OtomoMaterialCtrl.DissolveMode",
        "<Variation>k__BackingField":"snow.otomo.OtomoDef.OtVariation", "_DissolveType":"snow.otomo.OtomoMaterialCtrl.DissolveType",
        "Dissolve":"System.Single", "<OwnerOtomo>k__BackingField":"snow.otomo.OtomoBase"},
    "snow.otomo.OtomoBase":{"_RideState":"snow.otomo.OtomoDef.DogRideState", "<OtQuestParam>k__BackingField":"snow.otomo.OtomoQuestParam"},
    "snow.otomo.OtomoQuestParam":{"<MasterPlayerID>k__BackingField":"System.UInt32"},
    "snow.npc.NpcDissolve":{"_Near":"System.Single", "<EnableUpdate>k__BackingField":"System.Boolean", "<Linked>k__BackingField":"System.Boolean"},
}.items():
    for name,expected in fields.items(): assert types[type_name]["fields"][name]["type"]==expected,(type_name,name)
for type_name,name,params,returns in [
    ("snow.player.PlayerMaterialCtrl","update",[],"System.Void"),
    ("snow.player.PlayerBase","isMasterPlayer",[],"System.Boolean"),
    ("snow.player.PlayerBase","isServant",[],"System.Boolean"),
    ("snow.player.PlayerManager","getPlayer",["snow.player.PlayerIndex"],"snow.player.PlayerBase"),
    ("snow.otomo.OtomoMaterialCtrl","updateDissolve",[],"System.Void"),
    ("snow.npc.NpcDissolve","update",[],"System.Void"),
]: signature(type_name,name,params,returns)
for type_name,values in {
    "snow.player.DissolveControlType":{"PositionRelatedCamera":0,"Event":1},
    "snow.otomo.OtomoMaterialCtrl.DissolveMode":{"Camera":0,"Action":1},
    "snow.otomo.OtomoMaterialCtrl.DissolveType":{"Appear":0,"Disappear":1},
    "snow.otomo.OtomoDef.OtVariation":{"OtAirou":0,"OtDog":1},
    "snow.otomo.OtomoDef.DogRideState":{"Ridding":4},
}.items():
    for name,value in values.items(): assert types[type_name]["fields"][name]["default"]==value,(type_name,name)
parent="snow.SnowSingletonBehaviorRoot`1<snow.player.PlayerManager>"
assert types["snow.player.PlayerManager"]["parent"]==parent
assert types[parent]["fields"]["_Instance"]["type"]=="snow.player.PlayerManager"
assert "Static" in types[parent]["fields"]["_Instance"]["flags"]

# Gameplay camera contracts --------------------------------------------------
camera="snow.camera.CameraSuggestion_PlayerCamera"
parameters="snow.camera.CameraParam_UserData"
curve="snow.camera.CameraUserData_OptionMenuCameraOffset"
reflect=parameters+".ReflectCameraOffset"
action="snow.camera.PlayerCameraActionCtrl.ActionId"
for type_name,fields in {
    "snow.CameraManager":{"_NowCameraType":"snow.CameraManager.CameraType",
        "_RefPlayerCameraBehavior":"snow.camera.PlayerCamera","_RefCameraParam_UserData":parameters},
    "snow.camera.PlayerCamera":{"_RefCameraSuggestion":camera,"_ActionCtrl":"snow.camera.PlayerCameraActionCtrl",
        "_RefAimModeCamera":"snow.camera.AimModeCamera"},
    camera:{"_Fov_PlayerAction":"System.Single","_Fov_Output":"System.Single","_CameraOfs_PlayerAction":"via.vec3"},
    "snow.camera.AimModeCamera":{"_IsAimMode":"System.Boolean"},
    "snow.camera.PlayerCameraActionCtrl":{"_CurrentAction":action,"_CurrentDataType":"snow.camera.FsmCameraParamData_Base.DataType"},
    parameters:{"_RefUserData":curve,"_RefUserData_Dog":curve,"_CameraOfsZPercent_UserSetting":"System.Single"},
    "snow.SnowGameManager":{"_CurrentStatus":"snow.SnowGameManager.StatusType"},
}.items():
    for name,expected in fields.items(): assert types[type_name]["fields"][name]["type"]==expected,(type_name,name)
for name in ("CalcSuggestion_FOV","CalcSuggestion_CameraOfs"):
    signature(camera,name,[],"System.Void")
signature(parameters,"CalcOptionParamCameraOffset",["via.vec3",reflect],"via.vec3")
signature("snow.player.PlayerManager","findMasterPlayer",[],"snow.player.PlayerBase")
signature("snow.player.PlayerBase","isWeaponOn",[],"System.Boolean")
signature("snow.eventcut.EventManager","get_Playing",[],"System.Boolean",True)
for name in ("_OfsZPercent_Nearest","_OfsZPercent_Farest","_OfsY_Nearest","_OfsY_Nearest_StartPercent",
    "_OfsY_Farest","_OfsY_Farest_StartPercent"):
    assert types[curve]["fields"][name]["type"]=="System.Single"
for axis in "xyz": assert types["via.vec3"]["fields"][axis]["type"]=="System.Single"
for name,value in {"NoReflect":0,"Reflect":1,"ReflectAxisZ":2,"Reflect_Dog":3,"ReflectAxisZ_Dog":4}.items():
    assert types[reflect]["fields"][name]["default"]==value
assert types["snow.CameraManager.CameraType"]["fields"]["PlayerCamera"]["default"]==1
for name in ("Village","Quest","Title"):
    assert types["snow.SnowGameManager.StatusType"]["fields"][name]["type"]=="snow.SnowGameManager.StatusType"
for name in ("Default","ResetTargetDirection","FSM_Default","FSM_ResetTargetDirection","FSM_CameraParamData"):
    assert types[action]["fields"][name]["type"]==action
# Read action names from the settings table so new contexts join this check automatically.
source=(ROOT/"reframework/autorun/RiseRehydrated/settings.lua").read_text(encoding="utf-8")
contexts=source.split("M.fov_contexts={",1)[1].split("M.camera_modes=",1)[0]
for block in re.findall(r"actions=\{([^}]+)\}",contexts):
    for name in re.findall(r'"([^"\n]+)"',block):
        assert types[action]["fields"][name]["type"]==action,name
for name in ("ReturnDefault","AngleLimit","AngleLimitGimmick","AimMode"):
    assert name in types["snow.camera.FsmCameraParamData_Base.DataType"]["fields"],name

out = args.output.expanduser().resolve()
out.parent.mkdir(parents=True, exist_ok=True)
out.write_text(json.dumps(types,indent=2,ensure_ascii=False),encoding="utf-8")
print("PASS: shadow quality and game option, scoped status colors, Blink_Intensity controllers, LUTs, atmosphere, display, proximity fade and gameplay camera APIs match Rise TDB.")
print("Saved selected original type metadata: " + str(out))
