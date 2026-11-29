--!strict
-- Services
local HttpService = game:GetService("HttpService")
-- Packages
-- Modules
local Convert = require("@game/ServerScriptService/Server/Service/LegacyImport/SHL3/Convert")
local DataService = require("@game/ServerScriptService/Server/Service/Data")
local FakeDataStoreUtil = require("@game/ServerScriptService/Server/Util/FakeDataStore")
local LegacyImportService = require("@game/ServerScriptService/Server/Service/LegacyImport")
local LegacyStoreDefinition = require("@game/ServerScriptService/Server/Definition/LegacyStore")
local PowerDefinition = require("@game/ReplicatedStorage/Shared/Definition/Power")
local ProductDefinition = require("@game/ReplicatedStorage/Shared/Definition/Product")
local SpecUtil = require("@game/ServerScriptService/Server/Util/Spec")
local StoreDefinition = require("@game/ServerScriptService/Server/Definition/Store")
-- Types
local AppearanceType = require("@game/ReplicatedStorage/Shared/Type/Character/Identity/Appearance")
local CharacterType = require("@game/ReplicatedStorage/Shared/Type/Character")
local IdentityType = require("@game/ReplicatedStorage/Shared/Type/Character/Identity")
local LegacyImportType = require("@game/ServerScriptService/Server/Type/LegacyImport")
type ReadOnlyStore<V> = StoreDefinition.ReadOnlyStore<V>
type LegacyImportService = LegacyImportService.LegacyImportService
type FakeDataStoreService = FakeDataStoreUtil.FakeDataStoreService
type Character = CharacterType.Character
type Identity = IdentityType.Identity
type Item = AppearanceType.Item
type TextureGroupKey = AppearanceType.TextureGroupKey
type SavePatch = LegacyImportType.SavePatch
type Report = Convert.Report
type Stored = Convert.Stored
-- a slot the way the old place wrote one out, to be bent out of shape
type Record = { any }
-- Constants
-- nobody who's in a play-test, so nothing of theirs gets through the text filter
local USER_ID = 1
local STORES = LegacyStoreDefinition.SHL3
local SKIP = Convert.SKIP
local SHAPE = Convert.SHAPE
-- in the order they're asked
local STORE_NAMES = table.freeze({ "SuitData5", "AssetData1", "Credits1", "Apartments", "Codes" })
-- every color is one of its own, so a piece that came out in the wrong one shows
local EYE_COLOR = "0.1, 0.2, 0.3"
local HAIR_COLOR = "0.4, 0.3, 0.2"
local SKIN_COLOR = "0.9, 0.8, 0.7"
local CAPE_COLOR = "0.2, 0.2, 0.6"
local PRIMARY_COLOR = "1, 0, 0"
local SECONDARY_COLOR = "0, 1, 0"
local BASE_COLOR = "0, 0, 1"
local SHIRT_MAIN_COLOR = "0.6, 0.1, 0.1"
local SHIRT_DETAIL_COLOR = "0.3, 0.3, 0.3"
local PANTS_MAIN_COLOR = "0.2, 0.2, 0.4"
local PANTS_DETAIL_COLOR = "0.1, 0.1, 0.1"
-- what the old place kept of a pattern: the image of its swatch, by the name of an upload or by its id
local SCALES_IMAGE = "rbxgameasset://Images/scales (2)"
local CAMOUFLAGE_IMAGE = "http://www.roblox.com/asset/?id=2144550758"
local LEATHER_IMAGE = "rbxassetid://2162469354"
local GLOW_IMAGE = "http://www.roblox.com/asset/?id=325898493"
-- where the two identities sit in a slot, + the limbs of the hero in it
local SUPER_INDEX = 15
local SECRET_INDEX = 16
local POWERS_INDEX = 17
local LIMB_INDICES = table.freeze({
	["Left Arm"] = 5,
	["Right Arm"] = 6,
	Torso = 7,
	["Right Leg"] = 8,
	["Left Leg"] = 9,
	Head = 10,
	Emblem = 11,
})
local ACCESSORIES_INDEX = 14
-- everything a slot can hold that the old place would never have written there
local JUNK: { any } = {
	5,
	-1,
	1e308,
	true,
	"junk",
	"",
	{},
	{ {} },
	{ "junk", 5 } :: { any },
	{ Key = "junk" },
}
-- Variables
-- References
-- Private Functions
local function startData(): () -> ()
	assert(not DataService.IsInitialized, `the data service is already initialized`)
	return DataService.init()
end

local function startLegacyImport(): () -> ()
	assert(not LegacyImportService.IsInitialized, `the legacy import service is already initialized`)
	return LegacyImportService.init()
end

-- yields. the two services are up on a fake of their own for as long as fn runs + taken down again whatever comes of it
local function run(fn: (legacyImportService: LegacyImportService, fake: FakeDataStoreService) -> ())
	local destroyCallbacks: { () -> () } = {}
	local success, msg = pcall(function()
		table.insert(destroyCallbacks, startData())
		assert(DataService.IsInitialized, `the data service isn't initialized`)
		local fake = FakeDataStoreUtil.new()
		DataService:SetDataStoreService(fake)
		table.insert(destroyCallbacks, startLegacyImport())
		assert(LegacyImportService.IsInitialized, `the legacy import service isn't initialized`)
		fn(LegacyImportService, fake)
	end)
	for index = #destroyCallbacks, 1, -1 do
		destroyCallbacks[index]()
	end
	if not success then
		error(msg, 0)
	end
end

-- writes a value the way the old place left it for the user
local function plant(fake: FakeDataStoreService, store: ReadOnlyStore<unknown>, value: unknown)
	fake:Plant(store.Name, store.GetKey(USER_ID), value)
end

local function newLimb(name: string, suitName: string): Record
	return { name, suitName, "", "", "", PRIMARY_COLOR, SECONDARY_COLOR, BASE_COLOR }
end

-- a slot the way the last build of the old place wrote one: a hero in one suit with a cape + an emblem, a civilian in
-- a shirt + jeans, everything about them something anybody starts out with
local function newRecord(id: number): Record
	local super: Record = {
		"Captain Spec",
		"Regular Cape",
		CAPE_COLOR,
		"",
		newLimb("Left Arm", "Aerial Suit"),
		newLimb("Right Arm", "Aerial Suit"),
		newLimb("Torso", "Aerial Suit"),
		newLimb("Right Leg", "Aerial Suit"),
		newLimb("Left Leg", "Aerial Suit"),
		newLimb("Head", "Aerial Suit"),
		{ "Emblem", "Circle Emblem", "", "", "", PRIMARY_COLOR, SECONDARY_COLOR, "" },
		SKIN_COLOR,
		HAIR_COLOR,
		{},
	}
	local secret: Record = {
		"Sam Spec",
		"",
		"",
		"Jeans",
		PANTS_DETAIL_COLOR,
		PANTS_MAIN_COLOR,
		"",
		"",
		"T-shirt",
		SHIRT_DETAIL_COLOR,
		SHIRT_MAIN_COLOR,
		"",
		"",
		SKIN_COLOR,
		HAIR_COLOR,
	}
	local powers: Record = { { "Flight", "nil", "nil" }, { "Martial Arts", "nil", "nil" } }
	return {
		"Found a ring.",
		id,
		EYE_COLOR,
		"Alert Eyes",
		"",
		HAIR_COLOR,
		"",
		"Action Ponytail",
		1,
		"WasteOfSpace",
		"Normal Smile",
		SKIN_COLOR,
		"",
		0.875,
		super,
		secret,
		powers,
		true,
		true,
	}
end

-- what the store of the slots holds for somebody with those
local function newStored(records: { Record }?, assets: { unknown }?): Stored
	return {
		Characters = if records then HttpService:JSONEncode(records) else nil,
		Assets = if assets then HttpService:JSONEncode(assets) else nil,
		Credits = nil,
		Apartment = nil,
		Codes = nil,
	}
end

-- a patch is only ever one the save takes + is handed over frozen, whatever went into it
local function convert(stored: Stored): (SavePatch, Report)
	local patch, report = Convert.convert(stored)
	local isPatch, msg = LegacyImportType.SHL3SavePatch(patch)
	assert(isPatch, `the patch isn't one of the game: {msg}`)
	assert(table.isfrozen(patch) and table.isfrozen(report), `what came out isn't frozen`)
	return patch, report
end

-- the one character that comes out of one slot
local function convertRecord(record: Record, assets: { unknown }?): (Character, Report)
	local patch, report = convert(newStored({ record }, assets))
	local characters = patch.Characters
	assert(characters and #characters == 1, `{if characters then #characters else 0} characters came out of a slot`)
	return characters[1], report
end

local function getSecret(character: Character): Identity
	local secret = character.Identities.Secret
	assert(secret, `the character has no civilian`)
	return secret
end

local function findItem(identity: Identity, definitionId: string): Item?
	for _, item in identity.Appearance.Items do
		if item.DefinitionId == definitionId then
			return item
		end
	end
	return nil
end

-- whether an identity wears that in those colors, each given the way the old place wrote one out
local function getIfWorn(identity: Identity, definitionId: string, colors: { [TextureGroupKey]: string }): boolean
	local item = findItem(identity, definitionId)
	if not item then
		return false
	end
	for key: TextureGroupKey, color in colors do
		local channels = string.split(color, ", ")
		local group = item.TextureGroups[key]
		local expected = Color3.new(tonumber(channels[1]) or 0, tonumber(channels[2]) or 0, tonumber(channels[3]) or 0)
		if not group or group.Color:ToHex() ~= expected:ToHex() then
			return false
		end
	end
	return true
end

local function getGroup(item: Item?, key: TextureGroupKey): AppearanceType.TextureGroup?
	return if item then item.TextureGroups[key] else nil
end

local function getIfColor(color: Color3, written: string): boolean
	local channels = string.split(written, ", ")
	return color:ToHex()
		== Color3.new(tonumber(channels[1]) or 0, tonumber(channels[2]) or 0, tonumber(channels[3]) or 0):ToHex()
end

local function getCount(tally: Convert.Tally, code: string): number
	return tally[code] or 0
end

local function getPowerIds(character: Character): { string }
	local ids: { string } = {}
	for _, power in character.Powers do
		table.insert(ids, power.Id)
	end
	return ids
end
-- Class
return {
	-- a user the old stores hold nothing of gets an empty patch, their save keeps what it starts out with
	Nothing = SpecUtil.newScenario(function()
		run(function(legacyImportService: LegacyImportService, fake: FakeDataStoreService)
			local patchRes = legacyImportService:Import(USER_ID)
			assert(patchRes.IsOk, `nothing wasn't imported: {tostring(patchRes.Value)}`)
			assert(next(patchRes.Value) == nil, `a patch was made out of nothing`)
			assert(table.isfrozen(patchRes.Value), `the patch isn't frozen`)
			-- every store is asked once, under the bare id the old place kept its values by
			local calls = fake:GetCalls()
			assert(#calls == #STORE_NAMES, `the old stores were called {#calls} times`)
			for index, storeName in STORE_NAMES do
				local call = calls[index]
				assert(
					call.Method == "GetAsync" and call.StoreName == storeName and call.Key == tostring(USER_ID),
					`call {index} wasn't a read of "{storeName}"`
				)
			end
		end)
	end),

	-- a save keeps the version of the pass it had. one that's behind the importer is due, whether it never had a pass
	-- or had an earlier one: that's what lets an importer come late or come back fixed
	Version = SpecUtil.newScenario(function()
		run(function(legacyImportService: LegacyImportService, _fake: FakeDataStoreService)
			local version = legacyImportService.Version
			assert(version >= 1 and version % 1 == 0, `the importer is at version {version}`)
			assert(legacyImportService:GetIfDue(0), `a save that was never imported isn't due`)
			assert(legacyImportService:GetIfDue(version - 1), `a save that had an earlier pass isn't due`)
			assert(not legacyImportService:GetIfDue(version), `a save that had the pass is due it again`)
			assert(not legacyImportService:GetIfDue(version + 1), `a save from a newer server is due an older pass`)
		end)
	end),

	-- everything the five stores hold comes out of one import, + none of them is ever written to
	Stores = SpecUtil.newScenario(function()
		run(function(legacyImportService: LegacyImportService, fake: FakeDataStoreService)
			-- no text: nothing of somebody who isn't here gets through the filter
			local record = newRecord(41)
			record[1] = ""
			record[SUPER_INDEX][1] = ""
			record[SECRET_INDEX][1] = ""
			plant(fake, STORES.Characters, HttpService:JSONEncode({ record }))
			plant(
				fake,
				STORES.Assets,
				HttpService:JSONEncode({
					{ "Mohawk Hair", "Hair" },
					{ "Invisibility", "Effects" },
					{ "Jeans", "Pants" },
				})
			)
			plant(fake, STORES.Credits, 2_350)
			plant(fake, STORES.Apartment, "UpperClass")
			plant(fake, STORES.Codes, { "MAP2.0" })
			local patchRes = legacyImportService:Import(USER_ID)
			assert(patchRes.IsOk, `the stores weren't imported: {tostring(patchRes.Value)}`)
			local patch = patchRes.Value
			assert(LegacyImportType.SHL3SavePatch(patch), `the patch isn't one of the game`)
			assert(table.isfrozen(patch), `the patch isn't frozen`)
			local characters = patch.Characters
			assert(characters and #characters == 1, `the slot didn't come out`)
			assert(patch.ActiveCharacterId == characters[1].Id, `the slot isn't the one that's out`)
			assert(
				SpecUtil.getIfEqual(
					patch.Balances,
					{ Credits = 2_350, Gems = ProductDefinition.STARTING_BALANCES.Gems }
				),
				`the credits came out wrong`
			)
			assert(
				SpecUtil.getIfEqual(patch.SHL3, {
					OwnedItemIds = { "cosmetics_hair_mohawk-hair" },
					OwnedPowerIds = { "special_invisibility" },
					ApartmentTier = 3,
					RedeemedCodeIds = { "map-2-0" },
				}),
				`what only this game keeps came out wrong`
			)
			for index, call in fake:GetCalls() do
				assert(call.Method == "GetAsync", `call {index} was a {call.Method}`)
			end
		end)
	end),

	-- the old place left it to the client to have a name + a backstory filtered, one that can't be filtered here
	-- doesn't make it over the way it was stored
	Unfiltered = SpecUtil.newScenario(function()
		run(function(legacyImportService: LegacyImportService, fake: FakeDataStoreService)
			plant(fake, STORES.Characters, HttpService:JSONEncode({ newRecord(42) }))
			local patchRes = legacyImportService:Import(USER_ID)
			assert(patchRes.IsErr, `the texts of a user who isn't here were imported`)
			assert(string.find(patchRes.Value, "filtered", 1, true), `the import err: {patchRes.Value}`)
		end)
	end),

	-- an error means the old stores couldn't be asked, an import that went on without one would lose what it holds
	-- for good
	Unreachable = SpecUtil.newScenario(function()
		run(function(legacyImportService: LegacyImportService, fake: FakeDataStoreService)
			plant(fake, STORES.Credits, 500)
			for _, store: ReadOnlyStore<unknown> in STORES :: { [string]: ReadOnlyStore<unknown> } do
				fake:FailKey(store.Name, store.GetKey(USER_ID), "Error")
				local patchRes = legacyImportService:Import(USER_ID)
				assert(patchRes.IsErr, `an import went on without "{store.Name}"`)
				fake:FailKey(store.Name, store.GetKey(USER_ID), nil)
			end
			local patchRes = legacyImportService:Import(USER_ID)
			assert(patchRes.IsOk and patchRes.Value.Balances, `the stores stayed out of reach`)
		end)
	end),

	-- a slot as the last build of the old place wrote it: every piece of it comes out where it belongs
	Character = SpecUtil.newScenario(function()
		local character, report = convertRecord(newRecord(1001))
		assert(next(report.Skips) == nil, `something was left out of a plain slot`)
		assert(getCount(report.Shapes, SHAPE.Character) == 1, `the slot wasn't counted`)
		assert(
			character.Id == "legacy_1001" and Convert.getIfConverted(character),
			`the slot came out as {character.Id}`
		)
		assert(CharacterType.Character(character), `the character isn't one`)
		local main, secret = character.Identities.Main, getSecret(character)
		assert(main.Profile.Name == "Captain Spec" and secret.Profile.Name == "Sam Spec", `the names came out wrong`)
		assert(
			main.Profile.Backstory == "Found a ring." and secret.Profile.Backstory == "Found a ring.",
			`the backstory isn't the two identities'`
		)
		assert(
			SpecUtil.getIfEqual(getPowerIds(character), { "transportation_flight", "basic-melee_martial-arts" }),
			`the powers came out wrong`
		)
		for _, identity in { main, secret } do
			assert(getIfColor(identity.Appearance.SkinColor, SKIN_COLOR), `the skin came out wrong`)
			assert(
				SpecUtil.getIfEqual(identity.Appearance.Scale, { Height = 1, Width = 0.875 }),
				`the size came out wrong`
			)
			assert(getIfWorn(identity, "cosmetics_hair_action-ponytail", { Hair = HAIR_COLOR }), `the hair is off`)
			assert(getIfWorn(identity, "cosmetics_eyes_alert", { Primary = EYE_COLOR }), `the eyes are off`)
			assert(getIfWorn(identity, "cosmetics_mouth_normal-smile", {}), `the mouth is off`)
		end
		local suitColors = { Primary = PRIMARY_COLOR, Secondary = SECONDARY_COLOR, Tertiary = BASE_COLOR }
		for _, category in { "torso", "left-arm", "right-arm", "left-leg", "right-leg" } do
			assert(getIfWorn(main, `costume_suit-{category}_aerial-suit`, suitColors), `the {category} is off`)
		end
		assert(findItem(main, "costume_suit-head_aerial-suit"), `the head is bare`)
		assert(
			getIfWorn(main, "costume_emblems_circle-emblem", { Primary = PRIMARY_COLOR, Secondary = SECONDARY_COLOR }),
			`the emblem is off`
		)
		assert(getIfWorn(main, "costume_capes_regular-cape", { Primary = CAPE_COLOR }), `the cape is off`)
		assert(
			getIfWorn(secret, "clothing_shirts_t-shirt", { Primary = SHIRT_MAIN_COLOR }),
			`the shirt isn't in its main color`
		)
		assert(
			getIfWorn(secret, "clothing_pants_jeans", { Primary = PANTS_MAIN_COLOR, Secondary = PANTS_DETAIL_COLOR }),
			`the pants are off`
		)
		-- each identity in its own: no suit on the civilian, no clothes on the hero
		assert(#main.Appearance.Items == 11 and #secret.Appearance.Items == 5, `an identity wears something more`)
	end),

	-- the identities of a slot could each have a skin + a hair color of their own, a beard went by the hair it was
	-- worn with
	OwnColors = SpecUtil.newScenario(function()
		local record = newRecord(1)
		record[5] = "Beard"
		record[SECRET_INDEX][14] = "0.3, 0.2, 0.1"
		record[SECRET_INDEX][15] = "0.9, 0.9, 0.1"
		local character, report = convertRecord(record)
		local main, secret = character.Identities.Main, getSecret(character)
		assert(getCount(report.Shapes, SHAPE.OwnColors) == 1, `colors of their own weren't counted`)
		assert(getIfColor(main.Appearance.SkinColor, SKIN_COLOR), `the hero has another skin`)
		assert(getIfColor(secret.Appearance.SkinColor, "0.3, 0.2, 0.1"), `the civilian has the hero's skin`)
		assert(getIfWorn(main, "cosmetics_hair_action-ponytail", { Hair = HAIR_COLOR }), `the hero's hair is off`)
		assert(getIfWorn(main, "cosmetics_facial-hair_beard", { Hair = HAIR_COLOR }), `the hero's beard is off`)
		assert(
			getIfWorn(secret, "cosmetics_hair_action-ponytail", { Hair = "0.9, 0.9, 0.1" }),
			`the civilian's hair is off`
		)
		assert(
			getIfWorn(secret, "cosmetics_facial-hair_beard", { Hair = "0.9, 0.9, 0.1" }),
			`the civilian's beard is off`
		)
		-- somebody bald has their beard in the hair color all the same
		record[8] = ""
		character = convertRecord(record)
		assert(
			getIfWorn(character.Identities.Main, "cosmetics_facial-hair_beard", { Hair = HAIR_COLOR }),
			`a beard without hair is off`
		)
	end),

	-- a build before the last kept one skin + one hair color for the whole slot + no extras: its records are two
	-- values short, + so are the identities in them
	EarlierRecord = SpecUtil.newScenario(function()
		local record = newRecord(7)
		record[12] = "0.5, 0.4, 0.3"
		record[6] = "0.1, 0.1, 0.1"
		for _ = 1, 3 do
			table.remove(record[SUPER_INDEX])
		end
		for _ = 1, 2 do
			table.remove(record[SECRET_INDEX])
		end
		for _ = 1, 2 do
			table.remove(record)
		end
		local character, report = convertRecord(record)
		assert(next(report.Skips) == nil, `something was left out of an earlier record`)
		assert(getCount(report.Shapes, SHAPE.RecordEarlier) == 1, `the earlier record wasn't counted`)
		for _, identity in { character.Identities.Main, getSecret(character) } do
			assert(getIfColor(identity.Appearance.SkinColor, "0.5, 0.4, 0.3"), `the skin of the slot wasn't used`)
			assert(
				getIfWorn(identity, "cosmetics_hair_action-ponytail", { Hair = "0.1, 0.1, 0.1" }),
				`the hair color of the slot wasn't used`
			)
		end
	end),

	-- a limb of the hero wears the piece of whichever suit its record names, each limb another one's if it likes. one
	-- that names none is in what's under a suit, in the base color: only a head goes bare
	Limbs = SpecUtil.newScenario(function()
		local record = newRecord(2)
		record[SUPER_INDEX][LIMB_INDICES.Torso][2] = "Agility Suit"
		record[SUPER_INDEX][LIMB_INDICES["Left Leg"]][2] = ""
		record[SUPER_INDEX][LIMB_INDICES.Head][2] = ""
		record[SUPER_INDEX][LIMB_INDICES["Right Arm"]][2] = "Suit Of Nothing"
		record[SUPER_INDEX][LIMB_INDICES["Left Arm"]][2] = 5
		local character, report = convertRecord(record)
		local main = character.Identities.Main
		assert(findItem(main, "costume_suit-torso_agility-suit"), `the torso isn't of the other suit`)
		assert(findItem(main, "costume_suit-right-leg_aerial-suit"), `the right leg lost its piece`)
		assert(
			getIfWorn(main, "costume_suit-left-leg_bodysuit", { Tertiary = BASE_COLOR }),
			`a leg without a piece isn't in the base color`
		)
		assert(findItem(main, "costume_suit-right-arm_bodysuit"), `an arm in a suit nobody has was left bare`)
		assert(findItem(main, "costume_suit-left-arm_bodysuit"), `an arm in a number was left bare`)
		assert(not findItem(main, "costume_suit-head_aerial-suit"), `the head kept its piece`)
		assert(getCount(report.Shapes, SHAPE.LimbBare) == 4, `the limbs without a piece weren't counted`)
		assert(getCount(report.Skips, SKIP.ItemName) == 1, `a suit nobody has wasn't counted`)
		assert(getCount(report.Skips, SKIP.ItemNotText) == 1, `a suit that's a number wasn't counted`)
		-- a limb goes by its name, wherever its record sits behind the cape
		local shuffled = newRecord(3)
		local super = shuffled[SUPER_INDEX]
		super[LIMB_INDICES.Torso], super[LIMB_INDICES.Head] = super[LIMB_INDICES.Head], super[LIMB_INDICES.Torso]
		super[LIMB_INDICES.Head][2] = "Agility Suit"
		character, report = convertRecord(shuffled)
		assert(next(report.Skips) == nil, `limbs in another order left something out`)
		assert(
			findItem(character.Identities.Main, "costume_suit-torso_agility-suit"),
			`the torso was read by where it sat`
		)
		-- a hero whose limbs are gone altogether still comes over, in nothing but what's under a suit
		local limbless = newRecord(4)
		for _, index in LIMB_INDICES do
			limbless[SUPER_INDEX][index] = "junk"
		end
		character = convertRecord(limbless)
		assert(findItem(character.Identities.Main, "costume_suit-torso_bodysuit"), `a hero without limbs has no torso`)
	end),

	-- a pattern is kept as the image of its swatch, by the name of an upload or by its id. one image is the glow, which
	-- is a material + no pattern
	Patterns = SpecUtil.newScenario(function()
		local record = newRecord(5)
		local torso = record[SUPER_INDEX][LIMB_INDICES.Torso]
		torso[3], torso[4], torso[5] = SCALES_IMAGE, GLOW_IMAGE, CAMOUFLAGE_IMAGE
		record[SUPER_INDEX][4] = LEATHER_IMAGE
		record[SECRET_INDEX][8] = "Plastic"
		record[SECRET_INDEX][12] = "rbxgameasset://Images/nothing"
		record[SECRET_INDEX][7] = 5
		local character, report = convertRecord(record)
		local main, secret = character.Identities.Main, getSecret(character)
		local torsoItem = findItem(main, "costume_suit-torso_aerial-suit")
		local primary = getGroup(torsoItem, "Primary")
		local secondary = getGroup(torsoItem, "Secondary")
		local tertiary = getGroup(torsoItem, "Tertiary")
		assert(
			primary and primary.Pattern == "scales" and primary.Material == Enum.Material.SmoothPlastic,
			`a pattern that went by a name is off`
		)
		assert(secondary and secondary.Pattern == nil and secondary.Material == Enum.Material.Neon, `the glow is off`)
		assert(tertiary and tertiary.Pattern == "camouflage", `a pattern that went by an id is off`)
		local capeGroup = getGroup(findItem(main, "costume_capes_regular-cape"), "Primary")
		assert(
			capeGroup and capeGroup.Pattern == "leather",
			`a pattern that went by the other spelling of an id is off`
		)
		for _, definitionId in { "clothing_shirts_t-shirt", "clothing_pants_jeans" } do
			local item = findItem(secret, definitionId)
			assert(item, `"{definitionId}" isn't worn`)
			for _, group in item.TextureGroups do
				assert(
					group and group.Pattern == nil and group.Material == Enum.Material.SmoothPlastic,
					`"{definitionId}" isn't plain`
				)
			end
		end
		assert(getCount(report.Shapes, SHAPE.Pattern) == 3, `the patterns weren't counted`)
		assert(getCount(report.Shapes, SHAPE.Glow) == 1, `the glow wasn't counted`)
		-- an image no swatch had on the shirt, a number on the pants
		assert(getCount(report.Skips, SKIP.Pattern) == 2, `the patterns nobody could pick weren't counted`)
		-- hair, skin + what's under an emblem had a field for one + never a pattern: there's nowhere to draw it
		local patterned = newRecord(6)
		patterned[7] = SCALES_IMAGE
		patterned[13] = GLOW_IMAGE
		patterned[SUPER_INDEX][LIMB_INDICES.Emblem][5] = SCALES_IMAGE
		character, report = convertRecord(patterned)
		assert(getCount(report.Skips, SKIP.PatternNoPlace) == 3, `the patterns with no place weren't counted`)
		for _, item in character.Identities.Main.Appearance.Items do
			for _, group in item.TextureGroups do
				assert(group and group.Pattern == nil, `a pattern with no place was drawn on "{item.DefinitionId}"`)
			end
		end
	end),

	-- a color is three numbers between 0 + 1. one that runs past either end is held to it, one that can't be read is
	-- the grey the old place had for a color it never got
	Colors = SpecUtil.newScenario(function()
		local record = newRecord(8)
		record[3] = "2, -1, 0.5"
		record[SUPER_INDEX][3] = "red"
		record[SECRET_INDEX][11] = 5
		record[SECRET_INDEX][6] = ""
		record[SUPER_INDEX][LIMB_INDICES.Torso][6] = "1, 0"
		local character, report = convertRecord(record)
		local main, secret = character.Identities.Main, getSecret(character)
		local grey = "0.627451, 0.627451, 0.627451"
		assert(
			getIfWorn(main, "cosmetics_eyes_alert", { Primary = "1, 0, 0.5" }),
			`a color out of range wasn't held to it`
		)
		assert(getIfWorn(main, "costume_capes_regular-cape", { Primary = grey }), `a color that's a word isn't grey`)
		assert(getIfWorn(secret, "clothing_shirts_t-shirt", { Primary = grey }), `a color that's a number isn't grey`)
		assert(getIfWorn(secret, "clothing_pants_jeans", { Primary = grey }), `a color that was never set isn't grey`)
		assert(
			getIfWorn(main, "costume_suit-torso_aerial-suit", { Primary = grey }),
			`two thirds of a color aren't grey`
		)
		-- the eyes are the two identities', they're only counted the once
		assert(getCount(report.Skips, SKIP.ColorOutOfRange) == 1, `the color out of range wasn't counted`)
		assert(getCount(report.Skips, SKIP.Color) == 3, `the colors that can't be read weren't counted`)
		-- a skin that can't be read is the one the slot had before the identities each got theirs, then the grey
		local skinless = newRecord(9)
		skinless[SUPER_INDEX][12] = "junk"
		skinless[SECRET_INDEX][14] = "junk"
		skinless[12] = "0.2, 0.4, 0.6"
		character = convertRecord(skinless)
		assert(
			getIfColor(character.Identities.Main.Appearance.SkinColor, "0.2, 0.4, 0.6"),
			`the skin of the slot wasn't used`
		)
		skinless[12] = "junk"
		character = convertRecord(skinless)
		assert(getIfColor(character.Identities.Main.Appearance.SkinColor, grey), `a skin nobody can read isn't grey`)
	end),

	-- an extra is worn once, in its own two colors: the old place let the same one be put on over + over
	Extras = SpecUtil.newScenario(function()
		local record = newRecord(10)
		record[SUPER_INDEX][ACCESSORIES_INDEX] = {
			{ "Gloves", SCALES_IMAGE, "", "0.5, 0.5, 0", "0, 0.5, 0.5" },
			{ "Gloves", "", "", "1, 1, 1", "1, 1, 1" },
			{ "Halo", "", "", "1, 1, 1", "1, 1, 1" },
			"junk",
		} :: Record
		local character, report = convertRecord(record)
		local main = character.Identities.Main
		assert(
			getIfWorn(main, "costume_accessories_gloves", { Primary = "0.5, 0.5, 0" }),
			`the first gloves aren't worn`
		)
		local glovesGroup = getGroup(findItem(main, "costume_accessories_gloves"), "Primary")
		assert(glovesGroup and glovesGroup.Pattern == "scales", `the gloves lost their pattern`)
		assert(getCount(report.Skips, SKIP.AccessoryTwice) == 1, `the second pair wasn't counted`)
		assert(getCount(report.Skips, SKIP.ItemName) == 1, `an extra nobody has wasn't counted`)
		assert(#main.Appearance.Items == 12, `the hero wears {#main.Appearance.Items} things`)
		record[SUPER_INDEX][ACCESSORIES_INDEX] = "junk"
		character, report = convertRecord(record)
		assert(getCount(report.Skips, SKIP.AccessoriesNotList) == 1, `extras that are no list weren't counted`)
		assert(#character.Identities.Main.Appearance.Items == 11, `extras that are no list were worn`)
	end),

	-- what's worn is what its field names on its own shelf, nothing else: a name of another shelf, a name nobody has
	-- + anything that's no name leave the place bare + the rest of the slot alone
	Names = SpecUtil.newScenario(function()
		local record = newRecord(11)
		record[8] = "Fedora"
		record[4] = 5
		record[11] = "Happy Mouth"
		record[SECRET_INDEX][2] = "Nerd Glasses"
		record[SECRET_INDEX][3] = "Fedora"
		record[SECRET_INDEX][9] = "Suspenders"
		local character, report = convertRecord(record)
		local main, secret = character.Identities.Main, getSecret(character)
		assert(
			findItem(secret, "clothing_glasses_nerd-glasses") and findItem(secret, "clothing_hats_fedora"),
			`the civilian lost the glasses or the hat`
		)
		assert(not findItem(main, "clothing_hats_fedora"), `the hero wears the civilian's hat`)
		assert(not findItem(secret, "clothing_shirts_t-shirt"), `a shirt nobody has became another one`)
		assert(findItem(secret, "clothing_pants_jeans"), `the pants went with the shirt`)
		assert(#main.Appearance.Items == 8 and #secret.Appearance.Items == 3, `a name that's off was worn as something`)
		-- a hat for hair, a mouth nobody has, a shirt nobody has
		assert(getCount(report.Skips, SKIP.ItemName) == 3, `the names nobody has weren't counted`)
		assert(getCount(report.Skips, SKIP.ItemNotText) == 1, `the name that's a number wasn't counted`)
	end),

	-- what had to be bought only comes over on somebody who had it: the old place stored whatever a client handed it,
	-- whatever that had on
	Unowned = SpecUtil.newScenario(function()
		local record = newRecord(12)
		record[8] = "Mohawk Hair"
		record[SUPER_INDEX][2] = "Wings"
		record[SUPER_INDEX][LIMB_INDICES.Torso][2] = "Cosmic Suit"
		record[SUPER_INDEX][ACCESSORIES_INDEX] = { { "Shoulder Pads", "", "", "1, 1, 1", "1, 1, 1" } }
		table.insert(record[POWERS_INDEX], { "Invisibility", "nil", "nil" })
		local character, report = convertRecord(record)
		local main = character.Identities.Main
		assert(not findItem(main, "cosmetics_hair_mohawk-hair"), `hair that was never bought is worn`)
		assert(not findItem(main, "costume_capes_wings"), `a cape that was never bought is worn`)
		assert(not findItem(main, "costume_accessories_shoulder-pads"), `an extra that was never bought is worn`)
		assert(not findItem(main, "costume_suit-torso_cosmic-suit"), `a suit that was never bought is worn`)
		assert(findItem(main, "costume_suit-torso_bodysuit"), `the torso of a suit that was never bought is bare`)
		assert(not table.find(getPowerIds(character), "special_invisibility"), `a power that was never bought is held`)
		assert(getCount(report.Skips, SKIP.ItemUnowned) == 4, `what was never bought wasn't counted`)
		assert(getCount(report.Skips, SKIP.PowerUnowned) == 1, `the power that was never bought wasn't counted`)
		-- the same slot of somebody who bought every one of them
		character, report = convertRecord(record, {
			{ "Mohawk Hair", "Hair" },
			{ "Wings", "Capes" },
			{ "Cosmic Suit", "Suits" },
			{ "Shoulder Pads", "Accessories" },
			{ "Invisibility", "Effects" },
		})
		main = character.Identities.Main
		assert(next(report.Skips) == nil, `something somebody bought was left out`)
		assert(
			findItem(main, "cosmetics_hair_mohawk-hair")
				and findItem(getSecret(character), "cosmetics_hair_mohawk-hair")
				and findItem(main, "costume_capes_wings")
				and findItem(main, "costume_accessories_shoulder-pads")
				and findItem(main, "costume_suit-torso_cosmic-suit"),
			`something somebody bought isn't worn`
		)
		assert(table.find(getPowerIds(character), "special_invisibility"), `a power somebody bought isn't held`)
	end),

	-- a hero holds each power once + no more of them than the pass for them allows, a slot of the old place could
	-- hold any number
	Powers = SpecUtil.newScenario(function()
		local record = newRecord(13)
		record[POWERS_INDEX] = {
			{ "Flight", "nil", "nil" },
			{ "Flight", "nil", "nil" },
			{ "Camoflauge", "nil", "nil" },
			{ 5, "nil", "nil" } :: Record,
			{},
			"junk",
			{ "Bow", "nil", "nil" },
			{ "Claws", "nil", "nil" },
			{ "Katanas", "nil", "nil" },
			{ "Minigun", "nil", "nil" },
			{ "Laser Ray", "nil", "nil" },
			{ "Super Speed", "nil", "nil" },
			{ "Super Jump", "nil", "nil" },
		} :: Record
		local character, report = convertRecord(record)
		assert(
			SpecUtil.getIfEqual(getPowerIds(character), {
				"transportation_flight",
				"ranged_hitscan-bow",
				"basic-melee_claws",
				"basic-melee_dual-katana",
				"ranged_minigun",
				"ranged_laser-ray",
			}),
			`the powers came out wrong`
		)
		assert(#character.Powers == PowerDefinition.PASS_LIMIT, `a hero holds {#character.Powers} powers`)
		assert(getCount(report.Skips, SKIP.PowerTwice) == 1, `the power that's held twice wasn't counted`)
		assert(getCount(report.Skips, SKIP.PowerName) == 1, `the power nobody has wasn't counted`)
		assert(getCount(report.Skips, SKIP.PowerNotText) == 1, `the power that's a number wasn't counted`)
		assert(getCount(report.Skips, SKIP.PowerPastLimit) == 2, `the powers past the limit weren't counted`)
		record[POWERS_INDEX] = "junk"
		character, report = convertRecord(record)
		assert(#character.Powers == 0, `powers came out of something that's no list`)
		assert(getCount(report.Skips, SKIP.PowersNotList) == 1, `powers that are no list weren't counted`)
	end),

	-- a size is one of the five heights at one of the five builds, any other is the size a body starts at
	Sizes = SpecUtil.newScenario(function()
		local record = newRecord(14)
		record[9], record[14] = 1.4, 1.4 * 0.7
		local character, report = convertRecord(record)
		local scale = character.Identities.Main.Appearance.Scale
		assert(
			scale and scale.Height == 1.4 and math.abs(scale.Width - 0.98) < 1e-6,
			`a size the game offers was changed`
		)
		assert(SpecUtil.getIfEqual(getSecret(character).Appearance.Scale, scale), `the civilian is another size`)
		assert(next(report.Skips) == nil, `a size the game offers was counted`)
		local sizes: { Record } = { { 3, 3 }, { 1, 2 }, { "tall", 1 } :: Record, { 0, 0 }, { 1, "broad" } :: Record }
		for _, size in sizes do
			record[9], record[14] = size[1], size[2]
			character, report = convertRecord(record)
			assert(
				SpecUtil.getIfEqual(character.Identities.Main.Appearance.Scale, { Height = 1, Width = 0.875 }),
				`a size of {tostring(size[1])} x {tostring(size[2])} was kept`
			)
			assert(getCount(report.Skips, SKIP.Size) == 1, `a size nobody could pick wasn't counted`)
		end
	end),

	-- a name is cut where the game cuts one. a backstory the old place dealt runs longer than any it let be typed:
	-- it ends with its last whole word, the way one that's dealt here does
	Texts = SpecUtil.newScenario(function()
		local record = newRecord(15)
		record[SUPER_INDEX][1] = string.rep("A", 25)
		record[SECRET_INDEX][1] = 5
		record[1] = string.rep("word ", 40)
		local character, report = convertRecord(record)
		local main, secret = character.Identities.Main, getSecret(character)
		assert(main.Profile.Name == string.rep("A", 20), `a long name came out as "{main.Profile.Name}"`)
		assert(secret.Profile.Name == "", `a name that's a number came out as "{secret.Profile.Name}"`)
		assert(
			main.Profile.Backstory == string.rep("word ", 27) .. "word",
			`a long backstory came out {#main.Profile.Backstory} long`
		)
		assert(secret.Profile.Backstory == main.Profile.Backstory, `the civilian has another backstory`)
		assert(getCount(report.Skips, SKIP.NameCut) == 1, `the name that was cut wasn't counted`)
		assert(getCount(report.Skips, SKIP.BackstoryCut) == 1, `the backstory that was cut wasn't counted`)
		assert(getCount(report.Skips, SKIP.TextNotText) == 1, `the name that's a number wasn't counted`)
		-- letters that take more than a byte are counted as the letters they are, + never cut in half
		record[SUPER_INDEX][1] = string.rep("\u{E9}", 21)
		character = convertRecord(record)
		assert(character.Identities.Main.Profile.Name == string.rep("\u{E9}", 20), `a name was cut inside a letter`)
		-- bytes that are no text at all can't be put as json, so the list is handed over the way a store would
		-- hold one that was never put as json either
		record[SECRET_INDEX][1] = "\255\254"
		local patch, unreadableReport =
			convert({ Characters = { record }, Assets = nil, Credits = nil, Apartment = nil, Codes = nil })
		local characters = patch.Characters
		assert(characters and getSecret(characters[1]).Profile.Name == "", `a name that's no text was kept`)
		assert(getCount(unreadableReport.Skips, SKIP.TextNotText) == 1, `the name that's no text wasn't counted`)
	end),

	-- every slot that can be read comes over, in the order they were kept + up to as many as the pass unlocks. one
	-- that can't is passed over, the others stay
	Slots = SpecUtil.newScenario(function()
		local records: { Record } = {}
		for index = 1, Convert.MAX_SLOT_COUNT + 2 do
			table.insert(records, newRecord(100 + index))
		end
		local patch, report = convert(newStored(records))
		local characters = patch.Characters
		assert(characters and #characters == Convert.MAX_SLOT_COUNT, `more slots came out than the pass unlocks`)
		assert(characters[1].Id == "legacy_101" and patch.ActiveCharacterId == "legacy_101", `the first slot isn't out`)
		assert(getCount(report.Skips, SKIP.SlotPastLast) == 2, `the slots past the last weren't counted`)

		local broken = newRecord(3)
		broken[SUPER_INDEX] = "junk"
		local unnumbered = newRecord(4)
		unnumbered[2] = "four"
		patch, report =
			convert(newStored({ newRecord(1), "junk" :: any, broken, newRecord(1), unnumbered, newRecord(2) }))
		characters = patch.Characters
		assert(characters and #characters == 3, `the slots that can be read didn't all come out`)
		assert(
			characters[1].Id == "legacy_1" and characters[2].Id == "legacy_slot-5" and characters[3].Id == "legacy_2",
			`the slots came out in another order`
		)
		assert(getCount(report.Skips, SKIP.SlotNotList) == 1, `the slot that's no list wasn't counted`)
		assert(getCount(report.Skips, SKIP.SlotNoIdentity) == 1, `the slot without a hero wasn't counted`)
		assert(getCount(report.Skips, SKIP.SlotIdRepeated) == 1, `the slot with the id of another wasn't counted`)
		assert(getCount(report.Shapes, SHAPE.IdMadeUp) == 1, `the slot without a number wasn't counted`)
		assert(getCount(report.Shapes, SHAPE.Character) == 3, `the slots that came out weren't counted`)

		-- somebody who never kept a slot keeps what a new player is dealt
		patch, report = convert(newStored({}))
		assert(patch.Characters == nil and patch.ActiveCharacterId == nil, `characters came out of no slots`)
		assert(
			getCount(report.Shapes, SHAPE.NoCharacters) == 1 and next(report.Skips) == nil,
			`no slots weren't counted`
		)
		local values: { unknown } = { "not json", HttpService:JSONEncode("a text"), HttpService:JSONEncode(5), 5, true }
		for _, value in values do
			patch, report = convert({ Characters = value, Assets = nil, Credits = 20, Apartment = nil, Codes = nil })
			assert(patch.Characters == nil, `characters came out of {tostring(value)}`)
			assert(getCount(report.Skips, SKIP.CharactersNotList) == 1, `{tostring(value)} wasn't counted`)
			assert(patch.Balances and patch.Balances.Credits == 20, `{tostring(value)} cost the credits`)
		end
	end),

	-- the list of everything somebody had names what was bought beside what anybody has. what the game holds back
	-- comes out by its ids, a suit as its six pieces. only the name is gone by: some were filed on the wrong shelf
	Owned = SpecUtil.newScenario(function()
		local patch, report = convert(newStored(
			nil,
			{
				{ "Jeans", "Pants" },
				{ "Camouflage", "Textures" },
				{ "Flight", "Effects" },
				{ "Suspenders", "Shirts" },
				{ "Gloves", "Capes" },
				{ "Cosmic Suit", "Hair" },
				{ "Mohawk Hair", "Hair" },
				{ "Mohawk Hair", "Hair" },
				{ "Bo Staff", "Attacks" },
				{ "Bo Staff", "Attacks" },
				{ "Golden Crown", "Hats" },
				{ 5, "Hats" } :: Record,
				"junk",
			} :: Record
		))
		local section = patch.SHL3
		assert(section and section.OwnedItemIds and section.OwnedPowerIds, `nothing that was bought came out`)
		assert(
			SpecUtil.getIfEqual(section.OwnedItemIds, {
				"costume_suit-head_cosmic-suit",
				"costume_suit-torso_cosmic-suit",
				"costume_suit-left-arm_cosmic-suit",
				"costume_suit-right-arm_cosmic-suit",
				"costume_suit-left-leg_cosmic-suit",
				"costume_suit-right-leg_cosmic-suit",
				"cosmetics_hair_mohawk-hair",
			}),
			`the items that were bought came out wrong`
		)
		assert(SpecUtil.getIfEqual(section.OwnedPowerIds, { "basic-melee_bo-staff" }), `the powers came out wrong`)
		assert(getCount(report.Shapes, SHAPE.AssetBought) == 3, `what was bought wasn't counted`)
		assert(getCount(report.Shapes, SHAPE.AssetFree) == 5, `what anybody has wasn't counted`)
		assert(getCount(report.Shapes, SHAPE.AssetTwice) == 2, `what's listed twice wasn't counted`)
		assert(getCount(report.Skips, SKIP.AssetName) == 1, `the name nobody has wasn't counted`)
		assert(getCount(report.Skips, SKIP.AssetNotPair) == 2, `what's no pair wasn't counted`)

		-- somebody who only ever had what anybody has bought nothing
		patch, report = convert(newStored(nil, { { "Jeans", "Pants" } }))
		assert(next(patch) == nil and next(report.Skips) == nil, `a patch was made out of what anybody has`)
		local values: { unknown } = { "not json", HttpService:JSONEncode("a text"), 5 }
		for _, value in values do
			patch, report = convert({ Characters = nil, Assets = value, Credits = nil, Apartment = nil, Codes = nil })
			assert(next(patch) == nil, `a patch was made out of {tostring(value)}`)
			assert(getCount(report.Skips, SKIP.AssetsNotList) == 1, `{tostring(value)} wasn't counted`)
		end
	end),

	-- a balance is a whole number that's never under 0, the old place saw to neither
	Balances = SpecUtil.newScenario(function()
		local function convertCredits(credits: unknown): (SavePatch, Report)
			return convert({ Characters = nil, Assets = nil, Credits = credits, Apartment = nil, Codes = nil })
		end
		local gems = ProductDefinition.STARTING_BALANCES.Gems
		local patch, report = convertCredits(1_250.7)
		assert(SpecUtil.getIfEqual(patch.Balances, { Credits = 1_250, Gems = gems }), `the credits came out wrong`)
		assert(
			getCount(report.Shapes, SHAPE.CreditsWhole) == 1 and next(report.Skips) == nil,
			`credits were counted wrong`
		)
		patch = convertCredits(0)
		assert(SpecUtil.getIfEqual(patch.Balances, { Credits = 0, Gems = gems }), `no credits came out wrong`)
		patch, report = convertCredits(-40)
		assert(SpecUtil.getIfEqual(patch.Balances, { Credits = 0, Gems = gems }), `a debt came out wrong`)
		assert(getCount(report.Skips, SKIP.CreditsCapped) == 1, `a debt wasn't counted`)
		for _, credits in { 2 ^ 60, math.huge } do
			patch, report = convertCredits(credits)
			assert(SpecUtil.getIfEqual(patch.Balances, { Credits = 2 ^ 53, Gems = gems }), `{credits} came out wrong`)
			assert(getCount(report.Skips, SKIP.CreditsCapped) == 1, `{credits} wasn't counted`)
		end
		local values: { unknown } = { "rich", true, {}, 0 / 0 }
		for _, credits in values do
			patch, report = convertCredits(credits)
			assert(next(patch) == nil, `a balance came out of {tostring(credits)}`)
			assert(getCount(report.Skips, SKIP.Credits) == 1, `{tostring(credits)} wasn't counted`)
		end
	end),

	-- a flat comes over as its tier, by the name the old place kept of it. it kept an empty one for nobody's
	Apartment = SpecUtil.newScenario(function()
		local function convertApartment(apartment: unknown): (SavePatch, Report)
			return convert({ Characters = nil, Assets = nil, Credits = nil, Apartment = apartment, Codes = nil })
		end
		for tier, name in { "LowClass", "MiddleClass", "UpperClass", "LuxuryClass" } do
			local patch, report = convertApartment(name)
			assert(SpecUtil.getIfEqual(patch.SHL3, { ApartmentTier = tier }), `"{name}" isn't tier {tier}`)
			assert(
				getCount(report.Shapes, SHAPE.Apartment) == 1 and next(report.Skips) == nil,
				`"{name}" was counted wrong`
			)
		end
		local patch, report = convertApartment("")
		assert(next(patch) == nil and next(report.Skips) == nil, `a flat came out of nobody's`)
		assert(getCount(report.Shapes, SHAPE.NoApartment) == 1, `nobody's flat wasn't counted`)
		local values: { unknown } = { "Penthouse", "lowclass", 2, true, {} }
		for _, apartment in values do
			patch, report = convertApartment(apartment)
			assert(next(patch) == nil, `a flat came out of {tostring(apartment)}`)
			assert(getCount(report.Skips, SKIP.Apartment) == 1, `{tostring(apartment)} wasn't counted`)
		end
	end),

	-- a code that was paid out stays paid out, by the word the old place kept of it. it only ever took the exact word
	Codes = SpecUtil.newScenario(function()
		local function convertCodes(codes: unknown): (SavePatch, Report)
			return convert({ Characters = nil, Assets = nil, Credits = nil, Apartment = nil, Codes = codes })
		end
		local codes: { unknown } = { "MAP2.0", "MAP2.0", "map2.0", "FREE", 5 }
		local patch, report = convertCodes(codes)
		assert(SpecUtil.getIfEqual(patch.SHL3, { RedeemedCodeIds = { "map-2-0" } }), `the codes came out wrong`)
		assert(getCount(report.Shapes, SHAPE.Code) == 1, `the code wasn't counted`)
		assert(getCount(report.Skips, SKIP.Code) == 3, `the words that are no code weren't counted`)
		patch, report = convertCodes({})
		assert(next(patch) == nil and next(report.Skips) == nil, `a patch was made out of no codes`)
		local values: { unknown } = { "MAP2.0", 5, true }
		for _, value in values do
			patch, report = convertCodes(value)
			assert(next(patch) == nil, `codes came out of {tostring(value)}`)
			assert(getCount(report.Skips, SKIP.CodesNotList) == 1, `{tostring(value)} wasn't counted`)
		end
	end),

	-- whatever sits wherever in a slot, a list or a store: nothing throws, the patch is one the save takes + whatever
	-- else the player had still comes over
	Anything = SpecUtil.newScenario(function()
		local function check(record: Record, where: string)
			local patch, report = convert({
				Characters = HttpService:JSONEncode({ newRecord(1), record, newRecord(2) }),
				Assets = HttpService:JSONEncode({ { "Mohawk Hair", "Hair" } }),
				Credits = 300,
				Apartment = "LowClass",
				Codes = { "MAP2.0" },
			})
			local characters = patch.Characters
			assert(characters and #characters >= 2, `junk at {where} cost the slots beside it`)
			assert(patch.Balances and patch.SHL3 and patch.SHL3.ApartmentTier == 1, `junk at {where} cost the rest`)
			for code in report.Skips do
				assert(not string.find(code, "threw", 1, true), `junk at {where} threw ({code})`)
			end
			assert(
				getCount(report.Skips, SKIP.SlotInvalid) == 0,
				`junk at {where} made a character the game turns down`
			)
		end
		for _, junk in JUNK do
			for index = 1, 19 do
				local record = newRecord(3)
				record[index] = junk
				check(record, `{index}`)
			end
			for index = 1, 14 do
				local record = newRecord(3)
				record[SUPER_INDEX][index] = junk
				check(record, `the hero's {index}`)
			end
			for index = 1, 15 do
				local record = newRecord(3)
				record[SECRET_INDEX][index] = junk
				check(record, `the civilian's {index}`)
			end
			for index = 1, 8 do
				local record = newRecord(3)
				record[SUPER_INDEX][LIMB_INDICES.Torso][index] = junk
				record[SUPER_INDEX][LIMB_INDICES.Emblem][index] = junk
				check(record, `a limb's {index}`)
			end
			for index = 1, 5 do
				local record = newRecord(3)
				record[SUPER_INDEX][ACCESSORIES_INDEX] = { { "Gloves", "", "", "1, 1, 1", "1, 1, 1" } }
				record[SUPER_INDEX][ACCESSORIES_INDEX][1][index] = junk
				check(record, `an extra's {index}`)
			end
			-- every store at once
			local patch, report =
				convert({ Characters = junk, Assets = junk, Credits = junk, Apartment = junk, Codes = junk })
			for code in report.Skips do
				assert(not string.find(code, "threw", 1, true), `junk in every store threw ({code})`)
			end
			assert(patch.Characters == nil and patch.SHL3 == nil, `something came out of junk`)
		end
	end),
}
