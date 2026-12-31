-- Just enough of the Roblox API to run the village generators outside Roblox. Used by tools/town_check.py.

local Vector3 = {}
Vector3.__index = function(v, key)
	if key == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	elseif key == "Unit" then
		local m = v.Magnitude
		return Vector3.new(v.X / m, v.Y / m, v.Z / m)
	end
	return Vector3[key]
end
function Vector3.new(x, y, z)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, Vector3)
end
Vector3.__add = function(a, b) return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
Vector3.__sub = function(a, b) return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
Vector3.__unm = function(a) return Vector3.new(-a.X, -a.Y, -a.Z) end
Vector3.__mul = function(a, b)
	if type(a) == "number" then a, b = b, a end
	if type(b) == "number" then return Vector3.new(a.X * b, a.Y * b, a.Z * b) end
	return Vector3.new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
Vector3.__div = function(a, b) return Vector3.new(a.X / b, a.Y / b, a.Z / b) end
function Vector3:Dot(o) return self.X * o.X + self.Y * o.Y + self.Z * o.Z end
function Vector3:Cross(o)
	return Vector3.new(self.Y * o.Z - self.Z * o.Y, self.Z * o.X - self.X * o.Z, self.X * o.Y - self.Y * o.X)
end
function Vector3:Min(o) return Vector3.new(math.min(self.X, o.X), math.min(self.Y, o.Y), math.min(self.Z, o.Z)) end
function Vector3:Max(o) return Vector3.new(math.max(self.X, o.X), math.max(self.Y, o.Y), math.max(self.Z, o.Z)) end
function Vector3:Floor() return Vector3.new(math.floor(self.X), math.floor(self.Y), math.floor(self.Z)) end
function Vector3:Lerp(o, t) return self + (o - self) * t end
Vector3.zero = Vector3.new(0, 0, 0)
Vector3.one = Vector3.new(1, 1, 1)
Vector3.xAxis = Vector3.new(1, 0, 0)
Vector3.yAxis = Vector3.new(0, 1, 0)
Vector3.zAxis = Vector3.new(0, 0, 1)

local Vector2 = {}
Vector2.__index = function(v, key)
	if key == "Magnitude" then return math.sqrt(v.X * v.X + v.Y * v.Y) end
	return Vector2[key]
end
function Vector2.new(x, y) return setmetatable({ X = x or 0, Y = y or 0 }, Vector2) end
Vector2.__add = function(a, b) return Vector2.new(a.X + b.X, a.Y + b.Y) end
Vector2.__sub = function(a, b) return Vector2.new(a.X - b.X, a.Y - b.Y) end
Vector2.__mul = function(a, b)
	if type(a) == "number" then a, b = b, a end
	if type(b) == "number" then return Vector2.new(a.X * b, a.Y * b) end
	return Vector2.new(a.X * b.X, a.Y * b.Y)
end
Vector2.__div = function(a, b) return Vector2.new(a.X / b, a.Y / b) end
function Vector2:Dot(o) return self.X * o.X + self.Y * o.Y end

-- CFrame: position p and a row-major rotation r
local CFrame = {}
CFrame.__index = function(c, key)
	if key == "Position" then return Vector3.new(c.p[1], c.p[2], c.p[3]) end
	if key == "X" then return c.p[1] end
	if key == "Y" then return c.p[2] end
	if key == "Z" then return c.p[3] end
	local r = c.r
	if key == "RightVector" then return Vector3.new(r[1], r[4], r[7]) end
	if key == "UpVector" then return Vector3.new(r[2], r[5], r[8]) end
	if key == "LookVector" then return Vector3.new(-r[3], -r[6], -r[9]) end
	return CFrame[key]
end
local function make(p, r) return setmetatable({ p = p, r = r }, CFrame) end
local IDENTITY = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
local function apply(r, v)
	return Vector3.new(
		r[1] * v.X + r[2] * v.Y + r[3] * v.Z,
		r[4] * v.X + r[5] * v.Y + r[6] * v.Z,
		r[7] * v.X + r[8] * v.Y + r[9] * v.Z
	)
end
local function mm(a, b)
	local out = {}
	for i = 0, 2 do
		for j = 1, 3 do
			out[i * 3 + j] = a[i * 3 + 1] * b[j] + a[i * 3 + 2] * b[j + 3] + a[i * 3 + 3] * b[j + 6]
		end
	end
	return out
end
function CFrame.new(x, y, z)
	if type(x) == "table" then return make({ x.X, x.Y, x.Z }, IDENTITY) end
	return make({ x or 0, y or 0, z or 0 }, IDENTITY)
end
CFrame.identity = CFrame.new()
function CFrame.Angles(x, y, z)
	local cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
	local rx = { 1, 0, 0, 0, cx, -sx, 0, sx, cx }
	local ry = { cy, 0, sy, 0, 1, 0, -sy, 0, cy }
	local rz = { cz, -sz, 0, sz, cz, 0, 0, 0, 1 }
	return make({ 0, 0, 0 }, mm(mm(rx, ry), rz))
end
function CFrame.fromMatrix(p, x, y, z)
	z = z or x:Cross(y).Unit
	return make({ p.X, p.Y, p.Z }, { x.X, y.X, z.X, x.Y, y.Y, z.Y, x.Z, y.Z, z.Z })
end
function CFrame.lookAlong(at, look)
	local back = -look.Unit
	local right = Vector3.yAxis:Cross(back).Unit
	return CFrame.fromMatrix(at, right, back:Cross(right), back)
end
function CFrame.lookAt(at, target) return CFrame.lookAlong(at, target - at) end
CFrame.__mul = function(a, b)
	if getmetatable(b) == Vector3 then return apply(a.r, b) + a.Position end
	local p = apply(a.r, b.Position) + a.Position
	return make({ p.X, p.Y, p.Z }, mm(a.r, b.r))
end
CFrame.__add = function(a, v) return make({ a.p[1] + v.X, a.p[2] + v.Y, a.p[3] + v.Z }, a.r) end
CFrame.__sub = function(a, v) return make({ a.p[1] - v.X, a.p[2] - v.Y, a.p[3] - v.Z }, a.r) end
local function inverse(c)
	local r = c.r
	local t = { r[1], r[4], r[7], r[2], r[5], r[8], r[3], r[6], r[9] }
	local p = -apply(t, c.Position)
	return make({ p.X, p.Y, p.Z }, t)
end
function CFrame:Inverse() return inverse(self) end
function CFrame:ToObjectSpace(o) return inverse(self) * o end
function CFrame:PointToObjectSpace(v) return inverse(self) * v end
function CFrame:PointToWorldSpace(v) return self * v end
function CFrame:GetComponents()
	local p, r = self.p, self.r
	return p[1], p[2], p[3], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9]
end

local Color3 = {}
Color3.__index = Color3
function Color3.new(r, g, b) return setmetatable({ R = r or 0, G = g or 0, B = b or 0 }, Color3) end
function Color3.fromRGB(r, g, b) return Color3.new(r / 255, g / 255, b / 255) end
function Color3:Lerp(o, t)
	return Color3.new(self.R + (o.R - self.R) * t, self.G + (o.G - self.G) * t, self.B + (o.B - self.B) * t)
end

local UDim2 = { new = function() return {} end, fromScale = function() return {} end }

local Enum = setmetatable({}, {
	__index = function(_, kind)
		return setmetatable({}, { __index = function(_, name) return kind .. "." .. name end })
	end,
})

-- Not Roblox's generator, so scattered things (trees) differ slightly from the game
local Random = {}
Random.__index = Random
function Random.new(seed) return setmetatable({ s = seed % 2147483646 + 1 }, Random) end
function Random:NextNumber(a, b)
	self.s = (self.s * 16807) % 2147483647
	local u = self.s / 2147483647
	if a then return a + u * (b - a) end
	return u
end
function Random:NextInteger(a, b) return math.floor(self:NextNumber(a, b + 1)) end

local Instance = {}
local methods = {}
local meta
meta = {
	__index = function(self, key)
		if methods[key] then return methods[key] end
		if key == "Position" then return self.CFrame.Position end
		return rawget(self, "props")[key]
	end,
	__newindex = function(self, key, value)
		if key == "Parent" and value and value.children then table.insert(value.children, self) end
		rawget(self, "props")[key] = value
	end,
}
function Instance.new(class)
	local props = { ClassName = class, Name = class, CanCollide = true, Transparency = 0 }
	return setmetatable({ props = props, children = {}, attributes = {} }, meta)
end
function methods:SetAttribute(k, v) self.attributes[k] = v end
function methods:GetAttribute(k) return self.attributes[k] end
function methods:GetAttributes() return table.clone(self.attributes) end
function methods:FindFirstChild() return nil end
function methods:Destroy() end
function methods:GetPropertyChangedSignal() return { Connect = function() end } end
function methods:GetDescendants()
	local out = {}
	local function walk(node)
		for _, child in node.children do
			table.insert(out, child)
			walk(child)
		end
	end
	walk(self)
	return out
end
function methods:IsA(class)
	local own = self.ClassName
	return own == class or (class == "BasePart" and (own == "Part" or own == "WedgePart" or own == "SpawnLocation"))
end
