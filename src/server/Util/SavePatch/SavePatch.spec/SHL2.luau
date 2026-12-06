--!strict
-- Packages
local TableUtil = require("@game/ReplicatedStorage/Packages/TableUtil")
local TypeUnionLib = require("@game/ReplicatedStorage/Packages/TypeUnionLib")
local Result = TypeUnionLib.Result
local Option = TypeUnionLib.Option
-- Modules
local CharacterConstructor = require("@game/ReplicatedStorage/Shared/Constructor/Character")
local DataService = require("@game/ServerScriptService/Server/Service/Data")
local FakeDataStoreUtil = require("@game/ServerScriptService/Server/Util/FakeDataStore")
local LegacyStoreDefinition = require("@game/ServerScriptService/Server/Definition/LegacyStore")
local OptionalFaces = require("@game/ServerScriptService/Server/Definition/SavePatch/SHL2/OptionalFaces")
local SavePatchUtil = require("@game/ServerScriptService/Server/Util/SavePatch")
local SpecUtil = require("@game/ServerScriptService/Server/Util/Spec")
local StoreDefinition = require("@game/ServerScriptService/Server/Definition/Store")
-- Types
local SavePatchType = require("@game/ServerScriptService/Server/Type/SavePatch")
local SaveType = require("@game/ServerScriptService/Server/Type/Save")
type PlayerSave = SaveType.PlayerSave
type Context = SavePatchType.Context
type Pipeline = SavePatchType.Pipeline
type Result<V, E> = TypeUnionLib.Result<V, E>
type Option<V> = TypeUnionLib.Option<V>
type ReadOnlyStore<V> = StoreDefinition.ReadOnlyStore<V>
-- Constants
local USER_ID = 1
local EYES = "cosmetics_eyes_neutral"
local MOUTH = "cosmetics_mouth_neutral"
local CHANGED_EYES = "cosmetics_eyes_angry"
local PATCH_ID = "conversion/shl2-optional-faces-v1"
local FACE_PIPELINE: Pipeline = { Conversion = { OptionalFaces }, General = {} }
-- References
local HttpService = game:GetService("HttpService")
-- Global Variables
-- Private Functions
local function startData(): () -> ()
	assert(not DataService.IsInitialized, `the data service is already initialized`)
	return DataService.init()
end

local function ok(): Result<true, string>
	return Result.ok(true :: any) :: TypeUnionLib.Ok<true>
end

local function newSave(): PlayerSave
	local save = TableUtil.deepCopy(StoreDefinition.Player.Default())
	save.LegacyImportVersion = 1
	save.Balances = { Credits = 734, Gems = 19 }
	save.Characters = {}
	for index = 1, 5 do
		local character = TableUtil.deepCopy(CharacterConstructor.new())
		character.Id = `patch-slot-{index}`
		for _, identity in character.Identities do
			assert(identity, `the fixture has no identity`)
			identity.Profile.Name = "an edited fixture"
			identity.Appearance.Items = {
				{ DefinitionId = EYES, TextureGroups = {} },
				{ DefinitionId = MOUTH, TextureGroups = {} },
			}
		end
		table.insert(save.Characters, character)
	end
	save.ActiveCharacterId = save.Characters[2].Id
	TableUtil.deepFreeze(save)
	return save
end

local function newIdentity(id: string, eyes: boolean, mouth: boolean): { any }
	local identity: { any } = { { {} :: any, "Neutral", id, "None", "None" }, { "", "" }, "Pastel brown" }
	if eyes then
		table.insert(identity, { EYES })
	end
	if mouth then
		table.insert(identity, { MOUTH })
	end
	return identity
end

local function newSlot(index: number, eyes: boolean, mouth: boolean): { any }
	local id = `patch-slot-{index}`
	return { id :: any, newIdentity(id, eyes, mouth), newIdentity(id, eyes, mouth) }
end

local function newContext(raw: unknown, priorVersion: number?): (Context, () -> number)
	local count = 0
	local context: Context = {
		UserId = USER_ID,
		PriorImportVersion = priorVersion or 1,
		Read = function<V>(_store: ReadOnlyStore<V>): Result<Option<V>, string>
			count += 1
			return Result.ok(if raw == nil then Option.none() else Option.some(raw :: any))
		end,
	}
	return context, function(): number
		return count
	end
end
-- Class
return {
	OptionalFaces = SpecUtil.newScenario(function()
		local save = TableUtil.deepCopy(newSave())
		save.Characters[3].Identities.Main.Appearance.Items[1].DefinitionId = CHANGED_EYES
		local original = {
			newSlot(1, false, false),
			newSlot(2, true, true),
			newSlot(3, false, false),
			-- slot 4 is new, so it has no original to compare
			newSlot(5, false, false),
			-- the first valid occurrence wins; this duplicate cannot restore the face of slot 1
			newSlot(1, true, true),
		}
		original[4][3] = newIdentity("patch-slot-5", true, false)
		local expected = TableUtil.deepCopy(save)
		for _, identity in expected.Characters[1].Identities do
			assert(identity, `the fixture has no identity`)
			identity.Appearance.Items = {}
		end
		table.remove(expected.Characters[3].Identities.Main.Appearance.Items, 2)
		assert(expected.Characters[3].Identities.Secret, `the third slot has no secret identity`).Appearance.Items = {}
		assert(expected.Characters[5].Identities.Secret, `the fifth slot has no secret identity`).Appearance.Items = {}
		table.remove(expected.Characters[5].Identities.Main.Appearance.Items, 2)
		expected.AppliedPatches = { [PATCH_ID] = true }
		local before = TableUtil.deepCopy(save)
		local context, count = newContext(HttpService:JSONEncode(original))
		local patched = SavePatchUtil.run(save, FACE_PIPELINE, context)
		assert(patched.IsOk, `the face repair failed: {tostring(patched.Value)}`)
		assert(SpecUtil.getIfEqual(patched.Value, expected), `the repair changed more than the unwanted face items`)
		assert(SpecUtil.getIfEqual(save, before), `the repair mutated the original document`)
		assert(count() == 1 and table.isfrozen(patched.Value), `the repair didn't finish as one frozen batch`)
		local edited = TableUtil.deepCopy(patched.Value)
		table.insert(edited.Characters[1].Identities.Main.Appearance.Items, { DefinitionId = EYES, TextureGroups = {} })
		local repeated = SavePatchUtil.run(edited, FACE_PIPELINE, context)
		assert(
			repeated.IsOk and repeated.Value == edited and count() == 1,
			`a later neutral face edit was repaired again`
		)
	end),

	FreshAndMissing = SpecUtil.newScenario(function()
		local save = newSave()
		local fresh, count = newContext("not json", 0)
		assert(
			SavePatchUtil.run(save, FACE_PIPELINE, fresh).IsOk and count() == 0,
			`a fresh import read old data again`
		)
		local missing = newContext(nil)
		local res = SavePatchUtil.run(save, FACE_PIPELINE, missing)
		assert(
			res.IsOk and SpecUtil.getIfEqual(res.Value.Characters, save.Characters),
			`missing originals changed a face`
		)
		local malformed = newContext("not json")
		assert(SavePatchUtil.run(save, FACE_PIPELINE, malformed).IsErr, `malformed originals were marked repaired`)
		local invalid = newContext(HttpService:JSONEncode({ { "patch-slot-1", "invalid", "invalid" } }))
		res = SavePatchUtil.run(save, FACE_PIPELINE, invalid)
		assert(
			res.IsOk and SpecUtil.getIfEqual(res.Value.Characters, save.Characters),
			`an invalid original removed a face`
		)
	end),

	AtomicRetry = SpecUtil.newScenario(function()
		local save = newSave()
		local before = TableUtil.deepCopy(save)
		local shouldFail = true
		local order: { string } = {}
		local pipeline: Pipeline = {
			Conversion = {
				{
					Id = "first",
					Apply = function(draft: PlayerSave): Result<true, string>
						table.insert(order, "first")
						draft.Balances.Credits += 1
						return ok()
					end,
				},
				{
					Id = "second",
					Apply = function(): Result<true, string>
						table.insert(order, "second")
						return if shouldFail then Result.err("retry this fixture") else ok()
					end,
				},
			},
			General = {
				{
					Id = "first",
					Apply = function(draft: PlayerSave): Result<true, string>
						table.insert(order, "general")
						draft.Balances.Gems += 1
						return ok()
					end,
				},
			},
		}
		local context = newContext(nil)
		assert(SavePatchUtil.run(save, pipeline, context).IsErr, `a failed batch was accepted`)
		assert(SpecUtil.getIfEqual(save, before), `a failed batch leaked changes or completion marks`)
		shouldFail = false
		table.clear(order)
		local res = SavePatchUtil.run(save, pipeline, context)
		assert(
			res.IsOk and res.Value.Balances.Credits == 735 and res.Value.Balances.Gems == 20,
			`retry lost or doubled a patch`
		)
		assert(SpecUtil.getIfEqual(order, { "first", "second", "general" }), `the pipeline order changed`)
		assert(
			res.Value.AppliedPatches and res.Value.AppliedPatches["general/first"],
			`the general patch wasn't recorded`
		)
		local repeated = SavePatchUtil.run(res.Value, pipeline, context)
		assert(repeated.IsOk and repeated.Value == res.Value and #order == 3, `a completed batch ran again`)
		pipeline.General[1].Apply = function(draft: PlayerSave): Result<true, string>
			draft.ActiveCharacterId = "missing"
			return ok()
		end
		assert(SavePatchUtil.run(save, pipeline, context).IsErr, `an invalid patched save was accepted`)
		pipeline.General[1].Apply = function(): Result<true, string>
			error("fixture patch threw")
		end
		assert(SavePatchUtil.run(save, pipeline, context).IsErr, `a thrown patch wasn't caught`)
		assert(SpecUtil.getIfEqual(save, before), `a thrown patch leaked changes`)
		pipeline.General[1].Apply = (function() end) :: any
		local malformed = SavePatchUtil.run(save, pipeline, context)
		assert(
			malformed.IsErr and string.find(malformed.Value, "general/first", 1, true),
			`a malformed callback escaped its named error`
		)
	end),

	ReadRetry = SpecUtil.newScenario(function()
		local destroy = startData()
		local worked, problem = pcall(function()
			assert(DataService.IsInitialized, `the data service isn't initialized`)
			local fake = FakeDataStoreUtil.new()
			DataService:SetDataStoreService(fake)
			local store = LegacyStoreDefinition.Characters
			local key = store.GetKey(USER_ID)
			fake:Plant(store.Name, key, 17)
			local save = newSave()
			assert(
				SavePatchUtil.run(save, FACE_PIPELINE, SavePatchUtil.newContext(USER_ID, 1)).IsErr,
				`a bad read was accepted`
			)
			assert(save.AppliedPatches and next(save.AppliedPatches) == nil, `a failed read was marked complete`)
			fake:Plant(store.Name, key, HttpService:JSONEncode({ newSlot(1, false, false) }))
			local context = SavePatchUtil.newContext(USER_ID, 1)
			local res = SavePatchUtil.run(save, FACE_PIPELINE, context)
			assert(
				res.IsOk and #res.Value.Characters[1].Identities.Main.Appearance.Items == 0,
				`a repaired source wasn't retried`
			)
			context.Read(store)
			assert(#fake:GetCalls() == 2, `the per-load legacy read wasn't cached`)
			for _, call in fake:GetCalls() do
				assert(call.Method == "GetAsync", `a repair wrote a legacy store`)
			end
		end)
		destroy()
		assert(worked, tostring(problem))
	end),
}
