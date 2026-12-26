--!strict
local AmbienceController = require(script.AmbienceController)
local CombatController = require(script.CombatController)
local SoundController = require(script.SoundController)
local UIController = require(script.UIController)
local VFXController = require(script.VFXController)

SoundController.Init()
AmbienceController.Init()
CombatController.Init()
VFXController.Init()
UIController.Init()

print("[Client] Destruction Game client fully initialized!")
