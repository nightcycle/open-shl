--!strict
-- Services
local HttpService = game:GetService("HttpService")
-- Packages
-- Modules
local CharacterEditorDefinition = require("@game/ReplicatedStorage/Shared/Definition/CharacterEditor")
local Convert = require("@game/ServerScriptService/Server/Service/LegacyImport/SHL1/Convert")
local DataService = require("@game/ServerScriptService/Server/Service/Data")
local FakeDataStoreUtil = require("@game/ServerScriptService/Server/Util/FakeDataStore")
local LegacyImportService = require("@game/ServerScriptService/Server/Service/LegacyImport")
local LegacyStoreDefinition = require("@game/ServerScriptService/Server/Definition/LegacyStore")
local PseudoEnum = require("@game/ReplicatedStorage/Generated/PseudoEnum")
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
type TextureGroup = AppearanceType.TextureGroup
type TextureGroupKey = AppearanceType.TextureGroupKey
type SavePatch = LegacyImportType.SavePatch
type Report = Convert.Report
-- Constants
-- nobody who's in a play-test, so nothing of theirs gets through the text filter
local USER_ID = 1
local STORES = LegacyStoreDefinition.SHL1
-- in the order they're asked
local STORE_NAMES = table.freeze({ STORES.Characters.Name, STORES.Currency.Name, STORES.Group.Name })
local SKIP = Convert.SKIP
local SHAPE = Convert.SHAPE
-- stands for the null a list has in its json
local NULL = table.freeze({})
-- the part of the body each piece of the old place was welded to, which its record names as well
local WELDS: { [string]: string } = table.freeze({
	Arm1 = "Left Arm",
	Arm2 = "Right Arm",
	Leg1 = "Left Leg",
	Leg2 = "Right Leg",
	Chest = "Torso",
	Cape = "Torso",
	Emblem = "EmblemAnchor",
	Hair = "Head",
	Hat = "Head",
	Jetpack = "Torso",
})
-- what the fixtures below are made of, by what the catalogue of the game has for each
local ITEM_IDS = table.freeze({
	CyborgTorso = "costume_suit-torso_cyborg",
	CyborgLeftArm = "costume_suit-left-arm_cyborg",
	HumanLeftArm = "costume_suit-left-arm_human",
	Hat3 = "costume_hats_hat-3",
	Hat5 = "costume_hats_hat-5",
	Cape1 = "costume_capes_cape-1",
	Jetpack = "costume_extras_jetpack",
	Hair3 = "cosmetics_hair_mohawk-hair",
	Hair2 = "cosmetics_hair_swoosh-hair",
	Head2 = "cosmetics_face_head-2",
	Head4 = "cosmetics_face_head-4",
})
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

-- a list as the json the old place stored it as, with a null wherever the list holds the stand-in for one
-- a list of anything: a record of the old place held texts, flags + lists side by side
local function list(...: unknown): { unknown }
	return { ... }
end

local function encode(value: unknown): string
	if value == NULL then
		return "null"
	end
	if type(value) ~= "table" then
		return HttpService:JSONEncode(value)
	end
	local texts: { string } = {}
	for _, entry in value :: { unknown } do
		table.insert(texts, encode(entry))
	end
	return `[{table.concat(texts, ",")}]`
end

-- the record of a piece the way the old save script made one: nine values, then whether each of its colors glows for
-- as many of them as it had a part for. the skin color it was meant to hold never made it into the json
local function newPiece(
	name: string,
	part: string,
	colors: { string }?,
	glows: { unknown }?,
	hairColor: string?
): { unknown }
	local out: { unknown } = {
		"suit",
		name,
		WELDS[part] or "Torso",
		if colors and colors[1] then colors[1] else "None",
		if colors and colors[2] then colors[2] else "None",
		if colors and colors[3] then colors[3] else "None",
		NULL,
		hairColor or "none",
		part,
	}
	if glows then
		for _, glow in glows do
			table.insert(out, glow)
		end
	end
	return out
end

-- the list of a secret identity as one save left it: what it wears, its face, the clothes of the account, its name,
-- whether its player sat fights out + its skin
local function newSecret(): { unknown }
	return {
		newPiece("Hair3", "Hair", nil, nil, "Black"),
		{ "decal", "Head2" },
		{ "shirt", "none" },
		{ "pants", "none" },
		{ "name", "Sam Doe" },
		list("isRP", false),
		{ "SkinColor", "Nougat" },
	}
end

-- the list of a hero as one save left it: what it wears, its face, its side, its tools, the clothes of the account,
-- its name + its skin
local function newHero(): { unknown }
	return {
		newPiece("Cyborg", "Arm1", { "Bright red", "Black", "White" }, { "false", "true", "false" }),
		newPiece("Cyborg", "Chest", { "Bright red", "Black", "White" }, { "false", "true", "false" }),
		newPiece("Hat3", "Hat", { "Bright red" }, { "false" }, "None"),
		newPiece("Hair3", "Hair", nil, nil, "Black"),
		{ "decal", "Head2" },
		{ "Alignment", "VILLAIN" },
		{ "tool", "Katana" },
		{ "tool", "Bow" },
		{ "tool", "Fly" },
		{ "shirt", "none" },
		{ "pants", "none" },
		{ "name", "Red Comet" },
		{ "SkinColor", "Nougat" },
	}
end

local function toColor(name: string): Color3
	local brickColor = BrickColor.new(name :: any)
	assert(brickColor.Name == name, `there's no "{name}" brick color`)
	return brickColor.Color
end

-- what the converter makes of the three stores, held to what every patch of the game is held to
local function convert(characters: unknown, currency: unknown, group: unknown): (SavePatch, Report)
	local patch, report = Convert.convert({
		Characters = characters,
		Currency = currency,
		Group = group,
	})
	local isPatch, msg = LegacyImportType.SHL1SavePatch(patch)
	assert(isPatch, `the patch isn't one of the game: {msg}`)
	assert(table.isfrozen(patch), `the patch isn't frozen`)
	return patch, report
end

-- what the converter makes of one row that's the only one of its player
local function convertRow(secret: unknown, hero: unknown): (Character, Report)
	local patch, report = convert(encode({ { secret, hero } }), nil, nil)
	local characters = patch.Characters
	assert(characters and #characters == Convert.ROW_COUNT, `no character came out of the row`)
	assert(patch.ActiveCharacterId == characters[1].Id, `the row isn't the character that's out`)
	return characters[1], report
end

local function getSecret(character: Character): Identity
	local secret = character.Identities.Secret
	assert(secret, `the character has no secret identity`)
	return secret
end

local function find(identity: Identity, definitionId: string): Item?
	for _, item in identity.Appearance.Items do
		if item.DefinitionId == definitionId then
			return item
		end
	end
	return nil
end

local function getGroup(item: Item?, key: TextureGroupKey): TextureGroup?
	return if item then item.TextureGroups[key] else nil
end

local function getIfAny(tally: { [string]: number }): boolean
	return next(tally) ~= nil
end

-- a list with more records in the save it holds: a save ends on the record of its skin, so they go in ahead of it
local function with(records: { unknown }, ...: unknown): { unknown }
	local out = table.clone(records)
	local closing = table.remove(out)
	for _, record in { ... } do
		table.insert(out, record)
	end
	table.insert(out, closing)
	return out
end
-- Class
-- every value below is made up for the spec: no save of anybody was copied or trimmed into it
return {
	-- a user the old stores hold nothing of gets an empty patch, their save keeps what it starts out with
	Nothing = SpecUtil.newScenario(function()
		run(function(legacyImportService: LegacyImportService, fake: FakeDataStoreService)
			local patchRes = legacyImportService:Import(USER_ID)
			assert(patchRes.IsOk, `nothing wasn't imported: {tostring(patchRes.Value)}`)
			assert(next(patchRes.Value) == nil, `a patch was made out of nothing`)
			assert(table.isfrozen(patchRes.Value), `the patch isn't frozen`)
			-- every store is asked once + none of them is ever written to
			local calls = fake:GetCalls()
			assert(#calls == #STORE_NAMES, `the old stores were called {#calls} times`)
			for index, storeName in STORE_NAMES do
				local call = calls[index]
				assert(
					call.Method == "GetAsync" and call.StoreName == storeName and call.Key == `user_{USER_ID}`,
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
			assert(not legacyImportService:GetIfDue(version), `a save that had the pass is due it again`)
		end)
	end),

	-- what needs nobody's name comes over through the service as it does through the converter
	Wallet = SpecUtil.newScenario(function()
		run(function(legacyImportService: LegacyImportService, fake: FakeDataStoreService)
			plant(fake, STORES.Currency, 120)
			plant(fake, STORES.Group, true)
			local patchRes = legacyImportService:Import(USER_ID)
			assert(patchRes.IsOk, `a balance wasn't imported: {tostring(patchRes.Value)}`)
			assert(SpecUtil.getIfEqual(patchRes.Value.Balances, { Credits = 120, Gems = 0 }), `the balance is off`)
			assert(
				SpecUtil.getIfEqual(patchRes.Value.SHL1, { IsGroupPerkGranted = true }),
				`the group's perk didn't come over`
			)
			assert(patchRes.Value.Characters == nil, `characters came out of no row`)
			-- a value that can't be read is left out, it doesn't end the import + isn't asked for again
			plant(fake, STORES.Currency, "plenty")
			plant(fake, STORES.Characters, "not json")
			patchRes = legacyImportService:Import(USER_ID)
			assert(patchRes.IsOk, `a value that can't be read ended the import: {tostring(patchRes.Value)}`)
			assert(patchRes.Value.Balances == nil and patchRes.Value.Characters == nil, `it came out all the same`)
			for _, call in fake:GetCalls() do
				assert(call.Method == "GetAsync", `an old store was written to`)
			end
		end)
	end),

	-- the old place had a name filtered whenever it was shown, one that can't be filtered here doesn't make it over
	-- the way it was stored
	Unfiltered = SpecUtil.newScenario(function()
		run(function(legacyImportService: LegacyImportService, fake: FakeDataStoreService)
			plant(fake, STORES.Characters, encode({ { newSecret(), newHero() } }))
			local patchRes = legacyImportService:Import(USER_ID)
			assert(patchRes.IsErr, `the names of a user who isn't here were imported`)
			assert(string.find(patchRes.Value, "filtered", 1, true), `the import err: {patchRes.Value}`)
		end)
	end),

	-- a hero without a name is a slot nobody made a character in, so one that was saved without is named after its
	-- account: with nobody there to name it after, nothing is brought over
	Unnamed = SpecUtil.newScenario(function()
		run(function(legacyImportService: LegacyImportService, fake: FakeDataStoreService)
			local row = { with(newSecret(), { "name", "" }), with(newHero(), { "name", "" }) }
			plant(fake, STORES.Characters, encode({ row }))
			local patchRes = legacyImportService:Import(USER_ID)
			assert(patchRes.IsErr, `a character came over without a name`)
			assert(string.find(patchRes.Value, "named", 1, true), `the import err: {patchRes.Value}`)
		end)
	end),

	-- an error means the old stores couldn't be asked, an import that went on without one would lose what it holds
	-- for good
	Unreachable = SpecUtil.newScenario(function()
		run(function(legacyImportService: LegacyImportService, fake: FakeDataStoreService)
			plant(fake, STORES.Currency, 75)
			local store = STORES.Group
			fake:FailKey(store.Name, store.GetKey(USER_ID), "Error")
			local patchRes = legacyImportService:Import(USER_ID)
			fake:FailKey(store.Name, store.GetKey(USER_ID), nil)
			assert(patchRes.IsErr, `a patch was made without one of the old stores`)

			local againRes = legacyImportService:Import(USER_ID)
			assert(againRes.IsOk, `the import didn't work once the stores were back: {tostring(againRes.Value)}`)
			assert(againRes.Value.Balances and againRes.Value.Balances.Credits == 75, `the balance is off`)
		end)
	end),

	-- shape: one row, saved once. every record of both lists is read by the word it starts with
	Row = SpecUtil.newScenario(function()
		local character, report = convertRow(newSecret(), newHero())
		assert(not getIfAny(report.Skips), `something of a whole row was left out`)
		-- one character, + a color that glows on each of its two pieces of the suit
		assert(report.Shapes[SHAPE.Character] == 1 and report.Shapes[SHAPE.Glow] == 2, `the row was counted wrong`)
		assert(character.Id == Convert.getId(1) and Convert.getIfConverted(character), `the id is "{character.Id}"`)
		local hero, secret = character.Identities.Main, getSecret(character)
		assert(hero.Profile.Name == "Red Comet" and secret.Profile.Name == "Sam Doe", `the names are off`)
		assert(
			hero.Profile.Alignment == PseudoEnum.Alignment.NeutralEvil
				and secret.Profile.Alignment == PseudoEnum.Alignment.NeutralEvil,
			`a villain came over as "{hero.Profile.Alignment}"`
		)
		assert(
			hero.Appearance.SkinColor == toColor("Nougat") and secret.Appearance.SkinColor == toColor("Nougat"),
			`the skin is off`
		)
		assert(
			SpecUtil.getIfEqual(character.Powers, {
				{ Id = "basic-melee_katana" },
				{ Id = "ranged_bow" },
				{ Id = "transportation_flight" },
			}),
			`the tools didn't come over as the powers they are`
		)
		assert(#hero.Appearance.Items == 5, `the hero wears {#hero.Appearance.Items} things`)
		local torso = find(hero, ITEM_IDS.CyborgTorso)
		local primary = getGroup(torso, "Primary")
		local secondary = getGroup(torso, "Secondary")
		local tertiary = getGroup(torso, "Tertiary")
		assert(primary and secondary and tertiary, `the torso is short of a color`)
		assert(
			primary.Color == toColor("Bright red")
				and secondary.Color == toColor("Black")
				and tertiary.Color == toColor("White"),
			`the colors of the torso are off`
		)
		assert(
			primary.Material == Enum.Material.SmoothPlastic
				and secondary.Material == Enum.Material.Neon
				and tertiary.Material == Enum.Material.SmoothPlastic,
			`the glow of the torso is off`
		)
		assert(find(hero, ITEM_IDS.CyborgLeftArm) and find(hero, ITEM_IDS.Hat3), `a piece is missing`)
		local hairGroup = getGroup(find(hero, ITEM_IDS.Hair3), "Hair")
		assert(hairGroup and hairGroup.Color == toColor("Black"), `the hair isn't black`)
		assert(find(hero, ITEM_IDS.Head2) and find(secret, ITEM_IDS.Head2), `a face is missing`)
		assert(#secret.Appearance.Items == 2 and find(secret, ITEM_IDS.Hair3), `the secret identity is off`)
	end),

	-- shape: the rows of a player. a row that was never saved to is a null ahead of one that was, or the list is
	-- keyed by text. each is the slot of its number + the first of them is who's out
	Rows = SpecUtil.newScenario(function()
		local row = { newSecret(), newHero() }
		local peacefulRow = { with(newSecret(), list("isRP", true)), newHero() }
		local patch, report = convert(encode({ NULL, peacefulRow, NULL, row }), nil, nil)
		local characters = patch.Characters
		assert(characters and #characters == Convert.ROW_COUNT, `the rows didn't come out as the slots`)
		for index, character in characters do
			local isFilled = index == 2 or index == 4
			assert(Convert.getIfConverted(character) == isFilled, `slot {index} is off`)
			assert(isFilled or character.Identities.Main.Profile.Name == "", `slot {index} isn't empty`)
			assert(not isFilled or character.Id == Convert.getId(index), `slot {index} has the id "{character.Id}"`)
		end
		assert(patch.ActiveCharacterId == Convert.getId(2), `"{patch.ActiveCharacterId}" is out`)
		-- whether a player sits fights out was each character's to say, here it's whoever is out
		assert(patch.SHL1 and patch.SHL1.IsPeaceful == true, `the first of them fights`)
		assert(report.Shapes[SHAPE.Peaceful] == 1, `it wasn't counted`)
		assert(report.Shapes[SHAPE.Row] == 2 and report.Shapes[SHAPE.RowEmpty] == 3, `the rows were counted wrong`)

		patch, report = convert(`\{"3":{encode(row)}\}`, nil, nil)
		characters = patch.Characters
		assert(characters and Convert.getIfConverted(characters[3]), `a row that's keyed by text didn't come over`)
		assert(patch.ActiveCharacterId == Convert.getId(3), `"{patch.ActiveCharacterId}" is out`)
		assert(report.Shapes[SHAPE.RowsKeyed] == 1 and not getIfAny(report.Skips), `it wasn't told apart`)
	end),

	-- shape: a record of a piece ends with the last color it had a part for. a color that isn't there stays the one
	-- the piece was made in, + so does what it's made of
	ShortRecords = SpecUtil.newScenario(function()
		local hero = {
			-- nine values: no word on any glow
			newPiece("Cyborg", "Chest", { "Bright red", "Black", "White" }),
			-- eleven, the first of them a null
			newPiece("Cyborg", "Arm1", { "Bright red", "Black", "White" }, list(NULL, "true")),
			-- two colors the record hasn't, + one the piece has no part for
			newPiece("Cyborg", "Leg1", { "Bright red" }),
			newPiece("Hair3", "Hair", { "Bright red" }, nil, "Black"),
			-- the clothes of the account the day it was saved: they aren't the character's here
			{ "shirt", "http://www.roblox.com/asset/?id=1" },
			{ "pants", "none" },
			{ "name", "Red Comet" },
			{ "SkinColor", "Nougat" },
		}
		local character, report = convertRow(newSecret(), hero)
		assert(not getIfAny(report.Skips), `a short record was left out`)
		assert(
			report.Shapes[SHAPE.ChannelUnsaved] == 2 and report.Shapes[SHAPE.ChannelUnlisted] == 1,
			`the colors that aren't there were counted wrong`
		)
		assert(report.Shapes[SHAPE.Clothes] == 1, `the clothes weren't counted`)
		local torso = find(character.Identities.Main, ITEM_IDS.CyborgTorso)
		local arm = find(character.Identities.Main, ITEM_IDS.CyborgLeftArm)
		assert(torso and arm, `a piece is missing`)
		local primary, secondary = getGroup(torso, "Primary"), getGroup(arm, "Secondary")
		assert(primary and primary.Color == toColor("Bright red"), `the color of a short record is off`)
		assert(primary.Material ~= Enum.Material.Neon, `a piece glows that was never said to`)
		assert(secondary and secondary.Material == Enum.Material.Neon, `the glow past a null was lost`)
	end),

	-- shape: a row that was saved more than once in a visit holds every one of those saves, the newest last. the
	-- character is the last of them. skip: the ones before it
	SavedTwice = SpecUtil.newScenario(function()
		local earlier: { unknown } = {
			newPiece("Human", "Arm1", { "Black", "Black", "Black" }, { "false", "false", "false" }),
			newPiece("Cape1", "Cape", { "Black" }, { "false" }),
			{ "tool", "Sai" },
			{ "name", "First Draft" },
			{ "SkinColor", "Black" },
		}
		local hero: { unknown } = table.clone(earlier)
		for _, record in newHero() do
			table.insert(hero, record)
		end
		local character, report = convertRow(newSecret(), hero)
		local main = character.Identities.Main
		assert(main.Profile.Name == "Red Comet", `the name of an earlier save came over`)
		assert(main.Appearance.SkinColor == toColor("Nougat"), `the skin of an earlier save came over`)
		assert(not find(main, ITEM_IDS.HumanLeftArm) and not find(main, ITEM_IDS.Cape1), `an earlier save is worn`)
		assert(#character.Powers == 3 and character.Powers[1].Id == "basic-melee_katana", `an earlier tool is held`)
		assert(report.Skips[SKIP.RowEarlierSave] == 1, `the earlier save wasn't counted`)
	end),

	-- shape: going without was an entry of three lists + the face of a new character one of the faces. each is
	-- wearing nothing here
	WornNothing = SpecUtil.newScenario(function()
		local hero = {
			newPiece("Cyborg", "Chest", { "Bright red", "Black", "White" }),
			newPiece("Cape4", "Cape"),
			newPiece("Hat7", "Hat", nil, nil, "None"),
			newPiece("Hair7", "Hair"),
			{ "decal", "Head0" },
			{ "name", "Red Comet" },
			{ "SkinColor", "Nougat" },
		}
		local character, report = convertRow(newSecret(), hero)
		assert(not getIfAny(report.Skips), `going without was taken for something that's lost`)
		assert(#character.Identities.Main.Appearance.Items == 1, `more than the torso is worn`)
		assert(report.Shapes[SHAPE.WornNothing] == 3 and report.Shapes[SHAPE.FaceDefault] == 1, `it wasn't counted`)
	end),

	-- shape: the two bodies of the old place were dressed apart. a hero of another skin, another head of hair +
	-- another face than its secret identity comes over as both, + so does a secret identity in a piece of a costume
	OwnLooks = SpecUtil.newScenario(function()
		local secret = {
			newPiece("Hair2", "Hair", nil, nil, "Bright yellow"),
			newPiece("Cape1", "Cape", { "Black" }, { "false" }),
			{ "decal", "Head4" },
			{ "name", "Sam Doe" },
			list("isRP", false),
			{ "SkinColor", "Pastel brown" },
		}
		local character, report = convertRow(secret, newHero())
		local hero, secretIdentity = character.Identities.Main, getSecret(character)
		assert(not getIfAny(report.Skips), `a look of its own was left out`)
		assert(find(hero, ITEM_IDS.Hair3) and find(secretIdentity, ITEM_IDS.Hair2), `the hair isn't each one's own`)
		assert(find(hero, ITEM_IDS.Head2) and find(secretIdentity, ITEM_IDS.Head4), `the face isn't each one's own`)
		assert(
			hero.Appearance.SkinColor == toColor("Nougat")
				and secretIdentity.Appearance.SkinColor == toColor("Pastel brown"),
			`the skin isn't each one's own`
		)
		assert(find(secretIdentity, ITEM_IDS.Cape1), `the cape of the secret identity is gone`)
		for _, code in { SHAPE.OwnHair, SHAPE.OwnFace, SHAPE.OwnSkin, SHAPE.SecretCostume } do
			assert(report.Shapes[code] == 1, `"{code}" wasn't counted`)
		end
	end),

	-- skips: a value of the characters that isn't the json of rows, + a row past the last one
	Characters = SpecUtil.newScenario(function()
		local values: { [string]: unknown } = {
			["a text that isn't json"] = "not json",
			["json that isn't a list"] = "5",
			["a number"] = 5,
			["a list"] = { 1, 2 },
		}
		for name, value in values do
			local patch, report = convert(value, 30, nil)
			assert(patch.Characters == nil and patch.ActiveCharacterId == nil, `characters came out of {name}`)
			assert(patch.Balances and patch.Balances.Credits == 30, `{name} cost the balance`)
			assert(report.Skips[SKIP.NotJson] == 1, `{name} wasn't counted`)
		end
		local row = { newSecret(), newHero() }
		local patch, report = convert(`\{"1":{encode(row)},"6":{encode(row)},"first":{encode(row)}\}`, nil, nil)
		assert(patch.Characters and patch.ActiveCharacterId == Convert.getId(1), `the first row didn't come over`)
		assert(report.Skips[SKIP.RowPastLast] == 2, `the rows past the last weren't counted`)
	end),

	-- skips: a row that's no list, + one nothing can be read of. the rows beside it stay
	BadRows = SpecUtil.newScenario(function()
		local patch, report = convert(encode(list("none", { {}, {} }, { newSecret(), newHero() }, 7)), nil, nil)
		local characters = patch.Characters
		assert(characters and patch.ActiveCharacterId == Convert.getId(3), `the row that can be read didn't come over`)
		for index, character in characters do
			assert(Convert.getIfConverted(character) == (index == 3), `slot {index} is off`)
		end
		assert(report.Skips[SKIP.RowNotList] == 2 and report.Skips[SKIP.RowNothingRead] == 1, `they weren't counted`)

		-- with none that can be read the save keeps the characters it starts out with
		patch, report = convert(encode(list("none", list({ { "hat" } }, 5))), nil, nil)
		assert(patch.Characters == nil and patch.ActiveCharacterId == nil, `characters came out of no row`)
		assert(report.Skips[SKIP.RowNothingRead] == 1 and report.Skips[SKIP.RecordType] == 1, `it wasn't counted`)
	end),

	-- skips: a record that's no list, + one that starts with a word the old place never wrote
	BadRecords = SpecUtil.newScenario(function()
		local hero = with(newHero(), "none", { "hat", "Hat3" }, {}, 12)
		local character, report = convertRow(newSecret(), hero)
		assert(character.Identities.Main.Profile.Name == "Red Comet", `the records beside them were lost`)
		assert(report.Skips[SKIP.RecordNotList] == 2 and report.Skips[SKIP.RecordType] == 2, `they weren't counted`)
	end),

	-- skips: a piece of something the catalogue hasn't, a limb the suit hasn't, + a second thing where one is worn
	BadPieces = SpecUtil.newScenario(function()
		local hero = {
			newPiece("Cyborg", "Chest", { "Bright red", "Black", "White" }),
			newPiece("Titan", "Arm1", { "Bright red", "Black", "White" }),
			list("suit", 5),
			{ "suit" },
			-- a face is a record of its own
			newPiece("Head2", "Hat"),
			newPiece("Cyborg", "Tail", { "Bright red", "Black", "White" }),
			{ "suit", "Cyborg" },
			-- two hats in one save: the later one is worn
			newPiece("Hat3", "Hat", { "Bright red" }, { "false" }, "None"),
			newPiece("Hat5", "Hat", { "Bright red" }, { "false" }, "None"),
			-- the same thing twice is nothing lost
			newPiece("Jetpack", "Jetpack", { "Black", "Black", "Black" }),
			newPiece("Jetpack", "Jetpack", { "Black", "Black", "Black" }),
			{ "name", "Red Comet" },
			{ "SkinColor", "Nougat" },
		}
		local character, report = convertRow(newSecret(), hero)
		local main = character.Identities.Main
		assert(#main.Appearance.Items == 3, `the hero wears {#main.Appearance.Items} things`)
		assert(find(main, ITEM_IDS.Hat5) and not find(main, ITEM_IDS.Hat3), `the later hat isn't the one that's worn`)
		assert(find(main, ITEM_IDS.Jetpack) and find(main, ITEM_IDS.CyborgTorso), `a piece that can be read is gone`)
		assert(report.Skips[SKIP.SuitName] == 4 and report.Skips[SKIP.SuitPart] == 2, `they weren't counted`)
		assert(report.Skips[SKIP.SuitTaken] == 1 and report.Shapes[SHAPE.RecordDoubled] == 1, `the two weren't`)
	end),

	-- skips: a color that's no brick color leaves the piece the way it was made, one that's off the grid of the old
	-- creator is held to it the way a save holds it: a color of a piece to what its group starts out in, a skin to
	-- the closest there is
	BadColors = SpecUtil.newScenario(function()
		local offGrid = "Earth orange"
		assert(CharacterEditorDefinition.getPaletteColor(toColor(offGrid)) == nil, `"{offGrid}" is on the grid`)
		local hero = {
			newPiece("Cyborg", "Chest", { "Sparkle", offGrid, "White" }, { "true", "true", "false" }),
			{ "name", "Red Comet" },
			{ "SkinColor", offGrid },
		}
		local secret = newSecret()
		secret[#secret] = list("SkinColor", 7)
		local character, report = convertRow(secret, hero)
		local main = character.Identities.Main
		local torso = find(main, ITEM_IDS.CyborgTorso)
		assert(torso and getGroup(torso, "Primary") == nil, `a color that's none came out as one`)
		local secondary = getGroup(torso, "Secondary")
		assert(
			secondary and CharacterEditorDefinition.getPaletteColor(secondary.Color) ~= nil,
			`a color came over off the grid`
		)
		assert(secondary.Material == Enum.Material.Neon, `the glow of the color was lost with it`)
		assert(
			CharacterEditorDefinition.getPaletteColor(main.Appearance.SkinColor) ~= nil,
			`a skin came over off the grid`
		)
		assert(report.Skips[SKIP.Color] == 2 and report.Skips[SKIP.ColorOffPalette] == 2, `they weren't counted`)
	end),

	-- skips: a face the catalogue hasn't, a tool the game hasn't + a second tool of a slot
	BadFacesAndTools = SpecUtil.newScenario(function()
		local hero = with(
			newHero(),
			{ "decal", "Hat3" },
			list("decal", 7),
			-- only the place where nobody fights had it
			{ "tool", "Laser Sword" },
			{ "tool" },
			{ "tool", "Sai" },
			{ "tool", "Sai" }
		)
		local character, report = convertRow(newSecret(), hero)
		assert(find(character.Identities.Main, ITEM_IDS.Head2), `the face that can be read is gone`)
		assert(
			SpecUtil.getIfEqual(character.Powers, {
				{ Id = "basic-melee_sai" },
				{ Id = "ranged_bow" },
				{ Id = "transportation_flight" },
			}),
			`the later tool of a slot isn't the one that's held`
		)
		assert(report.Skips[SKIP.FaceName] == 2 and report.Skips[SKIP.ToolName] == 2, `they weren't counted`)
		assert(report.Skips[SKIP.ToolTaken] == 1 and report.Shapes[SHAPE.RecordDoubled] == 1, `the two weren't`)
	end),

	-- skips: a name that's no text, a name that's too long, a side + a word on fighting the old place never wrote
	BadWords = SpecUtil.newScenario(function()
		local long = string.rep("a", CharacterEditorDefinition.MAX_NAME_LENGTH + 10)
		local secret = with(newSecret(), list("name", 5), { "isRP", "maybe" })
		local hero = with(newHero(), { "name", long }, { "Alignment", "ANTIHERO" })
		local patch, report = convert(encode({ { secret, hero } }), nil, nil)
		local characters = patch.Characters
		assert(characters, `no character came out`)
		local main, secretIdentity = characters[1].Identities.Main, getSecret(characters[1])
		assert(#main.Profile.Name == CharacterEditorDefinition.MAX_NAME_LENGTH, `a long name wasn't cut`)
		assert(secretIdentity.Profile.Name == "Sam Doe", `the name that can be read is gone`)
		assert(main.Profile.Alignment == PseudoEnum.Alignment.NeutralEvil, `the side that can be read is gone`)
		assert(patch.SHL1 and patch.SHL1.IsPeaceful == false, `the word on fighting that can be read is gone`)
		for _, code in { SKIP.NameNotText, SKIP.NameCut, SKIP.Alignment, SKIP.Mode } do
			assert(report.Skips[code] == 1, `"{code}" wasn't counted`)
		end

		-- a side that was never picked is the one a new character has
		local character, nextReport = convertRow(newSecret(), with(newSecret(), { "Alignment", "None" }))
		assert(character.Identities.Main.Profile.Alignment == PseudoEnum.Alignment.NeutralGood, `it's another`)
		assert(nextReport.Shapes[SHAPE.AlignmentNone] == 1 and not getIfAny(nextReport.Skips), `it was left out`)
	end),

	-- a balance is a whole number that's never under 0, the old place saw to neither. skips: one that's no number,
	-- + one past what a save holds without rounding it
	Currency = SpecUtil.newScenario(function()
		local balances: { [number]: number } = {
			[120] = 120,
			[0] = 0,
			[120.7] = 120,
			[-40] = 0,
			[5_000_000] = 5_000_000,
		}
		for stored, credits in balances do
			local patch, report = convert(nil, stored, nil)
			assert(SpecUtil.getIfEqual(patch.Balances, { Credits = credits, Gems = 0 }), `{stored} came out wrong`)
			assert(not getIfAny(report.Skips) and patch.Characters == nil and patch.SHL1 == nil, `{stored} is off`)
		end
		for _, stored: unknown in { "plenty", true, {}, 0 / 0 } :: { unknown } do
			local patch, report = convert(nil, stored, nil)
			assert(next(patch) == nil and report.Skips[SKIP.Currency] == 1, `{tostring(stored)} came out`)
		end
		local patch, report = convert(nil, math.huge, nil)
		assert(patch.Balances and patch.Balances.Credits == 2 ^ 53, `a balance without end came out wrong`)
		assert(report.Skips[SKIP.CurrencyCapped] == 1, `it wasn't counted`)
	end),

	-- the old place only ever wrote the flag for somebody it had seen in the group. skip: anything but a flag
	Group = SpecUtil.newScenario(function()
		local patch, report = convert(nil, nil, true)
		assert(SpecUtil.getIfEqual(patch, { SHL1 = { IsGroupPerkGranted = true } }), `the flag didn't come over`)
		assert(not getIfAny(report.Skips), `the flag was left out`)
		patch, report = convert(nil, nil, false)
		assert(next(patch) == nil and report.Shapes[SHAPE.GroupOff] == 1, `a flag that's off came out`)
		patch, report = convert(nil, nil, "yes")
		assert(next(patch) == nil and report.Skips[SKIP.Group] == 1, `a flag that's none came out`)
		-- nothing at all
		patch, report = convert(nil, nil, nil)
		assert(next(patch) == nil and not getIfAny(report.Skips) and not getIfAny(report.Shapes), `nothing came out`)
	end),

	-- whatever a store holds, the converter doesn't throw on it + what it makes of it is a patch of the game
	Anything = SpecUtil.newScenario(function()
		local junk: { unknown } = {
			true,
			0,
			-1,
			"",
			"null",
			"[]",
			"{}",
			"[[]]",
			"[[[]]]",
			"[[[[]]]]",
			"[[[[[]]]]]",
			"[null,null,null,null,null,null,null]",
			'[{"a":1}]',
			'[[{"a":1},{"b":[1,2]}]]',
			"[[1,2]]",
			'[["suit","decal"]]',
			'[[[["suit"]],[["suit",5,5,5,5,5,5,5,5,5,5,5]]]]',
			'[[[["suit","Cyborg",null,null,null,null,null,null,null,null,null,null]],[]]]',
			'[[[["shirt","none"]],[["pants","x"]]]]',
			'[[[["suit","Cyborg",7,{},[],true,"x","y","Chest",1,2,3,4,5,6]],[["tool",{}],["name",[]]]]]',
			'[[[["SkinColor"],["SkinColor"],["SkinColor"]],[["Alignment"],["isRP"],["decal"],["shirt"]]]]',
			'{"1":{"1":{"1":{"1":"suit"}},"2":{"1":["name","x"]}}}',
			'{"0":[],"-1":[],"1.5":[],"99":[],"":[]}',
			{},
			{ {}, { {} } },
		}
		for index, characters in junk do
			for _, other in junk do
				local success, msg = pcall(function()
					convert(characters, other, other)
				end)
				assert(success, `the converter threw on value {index}: {tostring(msg)}`)
			end
		end
	end),
}
