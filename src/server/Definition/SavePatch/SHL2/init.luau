--!strict
-- Packages
-- Modules
local OptionalFaces = require("@self/OptionalFaces")
-- Types
local SavePatchType = require("@game/ServerScriptService/Server/Type/SavePatch")
type Pipeline = SavePatchType.Pipeline
-- Constants
-- References
-- Global Variables
-- Private Functions
-- Class
local PIPELINE: Pipeline = table.freeze({
	Conversion = table.freeze({ OptionalFaces }),
	General = table.freeze({}),
})
return PIPELINE
