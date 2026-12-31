--!strict
-- Colours, fonts and component helpers shared by every panel: dark oak, parchment and brass.
local TweenService = game:GetService("TweenService")

local SoundController = require(script.Parent.Parent.SoundController)

local Theme = {
	Oak = Color3.fromRGB(58, 38, 24),
	OakDark = Color3.fromRGB(36, 23, 15),
	Parchment = Color3.fromRGB(232, 214, 172),
	Ink = Color3.fromRGB(48, 32, 20),
	Brass = Color3.fromRGB(184, 142, 66),
	Gold = Color3.fromRGB(255, 214, 110),
	Green = Color3.fromRGB(74, 112, 46),
	Red = Color3.fromRGB(140, 46, 36),
	Blue = Color3.fromRGB(52, 86, 122),
	Grey = Color3.fromRGB(110, 100, 86),
	TitleFont = Enum.Font.Fantasy,
	BodyFont = Enum.Font.Merriweather,
	NumberFont = Enum.Font.GothamBold,
}

export type ButtonSpec = {
	Text: string,
	Color: Color3,
	Disabled: boolean?,
	OnClick: (() -> ())?,
}

export type CardSpec = {
	Key: string?, -- names the buttons so a rebuilt card can be matched. Defaults to the title
	Title: string,
	TitleColor: Color3?,
	Description: string,
	Buttons: { ButtonSpec }?,
	Rows: { { ButtonSpec } }?, -- full width rows of buttons under the text, for cards with many choices
	Progress: number?,
	Compact: boolean,
	TextHeight: number?, -- for cards with more to say than three lines
}

function Theme.formatNumber(n: number): string
	local formatted = tostring(math.floor(n))
	local replaced = 1
	while replaced > 0 do
		formatted, replaced = string.gsub(formatted, "^(-?%d+)(%d%d%d)", "%1,%2")
	end
	return formatted
end

function Theme.corner(parent: Instance, radius: number?)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 8)
	corner.Parent = parent
end

function Theme.stroke(parent: Instance, color: Color3?, thickness: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Theme.Brass
	stroke.Thickness = thickness or 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

function Theme.frame(parent: Instance, color: Color3?): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = color or Theme.Oak
	frame.BackgroundTransparency = if color then 0 else 0.08
	frame.BorderSizePixel = 0
	frame.Parent = parent
	Theme.corner(frame)
	return frame
end

function Theme.label(parent: Instance, text: string, size: number, color: Color3?, font: Enum.Font?): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextSize = size
	label.TextColor3 = color or Theme.Parchment
	label.Font = font or Theme.BodyFont
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Parent = parent
	return label
end

-- A progress bar. Set the returned fill's X scale from 0 to 1.
function Theme.bar(parent: Instance, color: Color3?): (Frame, Frame)
	local track = Theme.frame(parent, Theme.OakDark)
	Theme.corner(track, 4)
	local fill = Theme.frame(track, color or Theme.Brass)
	fill.Size = UDim2.fromScale(0, 1)
	return track, fill
end

function Theme.button(parent: Instance, spec: ButtonSpec): TextButton
	local button = Instance.new("TextButton")
	button.BackgroundColor3 = spec.Color
	button.BorderSizePixel = 0
	button.AutoButtonColor = not spec.Disabled
	button.Text = spec.Text
	button.TextColor3 = if spec.Disabled then Theme.Parchment else Color3.fromRGB(255, 244, 220)
	button.Font = Theme.TitleFont
	button.TextScaled = true
	button.Parent = parent
	Theme.corner(button)
	Theme.stroke(button, Theme.Brass, 1.5)

	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize = 9
	limit.MaxTextSize = 17
	limit.Parent = button
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 3)
	padding.PaddingRight = UDim.new(0, 3)
	padding.PaddingTop = UDim.new(0, 6)
	padding.PaddingBottom = UDim.new(0, 6)
	padding.Parent = button

	local scale = Instance.new("UIScale")
	scale.Parent = button
	local onClick = spec.OnClick
	if onClick and not spec.Disabled then
		button.Activated:Connect(function()
			SoundController.Play("Click")
			scale.Scale = 0.93
			TweenService:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Back), { Scale = 1 }):Play()
			onClick()
		end)
	end
	return button
end

-- The one card used by every list. Compact cards put their buttons under the text.
function Theme.card(parent: Instance, spec: CardSpec): Frame
	local buttons: { ButtonSpec } = spec.Buttons or {}
	local below = spec.Compact and #buttons > 0
	local textHeight = spec.TextHeight or 82
	local height = textHeight
	if spec.Progress then
		height += 14
	end
	if below then
		height += 52
	end
	local rows: { { ButtonSpec } } = spec.Rows or {}
	local rowsTop = height - 4
	height += #rows * 50

	local card = Theme.frame(parent, Theme.Parchment)
	card.Size = UDim2.new(1, -10, 0, height)

	local buttonWidth = 112
	local reserved = if below or #buttons == 0 then 0 else #buttons * (buttonWidth + 8)

	local title = Theme.label(card, spec.Title, 18, spec.TitleColor or Theme.Ink, Theme.TitleFont)
	title.Position = UDim2.fromOffset(12, 6)
	title.Size = UDim2.new(1, -24 - reserved, 0, 24)
	title.TextXAlignment = Enum.TextXAlignment.Left
	if spec.TitleColor then
		title.TextStrokeColor3 = Theme.OakDark
		title.TextStrokeTransparency = 0.3
	end

	local description = Theme.label(card, spec.Description, 12, Theme.Ink)
	description.Name = "Description"
	description.Position = UDim2.fromOffset(12, 31)
	description.Size = UDim2.new(1, -24 - reserved, 0, textHeight - 36)
	description.TextWrapped = true
	description.TextXAlignment = Enum.TextXAlignment.Left
	description.TextYAlignment = Enum.TextYAlignment.Top

	if spec.Progress then
		local track, fill = Theme.bar(card, Theme.Green)
		track.Position = UDim2.fromOffset(12, textHeight - 2)
		track.Size = UDim2.new(1, -24, 0, 8)
		fill.Size = UDim2.fromScale(math.clamp(spec.Progress, 0, 1), 1)
	end

	local function cardButton(buttonSpec: ButtonSpec): TextButton
		local button = Theme.button(card, buttonSpec)
		local padding = button:FindFirstChildOfClass("UIPadding")
		if padding then
			padding.PaddingLeft = UDim.new(0, 8)
			padding.PaddingRight = UDim.new(0, 8)
		end
		return button
	end

	for rowIndex, row in rows do
		for index, buttonSpec in row do
			local button = cardButton(buttonSpec)
			button.Name = (spec.Key or spec.Title) .. ":" .. rowIndex .. ":" .. index
			button.Position = UDim2.new((index - 1) / #row, 8, 0, rowsTop + (rowIndex - 1) * 50)
			button.Size = UDim2.new(1 / #row, -16, 0, 44)
		end
	end

	for index, buttonSpec in buttons do
		local button = cardButton(buttonSpec)
		button.Name = (spec.Key or spec.Title) .. ":" .. index
		if below then
			local share = 1 / #buttons
			button.Position = UDim2.new((index - 1) * share, 8, 1, -52)
			button.Size = UDim2.new(share, -16, 0, 44)
		else
			button.AnchorPoint = Vector2.new(1, 0.5)
			button.Position = UDim2.new(1, -10 - (#buttons - index) * (buttonWidth + 8), 0.5, 0)
			button.Size = UDim2.fromOffset(buttonWidth, 44)
		end
	end
	return card
end

return Theme
