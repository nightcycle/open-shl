--!strict
-- Packages
local TypeUnionLib = require("@game/ReplicatedStorage/Packages/TypeUnionLib")
local Result = TypeUnionLib.Result
-- Modules
local LegacyCharacterFilter = require("@game/ServerScriptService/Server/Util/LegacyCharacterFilter")
local LegacyDataMigration = require("@game/ServerScriptService/Server/Util/LegacyDataMigration")
local LegacyStoreDefinition = require("@game/ServerScriptService/Server/Definition/LegacyStore")
-- Types
local CharacterType = require("@game/ReplicatedStorage/Shared/Type/Character")
local SavePatchType = require("@game/ServerScriptService/Server/Type/SavePatch")
local SaveType = require("@game/ServerScriptService/Server/Type/Save")

type Character = CharacterType.Character
type Context = SavePatchType.Context
type Patch = SavePatchType.Patch
type PlayerSave = SaveType.PlayerSave
type Result<V, E> = TypeUnionLib.Result<V, E>
-- Constants
-- this is the old converter's raw index cutoff, independent of any future entitlement changes
local PREVIOUS_SLOT_LIMIT = 20
-- References
-- Global Variables
-- Private Functions
local function apply(save: PlayerSave, context: Context): Result<true, string>
	if context.PriorImportVersion == 0 then
		return Result.ok(true :: any) :: TypeUnionLib.Ok<true>
	end
	local stored = context.Read(LegacyStoreDefinition.Characters)
	if stored.IsErr then
		return Result.err(stored.Value)
	end
	if stored.Value.IsNone then
		return Result.ok(true :: any) :: TypeUnionLib.Ok<true>
	end
	local slots = LegacyStoreDefinition.decodeList(stored.Value.Value)
	if slots.IsErr then
		return Result.err(`legacy characters couldn't be decoded: {slots.Value}`)
	end
	local originals, _, sourceIndices = LegacyDataMigration.toCharacters(slots.Value)
	local existing: { [string]: boolean } = {}
	for _, character in save.Characters do
		existing[character.Id] = true
	end
	local missing: { Character } = {}
	for _, character in originals do
		-- use the first valid original occurrence. an overflow duplicate of an ordinary slot cannot restore a
		-- character the player deleted, and an existing overflow character keeps all of its subsequent edits
		if sourceIndices[character.Id] > PREVIOUS_SLOT_LIMIT and not existing[character.Id] then
			table.insert(missing, character)
		end
	end
	local filtered = LegacyCharacterFilter.filter(missing, context.UserId)
	if filtered.IsErr then
		return Result.err(`the text of recovered characters couldn't be filtered: {filtered.Value}`)
	end
	for _, character in filtered.Value do
		table.insert(save.Characters, character)
	end
	return Result.ok(true :: any) :: TypeUnionLib.Ok<true>
end
-- Class
local PATCH: Patch = table.freeze({ Id = "shl2-extra-suits-v1", Apply = apply })
return PATCH
