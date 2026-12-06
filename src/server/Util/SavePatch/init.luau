--!strict
-- Packages
local TableUtil = require("@game/ReplicatedStorage/Packages/TableUtil")
local TypeUnionLib = require("@game/ReplicatedStorage/Packages/TypeUnionLib")
local Result = TypeUnionLib.Result
-- Modules
local DataService = require("@game/ServerScriptService/Server/Service/Data")
local StoreDefinition = require("@game/ServerScriptService/Server/Definition/Store")
-- Types
local SavePatchType = require("@game/ServerScriptService/Server/Type/SavePatch")
local SaveType = require("@game/ServerScriptService/Server/Type/Save")
type Result<V, E> = TypeUnionLib.Result<V, E>
type Option<V> = TypeUnionLib.Option<V>
type ReadOnlyStore<V> = StoreDefinition.ReadOnlyStore<V>
type PlayerSave = SaveType.PlayerSave
type Context = SavePatchType.Context
type Pipeline = SavePatchType.Pipeline
-- Constants
-- References
-- Global Variables
-- Private Functions
local function isResult(value: unknown): boolean
	if type(value) ~= "table" then
		return false
	end
	local res = value :: { [string]: unknown }
	return (res.IsOk == true and res.IsErr == false and res.Value == true)
		or (res.IsErr == true and res.IsOk == false and type(res.Value) == "string")
end
-- Class
local Util = {}

-- each batch has its own cache; a failed read is retried on the next load, and no legacy store is ever written
function Util.newContext(userId: number, priorImportVersion: number): Context
	local reads: { [string]: Result<Option<any>, string> } = {}
	return {
		UserId = userId,
		PriorImportVersion = priorImportVersion,
		Read = function<V>(store: ReadOnlyStore<V>): Result<Option<V>, string>
			local key = `{store.Name}/{store.GetKey(userId)}`
			local cached = reads[key]
			if cached then
				return cached
			end
			if not DataService.IsInitialized then
				return Result.err(`the data service isn't initialized`)
			end
			local res = DataService:Read(store, userId)
			reads[key] = res
			return res
		end,
	}
end

-- conversion repairs precede general save patches. ids are permanent, and new patches are appended to their list
function Util.run(save: PlayerSave, pipeline: Pipeline, context: Context): Result<PlayerSave, string>
	local out: PlayerSave? = nil
	local ids: { [string]: boolean } = {}
	for _, group in
		{ { Name = "conversion", Steps = pipeline.Conversion }, { Name = "general", Steps = pipeline.General } }
	do
		for _, patch in group.Steps do
			local id = `{group.Name}/{patch.Id}`
			if patch.Id == "" or ids[id] then
				return Result.err(`duplicate or empty save patch id: {id}`)
			end
			ids[id] = true
			if save.AppliedPatches and save.AppliedPatches[id] then
				continue
			end
			if not out then
				out = TableUtil.deepCopy(save)
			end
			local draft = assert(out, `the patch has no draft`)
			local applied, res = pcall(patch.Apply, draft, context)
			if not applied then
				return Result.err(`save patch {id} failed: {tostring(res)}`)
			end
			if not isResult(res) then
				return Result.err(`save patch {id} returned an invalid result`)
			end
			if res.IsErr then
				return Result.err(`save patch {id} failed: {res.Value}`)
			end
			local completed = draft.AppliedPatches or {}
			completed[id] = true
			draft.AppliedPatches = completed
		end
	end
	if not out then
		return Result.ok(save)
	end
	local isSave, problem = StoreDefinition.Player.Validator(out)
	if not isSave then
		return Result.err(`patched save is invalid: {tostring(problem)}`)
	end
	TableUtil.deepFreeze(out)
	return Result.ok(out)
end

return Util
