--!strict
-- Packages
-- Modules
local GameDefinition = require("@game/ReplicatedStorage/Shared/Definition/Game")
-- Types
local SavePatchType = require("@game/ServerScriptService/Server/Type/SavePatch")
type Pipeline = SavePatchType.Pipeline
-- Constants
local EMPTY: Pipeline = table.freeze({ Conversion = table.freeze({}), General = table.freeze({}) })
-- References
-- Global Variables
-- Private Functions
-- Class
return GameDefinition.pick({
	shl1 = function(): Pipeline
		return EMPTY
	end,
	shl2 = function(): Pipeline
		return require("@self/SHL2")
	end,
	shl3 = function(): Pipeline
		return EMPTY
	end,
})
