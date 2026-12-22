"""Generates the two physics bodies as strict JSON, one row per line."""
import json
import pathlib

VEHICLES = pathlib.Path(__file__).resolve().parent.parent / "mod" / "vehicles"
CORNERS = [("a", -1, -1), ("b", 1, -1), ("c", 1, 1), ("d", -1, 1)]
VARIABLE_HEADER = ["name", "type", "unit", "category", "default", "min", "max", "title", "description"]


def variable(name, default, low, high):
    return [name, "range", "", "Global Destruction", default, low, high, name[1:], "Set by the mod", {"hideInUI": True}]


def ring_beams(ring):
    a, b, c, d = ring
    return [[a, b], [b, c], [c, d], [d, a], [a, c], [b, d]]


def link_beams(lower, upper):
    beams = []
    for index in range(4):
        following = (index + 1) % 4
        beams.append([lower[index], upper[index]])
        beams.append([lower[index], upper[following]])
        beams.append([lower[following], upper[index]])
    return beams


def side_triangles(lower, upper):
    triangles = []
    for index in range(4):
        following = (index + 1) % 4
        triangles.append([lower[index], lower[following], upper[following]])
        triangles.append([lower[index], upper[following], upper[index]])
    return triangles


def anchor_beams(ring, anchors, group):
    rows = [{"breakGroup": group}]
    rows += [[node, anchor] for node in ring for anchor in anchors]
    return rows


def body_node_settings(material):
    return [{"nodeWeight": "$gd_nodemass"}, {"nodeMaterial": "|" + material}, {"frictionCoef": 0.6},
            {"collision": True}, {"selfCollision": False}, {"group": "gd_body"}]


def assemble(name, title, variables, nodes, solid, anchors, triangles):
    beams = [["id1:", "id2:"], {"beamSpring": "$gd_spring", "beamDamp": "$gd_damp"},
             {"beamDeform": "FLT_MAX", "beamStrength": "FLT_MAX"}]
    beams += solid
    beams += [{"beamStrength": "$gd_strength", "disableTriangleBreaking": True}]
    beams += anchors
    beams += [{"breakGroup": ""}]
    return {name: {
        "information": {"authors": "KubaCh7", "name": title},
        "slotType": "main",
        "refNodes": [["ref:", "back:", "left:", "up:"], ["ref", "back", "left", "up"]],
        "variables": [VARIABLE_HEADER] + variables,
        "nodes": [["id", "posX", "posY", "posZ"]] + nodes,
        "beams": beams,
        "triangles": [["id1:", "id2:", "id3:"], {"dragCoef": 5}] + triangles,
    }}


def common_variables():
    return [variable("$gd_nodemass", 5, 0.1, 200), variable("$gd_spring", 1500000, 10000, 4000000),
            variable("$gd_damp", 125, 1, 5000), variable("$gd_strength", 8000, 100, 1000000)]


def build_post():
    fractions = [0, 0.25, 0.55, 1]
    names = [[f"p{level}{corner}" for corner, _, _ in CORNERS] for level in range(4)]
    nodes = body_node_settings("NM_METAL")
    for level, fraction in enumerate(fractions):
        for corner, sign_x, sign_y in CORNERS:
            nodes.append([f"p{level}{corner}", f"$={sign_x}*$gd_thick", f"$={sign_y}*$gd_thick",
                          f"$=0.25+($gd_height-0.25)*{fraction}"])
    nodes += [{"collision": False}, ["ref", 0, 0, 0], ["back", 0, "$gd_thick", 0], ["left", "$gd_thick", 0, 0],
              ["up", 0, 0, "$=0.25+($gd_height-0.25)*0.55"], {"fixed": True, "group": "gd_anchor"}]
    for corner, sign_x, sign_y in CORNERS:
        nodes.append([f"f{corner}", f"$={sign_x}*($gd_thick+0.15)", f"$={sign_y}*($gd_thick+0.15)", -0.3])
    solid = []
    triangles = []
    for ring in names:
        solid += ring_beams(ring)
    for lower, upper in zip(names, names[1:]):
        solid += link_beams(lower, upper)
        triangles += side_triangles(lower, upper)
    top = names[3]
    triangles += [[top[0], top[1], top[2]], [top[0], top[2], top[3]]]
    solid += [["ref", "back"], ["ref", "left"], ["back", "left"]]
    for reference in ("ref", "back", "left"):
        solid += [[reference, node] for node in names[0] + names[1]]
    solid += [["up", node] for node in names[1] + names[2] + names[3]]
    anchors = anchor_beams(names[0], [f"f{corner}" for corner, _, _ in CORNERS], "gd_base")
    variables = [variable("$gd_thick", 0.16, 0.05, 1), variable("$gd_height", 6, 0.5, 20)] + common_variables()
    return assemble("gd_post", "Global Destruction post", variables, nodes, solid, anchors, triangles)


def build_rail():
    # stacja to przekroj barierki, 0.33 i 1 to ulamki polowy dlugosci
    stations = [-1, -0.33, 0.33, 1]
    section = [("a", -1, "0.25"), ("b", 1, "0.25"), ("c", 1, "$gd_height"), ("d", -1, "$gd_height")]
    names = [[f"r{station}{corner}" for corner, _, _ in section] for station in range(4)]
    nodes = body_node_settings("NM_METAL")
    for station, fraction in enumerate(stations):
        for corner, sign_y, height in section:
            nodes.append([f"r{station}{corner}", f"$={fraction}*$gd_length", f"$={sign_y}*$gd_thick", f"$={height}"])
    nodes += [{"collision": False}, ["ref", 0, 0, 0], ["back", 0, "$gd_thick", 0], ["left", "$gd_thick", 0, 0],
              ["up", 0, 0, "$gd_height"], {"fixed": True, "group": "gd_anchor"}]
    for station, fraction in enumerate(stations):
        for side, sign_y in (("a", -1), ("b", 1)):
            for end, sign_x in (("s", -1), ("e", 1)):
                nodes.append([f"f{station}{side}{end}", f"$={fraction}*$gd_length+{sign_x}*0.15",
                              f"$={sign_y}*($gd_thick+0.15)", -0.3])
    solid = []
    triangles = []
    anchors = []
    for station, ring in enumerate(names):
        solid += ring_beams(ring)
        fixed = [f"f{station}{side}{end}" for side in "ab" for end in "se"]
        anchors += anchor_beams(ring, fixed, f"gd_station{station}")
    for lower, upper in zip(names, names[1:]):
        solid += link_beams(lower, upper)
        triangles += side_triangles(lower, upper)
    first, last = names[0], names[3]
    triangles += [[first[0], first[2], first[1]], [first[0], first[3], first[2]],
                  [last[0], last[1], last[2]], [last[0], last[2], last[3]]]
    solid += [["ref", "back"], ["ref", "left"], ["back", "left"], ["ref", "up"]]
    for reference in ("ref", "back", "left", "up"):
        solid += [[reference, node] for node in names[1] + names[2]]
    variables = [variable("$gd_length", 2, 0.3, 10), variable("$gd_thick", 0.12, 0.05, 1),
                 variable("$gd_height", 0.8, 0.3, 3)] + common_variables()
    return assemble("gd_rail", "Global Destruction rail", variables, nodes, solid, anchors, triangles)


def write(name, body):
    part = body[name]
    lines = ["{", f'"{name}": {{']
    sections = list(part.items())
    for position, (key, value) in enumerate(sections):
        comma = "," if position < len(sections) - 1 else ""
        if isinstance(value, list):
            rows = ",\n".join("    " + json.dumps(row) for row in value)
            lines.append(f'  "{key}": [\n{rows}\n  ]{comma}')
        else:
            lines.append(f'  "{key}": {json.dumps(value)}{comma}')
    lines += ["}", "}"]
    (VEHICLES / name / f"{name}.jbeam").write_text("\n".join(lines) + "\n")


if __name__ == "__main__":
    write("gd_post", build_post())
    write("gd_rail", build_rail())
