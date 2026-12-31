"""Runs the village generators outside Roblox and checks the town layout by calculation.

py -3 tools/town_check.py            checks the working tree and writes build/town-plan.png
py -3 tools/town_check.py --rev HEAD only counts the parts of an older version

Needs a Luau command line interpreter: set LUAU to its path, or put `luau` on PATH. Needs shapely and Pillow.
"""

import argparse
import json
import math
import os
import shutil
import subprocess
import sys
import tempfile
from collections import Counter, defaultdict
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont
from shapely.geometry import LineString, MultiPoint, Point, Polygon, box
from shapely.ops import unary_union
from shapely.strtree import STRtree

ROOT = Path(__file__).resolve().parent.parent
SHARED = ["Constants", "RailTrack"]
SERVER = [
    "BrickWall",
    "VillageGenerator",
    "Village/Builder",
    "Village/Church",
    "Village/Farm",
    "Village/Garden",
    "Village/Houses",
    "Village/Scenery",
    "Village/TownPlan",
    "Village/TownHouse",
    "Village/Walls",
    "Village/Details",
    "World/PartBuilder",
    "World/RailKit",
    "World/RailLayout",
]


def read(path, rev):
    if rev:
        run = subprocess.run(["git", "show", f"{rev}:{path}"], cwd=ROOT, capture_output=True)
        return run.stdout.decode("utf-8") if run.returncode == 0 else None
    file = ROOT / path
    return file.read_text(encoding="utf-8") if file.exists() else None


def engine_support_code():
    """The engine's own linking and support rules, cut out of its source so the check can't drift from them."""
    source = (ROOT / "src/server/DestructionEngine.luau").read_text(encoding="utf-8").replace("\r\n", "\n")
    start = source.index("local function worldHalfExtent")
    extent = source[start : source.index("\nend\n", start) + 5]
    start = source.index("-- Do two boxes hold each other up?")
    links = source[start : source.index("-- Shade color toward black")]
    # A table can't be keyed by a stub vector's value, so key the grid by its text
    links = links.replace("local key = Vector3.new(x, y, z)", 'local key = x .. "," .. y .. "," .. z')
    return extent + links


def bundle(rev):
    modules = [(n, f"src/shared/{n}.luau") for n in SHARED]
    modules += [(n.split("/")[-1], f"src/server/{n}.luau") for n in SERVER]
    out = [(ROOT / "tools/town_stubs.luau").read_text(encoding="utf-8")]
    out.append(RUNTIME)
    for name, path in modules:
        source = read(path, rev)
        if source is not None:
            out.append(f"modules['{name}'] = function(script)\n{source}\nend\n")
    out.append("do\n")
    out.append("local Destruction = require(node('Constants')).Destruction\n")
    out.append("local ALIGNED_ZERO, ALIGNED_ONE, GRID_CELL_SIZE = 0.02, 0.999, 8\n")
    out.append(engine_support_code())
    out.append(REPORT)
    out.append("end\n")
    return "\n".join(out)


RUNTIME = r"""
local modules, loaded = {}, {}
local function node(name)
	return setmetatable({ __name = name, WaitForChild = function(_, child) return node(child) end }, {
		__index = function(_, key) return node(key) end,
	})
end
local structures, order = {}, {}
local Engine = {}
function Engine.RegisterStructure(id, name, _, base, zone)
	assert(not structures[id], "duplicate structure " .. id)
	structures[id] = { Id = id, Name = name, Zone = zone, BaseHeight = base or 0, Records = {}, Supports = {} }
	table.insert(order, id)
end
function Engine.NoteGroundLevel() end
function Engine.AddRoot() end
function Engine.AddSupport() end
function Engine.RegisterDestructiblePart(part, health, reward, id)
	local isBrick = part.Name == "Brick" or part:GetAttribute("GridColumn") ~= nil
		or part:GetAttribute("Structural") == true
	table.insert(structures[id].Records, {
		Part = part,
		OriginalCFrame = part.CFrame,
		OriginalSize = part.Size,
		OriginalName = part.Name,
		Attributes = part:GetAttributes(),
		IsBrick = isBrick,
		Neighbors = {},
		Supported = false,
	})
end
loaded.DestructionEngine = Engine
local folder
local Workspace = { FindFirstChild = function() return nil end }
local shared = node("Shared")
game = { GetService = function(_, name)
	if name == "Workspace" then return Workspace end
	return node(name)
end }
warn = print
local function require(target)
	local name = target.__name
	if not loaded[name] then
		assert(modules[name], "missing module " .. name)
		loaded[name] = modules[name](node("script"))
	end
	return loaded[name]
end
local realNew = Instance.new
"""

REPORT = r"""
local rootFolder
Instance.new = function(class)
	local made = realNew(class)
	if class == "Folder" then rootFolder = made end
	return made
end
local quiet = print
require(node("VillageGenerator")).Generate()

local function num(v) return string.format("%.4f", v) end
local structureOf = {}
for _, id in order do
	for _, record in structures[id].Records do
		structureOf[record.Part] = record
		record.Id = id
	end
end

-- Every part in the village folder, destructible or not
for _, part in rootFolder:GetDescendants() do
	if part.ClassName == "Part" or part.ClassName == "WedgePart" or part.ClassName == "SpawnLocation" then
		local record = structureOf[part]
		local c = { part.CFrame:GetComponents() }
		local text = {}
		for _, v in c do table.insert(text, num(v)) end
		quiet(table.concat({
			"PART", if record then record.Id else "-", part.Name, table.concat(text, " "),
			num(part.Size.X) .. " " .. num(part.Size.Y) .. " " .. num(part.Size.Z),
			if part.CanCollide then "1" else "0", part.Parent.Name,
		}, "|"))
	end
end

-- What a hit would do, by the engine's own links: pinned parts, and what falls when the foot of the front goes
for _, id in order do
	local struct = structures[id]
	local messages = {}
	local realWarn = warn
	warn = function(message) table.insert(messages, message) end
	buildAdjacency(struct)
	warn = realWarn
	for _, message in messages do quiet("PINNED|" .. message) end
	local function falls(dead)
		local seen, queue = {}, {}
		for _, record in struct.Records do
			if record.Supported and not dead[record] then
				seen[record] = true
				table.insert(queue, record)
			end
		end
		local head = 1
		while head <= #queue do
			for _, other in queue[head].Neighbors do
				if not seen[other] and not dead[other] then
					seen[other] = true
					table.insert(queue, other)
				end
			end
			head += 1
		end
		local count = 0
		for _, record in struct.Records do
			if record.IsBrick and not dead[record] and not seen[record] then count += 1 end
		end
		return count
	end
	if string.find(id, "^town_house") or string.find(id, "^shop") or id == "church" or string.find(id, "^town_gate") then
		-- A slam (radius 8) on each corner and face, at chest height
		local low, high = Vector3.new(1e9, 1e9, 1e9), Vector3.new(-1e9, -1e9, -1e9)
		for _, record in struct.Records do
			low = low:Min(record.OriginalCFrame.Position)
			high = high:Max(record.OriginalCFrame.Position)
		end
		local worst, broken = 0, 0
		for _, x in { low.X, (low.X + high.X) / 2, high.X } do
			for _, z in { low.Z, (low.Z + high.Z) / 2, high.Z } do
				local at = Vector3.new(x, 4, z)
				local dead, count = {}, 0
				for _, record in struct.Records do
					if (record.OriginalCFrame.Position - at).Magnitude <= 8 then
						dead[record] = true
						count += 1
					end
				end
				local down = falls(dead)
				if down > worst then worst, broken = down, count end
			end
		end
		local ground, top = {}, 0
		for _, record in struct.Records do
			local half = worldHalfExtent(record.OriginalCFrame, record.OriginalSize)
			if record.OriginalCFrame.Position.Y - half.Y < struct.BaseHeight + 4 then ground[record] = true end
			if record.IsBrick and not ground[record] then top += 1 end
		end
		quiet(table.concat({ "SUPPORT", id, #struct.Records, worst, broken, falls(ground), top }, "|"))
	end
end

local plan = modules.TownPlan and require(node("TownPlan"))
if plan then
	local function json(v)
		if type(v) == "table" then
			if #v > 0 then
				local items = {}
				for _, item in v do table.insert(items, json(item)) end
				return "[" .. table.concat(items, ",") .. "]"
			end
			local items = {}
			for k, item in v do table.insert(items, '"' .. k .. '":' .. json(item)) end
			return "{" .. table.concat(items, ",") .. "}"
		elseif type(v) == "string" then
			return '"' .. v .. '"'
		end
		return tostring(v)
	end
	quiet("PLAN|" .. json(plan))
	local rail = require(node("RailLayout"))
	quiet("PATHS|" .. json(rail.Paths))
end
"""


def run(rev):
    luau = os.environ.get("LUAU") or shutil.which("luau")
    if not luau:
        sys.exit("No Luau interpreter: set LUAU or put luau on PATH.")
    with tempfile.TemporaryDirectory() as folder:
        script = Path(folder) / "bundle.luau"
        script.write_text(bundle(rev), encoding="utf-8")
        result = subprocess.run([luau, str(script)], capture_output=True, text=True, encoding="utf-8")
    if result.returncode != 0:
        sys.exit(result.stdout[-3000:] + result.stderr[-3000:])
    parts, support, pinned, plan, paths = [], [], [], None, None
    for line in result.stdout.splitlines():
        kind, _, rest = line.partition("|")
        if kind == "PART":
            sid, name, cf, size, collide, parent = rest.split("|")
            parts.append(Part(sid, name, list(map(float, cf.split())), list(map(float, size.split())), collide == "1", parent))
        elif kind == "SUPPORT":
            sid, *numbers = rest.split("|")
            support.append((sid, *map(int, numbers)))
        elif kind == "PINNED":
            pinned.append(rest)
        elif kind == "PLAN":
            plan = json.loads(rest)
        elif kind == "PATHS":
            paths = json.loads(rest)
        else:
            print(line)
    return parts, support, pinned, plan, paths


class Part:
    def __init__(self, sid, name, cf, size, collide, parent):
        self.sid, self.name, self.collide, self.parent = sid, name, collide, parent
        x, y, z, *r = cf
        corners = []
        for sx in (-0.5, 0.5):
            for sy in (-0.5, 0.5):
                for sz in (-0.5, 0.5):
                    lx, ly, lz = sx * size[0], sy * size[1], sz * size[2]
                    corners.append(
                        (
                            x + r[0] * lx + r[1] * ly + r[2] * lz,
                            y + r[3] * lx + r[4] * ly + r[5] * lz,
                            z + r[6] * lx + r[7] * ly + r[8] * lz,
                        )
                    )
        self.pos = (x, y, z)
        self.low = min(c[1] for c in corners)
        self.high = max(c[1] for c in corners)
        self.shape = MultiPoint([(c[0], c[2]) for c in corners]).convex_hull
        self.group = sid if sid != "-" else parent


def footprint(cx, cz, yaw, width, depth):
    """Ground rectangle of a building; (cx, cz) is its middle, yaw as CFrame.Angles."""
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    return Polygon(
        [(cx + c * x + s * z, cz - s * x + c * z) for x, z in ((-width / 2, -depth / 2), (width / 2, -depth / 2), (width / 2, depth / 2), (-width / 2, depth / 2))]
    )


def house_shapes(plan):
    shapes = []
    for i, h in enumerate(plan["Houses"], 1):
        c, s = math.cos(math.radians(h["Yaw"])), math.sin(math.radians(h["Yaw"]))
        cx, cz = h["X"] - s * h["Depth"] / 2, h["Z"] - c * h["Depth"] / 2
        name = h.get("Shop") or f"house {i}"
        shapes.append((name, footprint(cx, cz, h["Yaw"], h["Width"], h["Depth"]), h, (cx, cz)))
    return shapes


def check(parts, support, pinned, plan, paths, rail_blocks=None):
    problems = []
    houses = house_shapes(plan)
    church = plan["Church"]
    church_shape = footprint(church["X"], church["Z"], 0, church["Length"], church["Width"])
    buildings = [(n, p) for n, p, *_ in houses] + [("church", church_shape)]
    count = sum(1 for _, _, h, _ in houses if not h.get("Shop"))
    print(f"houses {count}, shops {len(houses) - count}, church 1")

    # 1. No two footprints overlap, and houses keep off the walls
    walls = []
    for p in parts:
        if p.sid.startswith(("town_wall", "town_tower", "town_gate")) and p.low < 6:
            walls.append(p.shape)
    wall_union = unary_union(walls)
    closest = (1e9, "")
    for i, (a, pa) in enumerate(buildings):
        for b, pb in buildings[i + 1 :]:
            if pa.intersection(pb).area > 1e-6:
                problems.append(f"footprints overlap: {a} and {b} ({pa.intersection(pb).area:.1f})")
            elif pa.distance(pb) < closest[0]:
                closest = (pa.distance(pb), f"{a}/{b}")
        if pa.distance(wall_union) < 0.5:
            problems.append(f"{a} is {pa.distance(wall_union):.2f} from the town wall")
    print(f"closest two buildings: {closest[0]:.2f} studs ({closest[1]})")

    # 2. Parts of different structures don't cut into one another (z-fighting between houses, jetties and walls)
    solid = [p for p in parts if p.sid != "-" or p.name == "Floor"]
    tree = STRtree([p.shape for p in solid])
    clashes = Counter()
    for i, p in enumerate(solid):
        for j in tree.query(p.shape):
            q = solid[j]
            if j <= i or q.group == p.group:
                continue
            if min(p.high, q.high) - max(p.low, q.low) > 0.05 and p.shape.intersection(q.shape).area > 0.05:
                clashes[tuple(sorted((p.group, q.group)))] += 1
    town = {k: v for k, v in clashes.items() if any(x.startswith(("town", "shop", "church", "OldEnglish")) for x in k)}
    for pair, n in sorted(town.items()):
        problems.append(f"parts intersect: {pair[0]} / {pair[1]} x{n}")
    print(f"intersecting part pairs between town structures: {sum(town.values())}")

    # 3. Clear widths along the lanes, at walking height
    blockers = [p for p in parts if p.collide and p.high > 0.7 and p.low < 6]
    block_tree = STRtree([p.shape for p in blockers])

    def reach(at, direction, limit=20):
        ray = LineString([at, (at[0] + direction[0] * limit, at[1] + direction[1] * limit)])
        best = limit
        for j in block_tree.query(ray):
            hit = ray.intersection(blockers[j].shape)
            if not hit.is_empty:
                best = min(best, Point(at).distance(hit))
        return best

    for lane in plan["Lanes"]:
        line = LineString(lane["Points"])
        narrowest = (1e9, None)
        widths = []
        d = 0.0
        while d <= line.length:
            a, b = line.interpolate(max(0, d - 0.5)), line.interpolate(min(line.length, d + 0.5))
            at = line.interpolate(d)
            dx, dz = b.x - a.x, b.y - a.y
            n = math.hypot(dx, dz)
            normal = (-dz / n, dx / n)
            width = reach((at.x, at.y), normal) + reach((at.x, at.y), (-normal[0], -normal[1]))
            widths.append(width)
            if width < narrowest[0]:
                narrowest = (width, (round(at.x, 1), round(at.y, 1)))
            d += 1
        widths.sort()
        print(f"{lane['Name']}: narrowest {narrowest[0]:.1f} at {narrowest[1]}, median {widths[len(widths) // 2]:.1f} (needs {lane['Width']})")
        if narrowest[0] < lane["Width"] - 1e-6:
            problems.append(f"{lane['Name']} is {narrowest[0]:.1f} wide at {narrowest[1]}")

    # 4. Siege engines: 12 wide and 19 high from the east gate up the High Street into the square
    engine = box(25, -6, 135, 6)
    in_way = [p for p in parts if p.collide and p.low < 19 and p.high > 1.05 and p.shape.intersection(engine).area > 0.01]
    print(f"parts in the 12 x 19 engine corridor (x 25 to 135): {len(in_way)}")
    for p in in_way[:8]:
        problems.append(f"engine corridor: {p.group} {p.name} at {p.pos}")
    for gate in plan["Gates"]:
        across = (1, 0) if gate["AlongX"] else (0, 1)
        half = gate["Width"] / 2
        opening = box(gate["X"] - (half if across[0] else 4.5), gate["Z"] - (half if across[1] else 4.5), gate["X"] + (half if across[0] else 4.5), gate["Z"] + (half if across[1] else 4.5))
        opening = opening.buffer(-0.01, join_style=2)
        low = [p.low for p in parts if p.collide and p.high > 0.7 and p.shape.intersection(opening).area > 0.01]
        clear = min(low) if low else float("inf")
        print(f"{gate['Name']}: {gate['Width']} wide, {clear:.1f} high")
        if clear < gate["Clear"] - 0.01:
            problems.append(f"{gate['Name']} only {clear:.1f} clear")

    # 5. Every door opens onto free ground
    doors = [(n, h["X"], h["Z"], h["Yaw"], h["Width"]) for n, _, h, _ in houses]
    blocked = 0
    for name, x, z, yaw, width in doors:
        c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
        side = -(width / 2 - 3.6)
        mat = footprint(x + c * side + s * 2.2, z - s * side + c * 2.2, yaw, 3.6, 4)
        hits = {p.group for p in parts if p.collide and p.low < 6 and p.high > 1.05 and p.shape.intersection(mat).area > 0.05}
        if hits:
            blocked += 1
            problems.append(f"door of {name} blocked by {sorted(hits)}")
    mat = box(church["X"] + church["Length"] / 2 + 2, church["Z"] - 2.3, church["X"] + church["Length"] / 2 + 6, church["Z"] + 2.3)
    hits = {p.group for p in parts if p.collide and p.low < 6 and p.high > 1.05 and p.shape.intersection(mat).area > 0.05}
    if hits:
        blocked += 1
        problems.append(f"church door blocked by {sorted(hits)}")
    print(f"doors checked {len(doors) + 1}, blocked {blocked}")

    # 6. Coverage of the land inside the walls, leaving out the square
    b, sq = plan["Bounds"], plan["Square"]
    inside = box(b["MinX"] + 1.5, b["MinZ"] + 1.5, b["MaxX"] - 1.5, b["MaxZ"] - 1.5)
    land = inside.difference(box(sq["MinX"], sq["MinZ"], sq["MaxX"], sq["MaxZ"]))
    built = unary_union([p for _, p in buildings]).intersection(land)
    share = built.area / land.area
    print(f"coverage: {built.area:.0f} of {land.area:.0f} square studs = {share:.1%}")
    if share < 0.4:
        problems.append("coverage under 40%")

    # 7. The spawn, the leaderboard and the way it is seen; the balloon's clear air
    spawn = box(-6, 13, 6, 19)
    board = box(-17, -28, -3, -1)
    for label, area, floor_top, ignore in (("spawn", spawn, 1.05, ()), ("leaderboard view", board, 1.05, ("town_square",))):
        hits = {p.group for p in parts if p.collide and p.high > floor_top and p.low < 12 and p.shape.intersection(area).area > 0.05 and p.group not in ignore}
        print(f"{label}: {'clear' if not hits else sorted(hits)}")
        if hits:
            problems.append(f"{label} blocked by {sorted(hits)}")
    tall = {p.group for p in parts if p.high > 14.01 and p.shape.distance(Point(-60, -55)) < 27}
    print(f"above 14 within 27 of the balloon pad: {sorted(tall) if tall else 'nothing'}")
    if tall:
        problems.append("too tall near the balloon")

    # 8. Painted railway paths don't run under buildings
    for i, path in enumerate(paths):
        strip = LineString(path).buffer(2)
        for name, shape in buildings:
            if strip.intersects(shape):
                problems.append(f"rail path {i + 1} runs into {name}")

    # 9. Heights
    tops = defaultdict(float)
    for p in parts:
        tops[p.group] = max(tops[p.group], p.high)
    house_tops = [v for k, v in tops.items() if k.startswith(("town_house", "shop"))]
    others = max(v for k, v in tops.items() if k != "church" and k != "village_woods")
    print(f"house heights {min(house_tops):.1f} to {max(house_tops):.1f}; church {tops['church']:.1f}; next tallest {others:.1f}")

    # 10. Support and part counts
    for message in pinned:
        problems.append(message)
    print(f"structures with unsupported parts: {len(pinned)}")
    homes = [s for s in support if s[0].startswith(("town_house", "shop"))]
    sizes = [s[1] for s in homes]
    print(f"destructible parts per house or shop: {min(sizes)} to {max(sizes)}, mean {sum(sizes) / len(sizes):.0f}")
    for sid, n in ((s[0], s[1]) for s in homes):
        if n > 170:
            problems.append(f"{sid} has {n} parts")
    worst = max(homes, key=lambda s: s[2] / s[1])
    print(f"one slam anywhere drops at most {worst[2]} unbroken parts (breaking {worst[3]}) of {worst[1]} in {worst[0]}")
    floating = [s for s in support if s[4] < s[5]]
    print(f"with everything below 4 studs gone, structures where something above stays up: {len(floating)}")
    for s in floating:
        print(f"    {s[0]}: {s[4]} of {s[5]} upper parts fell")
    return problems


def draw(parts, plan, file):
    scale, x0, z0, x1, z1 = 7, -100, -105, 150, 160
    image = Image.new("RGB", ((x1 - x0) * scale, (z1 - z0) * scale), (126, 150, 96))
    pen = ImageDraw.Draw(image)

    def to(x, z):
        return ((x - x0) * scale, (z - z0) * scale)

    b, sq = plan["Bounds"], plan["Square"]
    pen.rectangle([to(b["MinX"], b["MinZ"]), to(b["MaxX"], b["MaxZ"])], fill=(150, 128, 100))
    for lane in plan["Lanes"]:
        pen.line([to(*p) for p in lane["Points"]], fill=(178, 172, 160), width=10 * scale, joint="curve")
    pen.rectangle([to(sq["MinX"], sq["MinZ"]), to(sq["MaxX"], sq["MaxZ"])], fill=(188, 184, 176))

    def shade(p):
        h = min(p.high / 45, 1)
        if p.sid.startswith(("town_wall", "town_tower", "town_gate")):
            return (int(70 + 80 * h),) * 3
        if p.sid == "church":
            return (int(90 + 120 * h), int(90 + 110 * h), int(140 + 100 * h))
        if p.sid.startswith("shop"):
            return (int(120 + 130 * h), int(60 + 90 * h), 60)
        if p.sid.startswith("town_house"):
            return (int(95 + 160 * h), int(70 + 140 * h), int(50 + 90 * h))
        if p.sid.startswith("town_"):
            return (210, 70, 60)
        if p.sid == "village_woods":
            return (60, 100, 50)
        return (120, 110, 90)

    for p in sorted(parts, key=lambda p: p.high):
        if p.shape.geom_type == "Polygon" and p.name not in ("Floor", "TownSquareFloor", "Kerb"):
            pen.polygon([to(x, z) for x, z in p.shape.exterior.coords], fill=shade(p), outline=(40, 32, 26))
    for name, shape, *_ in house_shapes(plan):
        pen.polygon([to(x, z) for x, z in shape.exterior.coords], outline=(0, 0, 0), width=3)
    font = ImageFont.load_default(size=13)
    for name, shape, h, (cx, cz) in house_shapes(plan):
        label = h.get("Shop") or f"{name.split()[1]} ({h['Storeys']})"
        pen.text(to(cx, cz), label, fill=(255, 255, 255), anchor="mm", font=font, stroke_width=2, stroke_fill=(0, 0, 0))
    pen.ellipse([to(-6, 13), to(6, 19)], outline=(0, 90, 255), width=3)
    pen.line([to(-15.6, -27), to(-4.4, -27)], fill=(0, 90, 255), width=5)
    pen.ellipse([to(-87, -82), to(-33, -28)], outline=(255, 255, 255), width=1)
    for lane in plan["Lanes"]:
        pen.text(to(*lane["Points"][0]), lane["Name"], fill=(255, 255, 0), font=font, stroke_width=2, stroke_fill=(0, 0, 0))
    file.parent.mkdir(exist_ok=True)
    image.save(file)


def main():
    args = argparse.ArgumentParser()
    args.add_argument("--rev", help="count the parts of this git revision instead")
    options = args.parse_args()
    parts, support, pinned, plan, paths = run(options.rev)
    print(f"village parts: {len(parts)} ({sum(1 for p in parts if p.sid != '-')} destructible)")
    groups = Counter()
    for p in parts:
        key = p.group
        for prefix in ("town_house", "shop", "cottage", "town_wall", "town_tower", "town_gate", "town_stall", "town_", "farm"):
            if key.startswith(prefix):
                key = prefix
                break
        groups[key] += 1
    print("  " + ", ".join(f"{k} {v}" for k, v in sorted(groups.items())))
    if options.rev or not plan:
        return
    problems = check(parts, support, pinned, plan, paths)
    draw(parts, plan, ROOT / "build/town-plan.png")
    print(f"wrote {ROOT / 'build/town-plan.png'}")
    for problem in problems:
        print("PROBLEM:", problem)
    print(f"{len(problems)} problem(s)")
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()
