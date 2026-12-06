--!strict
-- Packages
local TableUtil = require("@game/ReplicatedStorage/Packages/TableUtil")
local TypeUnionLib = require("@game/ReplicatedStorage/Packages/TypeUnionLib")
local Result = TypeUnionLib.Result
local Option = TypeUnionLib.Option
-- Modules
local CharacterConstructor = require("@game/ReplicatedStorage/Shared/Constructor/Character")
local ExtraSuits = require("@game/ServerScriptService/Server/Definition/SavePatch/SHL2/ExtraSuits")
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
local PATCH_ID = "conversion/shl2-extra-suits-v1"
local PIPELINE: Pipeline = { Conversion = { ExtraSuits }, General = {} }
-- References
local HttpService = game:GetService("HttpService")
-- Global Variables
-- Private Functions
local function newSlot(id: string, name: string?): { any }
	local identity: { any } = { { {} :: any, "Neutral", id, "None", "None" }, { "", name or "" }, "Pastel brown" }
	return { id :: any, identity, identity }
end

-- Roblox's JSON encoder truncates sparse tables, so spell the original array's null gaps explicitly
local function encodeSlots(slots: { [number]: unknown }): string
	local length = 0
	for index in slots do
		length = math.max(length, index)
	end
	local values: { string } = {}
	for index = 1, length do
		values[index] = if slots[index] == nil then "null" else HttpService:JSONEncode(slots[index])
	end
	return `[{table.concat(values, ",")}]`
end

local function newSave(): PlayerSave
	local save = TableUtil.deepCopy(StoreDefinition.Player.Default())
	save.LegacyImportVersion = 1
	save.Balances = { Credits = 875, Gems = 23 }
	save.Characters = {}
	for _, id in { "kept", "slot-21" } do
		local character = TableUtil.deepCopy(CharacterConstructor.new())
		character.Id = id
		character.Identities.Main.Profile.Name = "a current edit"
		table.insert(save.Characters, character)
	end
	save.ActiveCharacterId = "kept"
	save.AppliedPatches = { ["conversion/shl2-optional-faces-v1"] = true }
	return save
end

local function newContext(raw: unknown, priorVersion: number?): (Context, () -> number)
	local count = 0
	return {
		-- not the play-test player: nonempty raw text must fail filtering rather than being stored unfiltered
		UserId = 1,
		PriorImportVersion = priorVersion or 1,
		Read = function<V>(_store: ReadOnlyStore<V>): Result<Option<V>, string>
			count += 1
			return Result.ok(if raw == nil then Option.none() else Option.some(raw :: any))
		end,
	}, function(): number
		return count
	end
end

local function recovery()
	local raw: { [number]: unknown } = {
		[1] = newSlot("prefix-duplicate"),
		[2] = newSlot("regular-deleted"),
		[21] = newSlot("slot-21"),
		[22] = newSlot("extra-a"),
		[23] = newSlot("prefix-duplicate"),
		[24] = "None",
		[25] = newSlot("extra-b"),
		[26] = newSlot("extra-a"),
		[28] = newSlot("extra-c"),
	}
	local save = newSave()
	local before = TableUtil.deepCopy(save)
	local context, count = newContext(encodeSlots(raw))
	local repaired = SavePatchUtil.run(save, PIPELINE, context)
	assert(repaired.IsOk, `extra suits weren't recovered: {tostring(repaired.Value)}`)
	local out = repaired.Value
	local ids: { string } = {}
	for _, character in out.Characters do
		table.insert(ids, character.Id)
	end
	assert(
		SpecUtil.getIfEqual(ids, { "kept", "slot-21", "extra-a", "extra-b", "extra-c" }),
		`recovery lost, duplicated or restored an ordinary slot`
	)
	local expected = TableUtil.deepCopy(save)
	for index = 3, 5 do
		table.insert(expected.Characters, out.Characters[index])
	end
	assert(expected.AppliedPatches, `the fixture has no ledger`)[PATCH_ID] = true
	assert(
		SpecUtil.getIfEqual(out, expected),
		`recovery changed an existing character, selection, balance or other field`
	)
	assert(SpecUtil.getIfEqual(save, before), `recovery mutated the original document`)
	-- a deleted recovered suit and a subsequent edit both survive even if this function is called again
	local edited = TableUtil.deepCopy(out)
	table.remove(edited.Characters, 3)
	edited.Characters[3].Identities.Main.Profile.Name = "later edit"
	local again = SavePatchUtil.run(edited, PIPELINE, context)
	assert(again.IsOk and again.Value == edited and count() == 1, `completed recovery ran again or lost an edit`)
end

local function retry()
	local save = newSave()
	local before = TableUtil.deepCopy(save)
	local context = newContext(encodeSlots({ [21] = newSlot("unfiltered", "raw fixture text") }))
	local failed = SavePatchUtil.run(save, PIPELINE, context)
	assert(failed.IsErr and string.find(failed.Value, "filtered", 1, true), `unfiltered legacy text was accepted`)
	assert(SpecUtil.getIfEqual(save, before), `a failed filter changed the save or completion ledger`)
	local retried = SavePatchUtil.run(save, PIPELINE, (newContext(encodeSlots({ [21] = newSlot("unfiltered") }))))
	assert(retried.IsOk and #retried.Value.Characters == 3, `a failed recovery wasn't retried`)
	local malformed = SavePatchUtil.run(save, PIPELINE, (newContext("not json")))
	assert(malformed.IsErr and SpecUtil.getIfEqual(save, before), `malformed originals completed a repair`)
	local missing = SavePatchUtil.run(save, PIPELINE, (newContext(nil)))
	assert(
		missing.IsOk and SpecUtil.getIfEqual(missing.Value.Characters, save.Characters),
		`missing originals changed the suits`
	)
	local freshContext, count = newContext("not json", 0)
	local fresh = SavePatchUtil.run(save, PIPELINE, freshContext)
	assert(
		fresh.IsOk and count() == 0 and fresh.Value.AppliedPatches and fresh.Value.AppliedPatches[PATCH_ID],
		`a fresh import was read or repaired again`
	)
end
-- Class
return { Recovery = SpecUtil.newScenario(recovery), Retry = SpecUtil.newScenario(retry) }
