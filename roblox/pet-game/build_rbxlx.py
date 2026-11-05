"""Build build/PetGame.rbxlx from default.project.json and the src/ scripts.
Rojo-free, so the place file can be produced anywhere with just Python."""
import json, pathlib, sys
from xml.sax.saxutils import escape

ROOT = pathlib.Path(__file__).resolve().parent
project = json.loads((ROOT / "default.project.json").read_text())

ENUMS = {
    "Material": {"Plastic": 256, "SmoothPlastic": 272, "Neon": 288, "Grass": 1280},
    "Shape": {"Ball": 0, "Block": 1, "Cylinder": 2},
    "Face": {"Right": 0, "Top": 1, "Back": 2, "Left": 3, "Bottom": 4, "Front": 5},
    "TextYAlignment": {"Top": 0, "Center": 1, "Bottom": 2},
}
counter = [0]

def ref():
    counter[0] += 1
    return f"RBX{counter[0]}"

def color3uint8(rgb):
    r, g, b = [max(0, min(255, round(c * 255))) for c in rgb]
    return str(0xFF000000 | (r << 16) | (g << 8) | b)

def prop_xml(cls, name, value):
    if name == "Name" or name == "Text":
        return f'<string name="{name}">{escape(str(value))}</string>'
    if name == "Source":
        return f'<ProtectedString name="Source"><![CDATA[{value}]]></ProtectedString>'
    if isinstance(value, bool):
        return f'<bool name="{name}">{"true" if value else "false"}</bool>'
    if name == "Size" and cls in ("Part", "SpawnLocation"):
        x, y, z = value
        return f'<Vector3 name="size"><X>{x}</X><Y>{y}</Y><Z>{z}</Z></Vector3>'
    if name == "Size":
        (xs, xo), (ys, yo) = value["UDim2"]
        return f'<UDim2 name="Size"><XS>{xs}</XS><XO>{xo}</XO><YS>{ys}</YS><YO>{yo}</YO></UDim2>'
    if name == "Color":
        return f'<Color3uint8 name="Color3uint8">{color3uint8(value)}</Color3uint8>'
    if name == "TextColor3":
        r, g, b = value
        return f'<Color3 name="TextColor3"><R>{r}</R><G>{g}</G><B>{b}</B></Color3>'
    if name == "CFrame":
        px, py, pz = value["position"]
        (r00, r01, r02), (r10, r11, r12), (r20, r21, r22) = value["orientation"]
        return (f'<CoordinateFrame name="CFrame"><X>{px}</X><Y>{py}</Y><Z>{pz}</Z>'
                f'<R00>{r00}</R00><R01>{r01}</R01><R02>{r02}</R02>'
                f'<R10>{r10}</R10><R11>{r11}</R11><R12>{r12}</R12>'
                f'<R20>{r20}</R20><R21>{r21}</R21><R22>{r22}</R22></CoordinateFrame>')
    if name in ENUMS:
        xml_name = "shape" if name == "Shape" else name
        return f'<token name="{xml_name}">{ENUMS[name][value]}</token>'
    if isinstance(value, (int, float)):
        return f'<float name="{name}">{value}</float>'
    raise ValueError(f"Unknown property {cls}.{name}")

def script_item(path: pathlib.Path):
    n = path.name
    if n.endswith(".server.lua"):
        cls, name = "Script", n[:-len(".server.lua")]
    elif n.endswith(".client.lua"):
        cls, name = "LocalScript", n[:-len(".client.lua")]
    else:
        cls, name = "ModuleScript", n[:-len(".lua")]
    src = path.read_text()
    assert "]]>" not in src
    return item(cls, name, {"Source": src}, [])

def item(cls, name, props, children):
    out = [f'<Item class="{cls}" referent="{ref()}">', "<Properties>", prop_xml(cls, "Name", name)]
    for k, v in props.items():
        out.append(prop_xml(cls, k, v))
    out.append("</Properties>")
    out.extend(children)
    out.append("</Item>")
    return "\n".join(out)

def build(name, node):
    cls = node.get("$className")
    props = dict(node.get("$properties", {}))
    children = []
    if "$path" in node:
        p = ROOT / node["$path"]
        if p.is_file():
            return _named_script(p, name)
        for f in sorted(p.iterdir()):
            if f.suffix == ".lua":
                children.append(script_item(f))
    for k, v in node.items():
        if not k.startswith("$"):
            children.append(build(k, v))
    return item(cls, name, props, children)

def _named_script(path, name):
    cls = "ModuleScript"
    return item(cls, name, {"Source": path.read_text()}, [])

services = []
for k, v in project["tree"].items():
    if not k.startswith("$"):
        services.append(build(k, v))

xml = ('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
       'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
       'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">\n'
       '<Meta name="ExplicitAutoJoints">true</Meta>\n' + "\n".join(services) + "\n</roblox>\n")

out = ROOT / "build" / "PetGame.rbxlx"
out.parent.mkdir(exist_ok=True)
out.write_text(xml)
print("wrote", out, len(xml), "bytes,", counter[0], "instances")
