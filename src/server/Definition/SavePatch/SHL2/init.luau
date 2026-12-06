--!strict
-- Packages
-- Modules
local ExtraSuits = require("@self/ExtraSuits")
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
	Conversion = table.freeze({ OptionalFaces, ExtraSuits }),
	General = table.freeze({}),
})
return PIPELINE
