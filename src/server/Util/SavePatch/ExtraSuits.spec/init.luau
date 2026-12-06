--!strict
-- Packages
local SimpleTest = require("@game/ReplicatedStorage/Packages/SimpleTest")
-- Modules
local GameDefinition = require("@game/ReplicatedStorage/Shared/Definition/Game")
-- Types
type TestMap = SimpleTest.TestMap
-- Constants
-- References
-- Global Variables
-- Private Functions
-- Class
return GameDefinition.pick({
	shl1 = function(): TestMap
		return {}
	end,
	shl2 = function(): TestMap
		return require("@self/SHL2")
	end,
	shl3 = function(): TestMap
		return {}
	end,
})
