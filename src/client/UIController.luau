--!strict
-- Wires the UI modules in UI/ together and handles the menu keys.
local UserInputService = game:GetService("UserInputService")

local Contracts = require(script.Parent.UI.Contracts)
local HUD = require(script.Parent.UI.HUD)
local Panel = require(script.Parent.UI.Panel)
local Rewards = require(script.Parent.UI.Rewards)
local State = require(script.Parent.UI.State)
local Store = require(script.Parent.UI.Store)
local Toasts = require(script.Parent.UI.Toasts)

local UIController = {}

function UIController.Init()
	Panel.Init()
	Toasts.Init()
	Store.Init()
	Contracts.Init()
	Rewards.Init()
	HUD.Init()
	State.Init() -- last, so every listener is in place before data arrives

	UserInputService.InputBegan:Connect(function(input, processed)
		local key = input.KeyCode
		-- Escape and ButtonB are often marked processed, but should still close a panel
		if Panel.Current() and (key == Enum.KeyCode.Escape or key == Enum.KeyCode.ButtonB) then
			Panel.CloseCurrent()
			return
		end
		if processed then
			return
		end
		if key == Enum.KeyCode.B then
			if Panel.Current() then
				Panel.CloseCurrent()
			else
				Store.Toggle()
			end
		elseif key == Enum.KeyCode.ButtonY then
			Store.Toggle()
		end
	end)
end

return UIController
