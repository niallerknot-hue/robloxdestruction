--!strict
-- Small fittings shared by the railway's stations, the balloon field and the village shops
local PartBuilder = require(script.Parent.PartBuilder)

local RailKit = {}

local IRON = Color3.fromRGB(45, 45, 50)
local BOARD = Color3.fromRGB(32, 54, 44)
local LETTERS = Color3.fromRGB(245, 232, 190)

-- Lettering on one face of a board. A broken part is only made invisible, so the lettering has to hide with it.
function RailKit.Letter(part: BasePart, text: string, face: Enum.NormalId, color: Color3?)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.3
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.9, 0.86)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Antique
	label.TextColor3 = color or LETTERS
	label.TextScaled = true
	label.Text = text
	label.Parent = gui
	part:GetPropertyChangedSignal("Transparency"):Connect(function()
		gui.Enabled = part.Transparency < 1
	end)
end

-- A board whose Front face looks along cf's look direction
function RailKit.Board(s: PartBuilder.Structure, cf: CFrame, width: number, height: number, text: string): Part
	local board = PartBuilder.Piece(
		s,
		"NameBoard",
		Vector3.new(width, height, 0.4),
		cf,
		BOARD,
		Enum.Material.WoodPlanks,
		"Timber"
	)
	RailKit.Letter(board, text, Enum.NormalId.Front)
	RailKit.Letter(board, text, Enum.NormalId.Back)
	return board
end

-- A bench standing on cf, facing cf's look direction
function RailKit.Bench(s: PartBuilder.Structure, cf: CFrame, color: Color3)
	for _, x in { -2.4, 2.4 } do
		PartBuilder.Piece(
			s,
			"BenchLeg",
			Vector3.new(0.4, 1.3, 1.4),
			cf * CFrame.new(x, 0.65, 0),
			IRON,
			Enum.Material.Metal,
			"Timber"
		)
	end
	PartBuilder.Piece(
		s,
		"BenchSeat",
		Vector3.new(6, 0.35, 1.6),
		cf * CFrame.new(0, 1.45, 0),
		color,
		Enum.Material.WoodPlanks,
		"Timber"
	)
	PartBuilder.Piece(
		s,
		"BenchBack",
		Vector3.new(6, 1.5, 0.3),
		cf * CFrame.new(0, 2.35, 0.65),
		color,
		Enum.Material.WoodPlanks,
		"Timber"
	)
end

-- A lamp that glows but carries no light of its own: the client lights only parts named "Lantern", and there is a
-- limit to how many of those it will light
function RailKit.Lamp(s: PartBuilder.Structure, cf: CFrame, height: number)
	PartBuilder.Post(s, cf, height, 0.5, IRON, Enum.Material.Metal)
	PartBuilder.Piece(
		s,
		"StationLamp",
		Vector3.new(1.2, 1.4, 1.2),
		cf * CFrame.new(0, height + 0.7, 0),
		Color3.fromRGB(255, 205, 110),
		Enum.Material.Neon,
		"Glass"
	)
end

return RailKit
