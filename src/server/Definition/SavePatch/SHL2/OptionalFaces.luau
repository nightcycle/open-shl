--!strict
-- Packages
local TypeUnionLib = require("@game/ReplicatedStorage/Packages/TypeUnionLib")
local Result = TypeUnionLib.Result
-- Modules
local LegacyDataMigration = require("@game/ServerScriptService/Server/Util/LegacyDataMigration")
local LegacyStoreDefinition = require("@game/ServerScriptService/Server/Definition/LegacyStore")
-- Types
local AppearanceType = require("@game/ReplicatedStorage/Shared/Type/Character/Identity/Appearance")
local CharacterType = require("@game/ReplicatedStorage/Shared/Type/Character")
local SavePatchType = require("@game/ServerScriptService/Server/Type/SavePatch")
local SaveType = require("@game/ServerScriptService/Server/Type/Save")
type Character = CharacterType.Character
type Item = AppearanceType.Item
type Context = SavePatchType.Context
type Patch = SavePatchType.Patch
type PlayerSave = SaveType.PlayerSave
type Result<V, E> = TypeUnionLib.Result<V, E>
-- Constants
local DEFAULTS: { [string]: string } = table.freeze({
	cosmetics_eyes_neutral = "cosmetics_eyes_",
	cosmetics_mouth_neutral = "cosmetics_mouth_",
})
-- References
-- Global Variables
-- Private Functions
local function apply(save: PlayerSave, context: Context): Result<true, string>
	-- a fresh conversion already preserves missing items; only saves that predate this fix need their old context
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
	-- the converter's first valid occurrence wins, exactly as it did on the initial import. invalid slots supply
	-- no evidence and cannot cause a current character to lose anything
	local originals = LegacyDataMigration.toCharacters(slots.Value)
	local byId: { [string]: Character } = {}
	for _, character in originals do
		byId[character.Id] = character
	end
	for _, character in save.Characters do
		local original = byId[character.Id]
		if not original then
			continue
		end
		for identityKey, identity in character.Identities do
			local prior = original.Identities[identityKey]
			if not identity or not prior then
				continue
			end
			for defaultId, prefix in DEFAULTS do
				local wasWorn = false
				for _, item: Item in prior.Appearance.Items do
					wasWorn = wasWorn or string.sub(item.DefinitionId, 1, #prefix) == prefix
				end
				if wasWorn then
					continue
				end
				-- historical saves have no face edit history. the agreed repair restores absence for ambiguous neutral
				-- choices, while every non-default choice stays. the completion ledger protects every later edit
				for index = #identity.Appearance.Items, 1, -1 do
					if identity.Appearance.Items[index].DefinitionId == defaultId then
						table.remove(identity.Appearance.Items, index)
					end
				end
			end
		end
	end
	return Result.ok(true :: any) :: TypeUnionLib.Ok<true>
end
-- Class
local PATCH: Patch = table.freeze({ Id = "shl2-optional-faces-v1", Apply = apply })
return PATCH
