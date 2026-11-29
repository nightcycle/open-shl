--!strict
-- Services
local Players = game:GetService("Players")
-- Packages
local TableUtil = require("@game/ReplicatedStorage/Packages/TableUtil")
-- Modules
local AttributeDefinition = require("@game/ReplicatedStorage/Shared/Definition/Attribute")
local DataService = require("@game/ServerScriptService/Server/Service/Data")
local FakeDataStoreUtil = require("@game/ServerScriptService/Server/Util/FakeDataStore")
local LegacyConvert = require("@game/ServerScriptService/Server/Service/LegacyImport/SHL3/Convert")
local LegacyImportService = require("@game/ServerScriptService/Server/Service/LegacyImport")
local LegacyStoreDefinition = require("@game/ServerScriptService/Server/Definition/LegacyStore")
local NetworkService = require("@game/ServerScriptService/Server/Service/Network")
local ProductDefinition = require("@game/ReplicatedStorage/Shared/Definition/Product")
local SessionSection = require("@game/ServerScriptService/Server/Service/Session/SHL3")
local SessionService = require("@game/ServerScriptService/Server/Service/Session")
local SpecUtil = require("@game/ServerScriptService/Server/Util/Spec")
local StoreDefinition = require("@game/ServerScriptService/Server/Definition/Store")
-- Types
local LegacyImportType = require("@game/ServerScriptService/Server/Type/LegacyImport")
local SaveType = require("@game/ServerScriptService/Server/Type/Save")
type PlayerSave = SaveType.PlayerSave
type SavePatch = LegacyImportType.SavePatch
type Session = SessionService.Session
type FakeDataStoreService = FakeDataStoreUtil.FakeDataStoreService
-- Constants
local STORE = StoreDefinition.Player
-- a session takes a player + the server has no way to make one up, so the walk waits for whoever play-tests
local PLAYER_TIMEOUT = 30
local SESSION_TIMEOUT = 30
local LEGACY_STORES = LegacyStoreDefinition.SHL3
-- what the old place holds of the player in the walk: two slots, each a hero in a suit anybody has + a civilian in a
-- shirt + jeans, + a head of hair that had to be bought. made up for the spec. only the first hero has a name
local HERO_NAME = "Red Comet"
local LEGACY_SLOT_IDS = table.freeze({ 311, 312 })
local LEGACY_LIMBS = `["Left Arm","Aerial Suit","","","","1, 0, 0","0, 1, 0","0, 0, 1"],`
	.. `["Right Arm","Aerial Suit","","","","1, 0, 0","0, 1, 0","0, 0, 1"],`
	.. `["Torso","Aerial Suit","","","","1, 0, 0","0, 1, 0","0, 0, 1"],`
	.. `["Right Leg","Aerial Suit","","","","1, 0, 0","0, 1, 0","0, 0, 1"],`
	.. `["Left Leg","Aerial Suit","","","","1, 0, 0","0, 1, 0","0, 0, 1"],`
	.. `["Head","","","","","1, 0, 0","0, 1, 0","0, 0, 1"],`
	.. `["Emblem","","","","","1, 0, 0","0, 1, 0",""]`
local LEGACY_SLOT_FORMAT = `["",%d,"0.1, 0.2, 0.3","Alert Eyes","","0.4, 0.3, 0.2","","Mohawk Hair",1,"WasteOfSpace",`
	.. `"Normal Smile","0.9, 0.8, 0.7","",0.875,`
	.. `["%s","","0.2, 0.2, 0.6","",{LEGACY_LIMBS},"0.9, 0.8, 0.7","0.4, 0.3, 0.2",[]],`
	.. `["","","","Jeans","0.1, 0.1, 0.1","0.2, 0.2, 0.4","","","T-shirt","0.3, 0.3, 0.3","0.6, 0.1, 0.1","","",`
	.. `"0.9, 0.8, 0.7","0.4, 0.3, 0.2"],`
	.. `[["Flight","nil","nil"],["Invisibility","nil","nil"]],true,true]`
local LEGACY_SLOTS = `[{string.format(LEGACY_SLOT_FORMAT, LEGACY_SLOT_IDS[1], HERO_NAME)},`
	.. `{string.format(LEGACY_SLOT_FORMAT, LEGACY_SLOT_IDS[2], "")}]`
local LEGACY_ASSETS = `[["Jeans","Pants"],["Mohawk Hair","Hair"],["Invisibility","Effects"]]`
local LEGACY_CREDITS = 2350
local LEGACY_APARTMENT = "MiddleClass"
local LEGACY_CODES = table.freeze({ "MAP2.0" })
-- what of it the save keeps in the section of the game
local LEGACY_ITEM_IDS = table.freeze({ "cosmetics_hair_mohawk-hair" })
local LEGACY_POWER_IDS = table.freeze({ "special_invisibility" })
local LEGACY_APARTMENT_TIER = 2
local LEGACY_CODE_IDS = table.freeze({ "map-2-0" })
-- Variables
-- References
-- Private Functions
local function startNetwork(): () -> ()
	assert(not NetworkService.IsInitialized, `the network service is already initialized`)
	return NetworkService.init()
end

local function startData(): () -> ()
	assert(not DataService.IsInitialized, `the data service is already initialized`)
	return DataService.init()
end

local function setDataStoreService(fake: FakeDataStoreService)
	assert(DataService.IsInitialized, `the data service isn't initialized`)
	DataService:SetDataStoreService(fake)
end

local function startLegacyImport(): () -> ()
	assert(not LegacyImportService.IsInitialized, `the legacy import service is already initialized`)
	return LegacyImportService.init()
end

local function startSession(): () -> ()
	assert(not SessionService.IsInitialized, `the session service is already initialized`)
	return SessionService.init()
end

-- in the order the server starts them. a callback is added as its service is up, so whatever made it up by the time
-- one of them throws can still be taken down
local function start(destroyCallbacks: { () -> () }, fake: FakeDataStoreService)
	table.insert(destroyCallbacks, startNetwork())
	table.insert(destroyCallbacks, startData())
	setDataStoreService(fake)
	table.insert(destroyCallbacks, startLegacyImport())
	table.insert(destroyCallbacks, startSession())
end

-- yields. in the reverse order, the way the server stops them as it closes
local function stop(destroyCallbacks: { () -> () })
	for index = #destroyCallbacks, 1, -1 do
		destroyCallbacks[index]()
	end
	table.clear(destroyCallbacks)
end

-- yields
local function awaitPlayer(): Player
	local startTime = os.clock()
	while #Players:GetPlayers() == 0 do
		assert(os.clock() - startTime < PLAYER_TIMEOUT, `nobody joined, a session is only tested in a play-test`)
		task.wait()
	end
	return Players:GetPlayers()[1]
end

local function getSession(player: Player): Session?
	assert(SessionService.IsInitialized, `the session service isn't initialized`)
	local sessionOpt = SessionService:Get(player)
	return if sessionOpt.IsSome then sessionOpt.Value else nil
end

-- yields. a load that fails ends in a kick, so a player who's gone is a session that isn't coming
local function awaitSession(player: Player): Session
	local startTime = os.clock()
	while true do
		local session = getSession(player)
		if session then
			return session
		end
		assert(player.Parent ~= nil, `{player.Name} was kicked instead of handed a session`)
		assert(os.clock() - startTime < SESSION_TIMEOUT, `{player.Name} wasn't handed a session`)
		task.wait()
	end
end

local function update(player: Player, fn: (save: PlayerSave) -> PlayerSave?): PlayerSave
	assert(SessionService.IsInitialized, `the session service isn't initialized`)
	local saveRes = SessionService:Update(player, fn)
	assert(saveRes.IsOk, `the save wasn't updated: {tostring(saveRes.Value)}`)
	return saveRes.Value
end

-- the stores of the old place are only ever read, + every one of them once: how often they were asked
local function countLegacyReads(fake: FakeDataStoreService): number
	local out = 0
	for _, call in fake:GetCalls() do
		if call.StoreName ~= STORE.Name then
			assert(call.Method == "GetAsync", `"{call.StoreName}" of the old place was written to`)
			out += 1
		end
	end
	return out
end

-- yields. one player, from before their first visit to their second. it's a single walk because the server has a
-- single player to walk it with. what the old place held of them is in their save from the first visit on, + is
-- never asked for again
local function walk(destroyCallbacks: { () -> () })
	local player = awaitPlayer()
	local userId = player.UserId
	local key = STORE.GetKey(userId)
	local fake = FakeDataStoreUtil.new()
	fake:Plant(LEGACY_STORES.Characters.Name, LEGACY_STORES.Characters.GetKey(userId), LEGACY_SLOTS)
	fake:Plant(LEGACY_STORES.Assets.Name, LEGACY_STORES.Assets.GetKey(userId), LEGACY_ASSETS)
	fake:Plant(LEGACY_STORES.Credits.Name, LEGACY_STORES.Credits.GetKey(userId), LEGACY_CREDITS)
	fake:Plant(LEGACY_STORES.Apartment.Name, LEGACY_STORES.Apartment.GetKey(userId), LEGACY_APARTMENT)
	fake:Plant(LEGACY_STORES.Codes.Name, LEGACY_STORES.Codes.GetKey(userId), LEGACY_CODES)

	-- the first visit: a new save, with what the old stores held in place of what it starts out with
	start(destroyCallbacks, fake)
	local session = awaitSession(player)
	local save = session.Save
	assert(LegacyImportService.IsInitialized, `the legacy import service isn't initialized`)
	local importVersion = LegacyImportService.Version
	assert(importVersion >= 1, `the game has no importer, this spec is out of date`)
	assert(save.LegacyImportVersion == importVersion, `the first save wasn't marked with the import it had`)
	-- the slots of the old place take the place of the ones a new player is dealt, in the order they were kept
	assert(#save.Characters == #LEGACY_SLOT_IDS, `a player who came over with two slots has {#save.Characters}`)
	for index, character in save.Characters do
		assert(
			LegacyConvert.getIfConverted(character) and character.Id == `legacy_{LEGACY_SLOT_IDS[index]}`,
			`slot {index} isn't the one the old place kept there`
		)
		-- what was bought is worn + held, the list of what the player had says it's theirs
		assert(#character.Powers == 2, `slot {index} holds {#character.Powers} powers`)
		local isHairWorn = false
		for _, item in character.Identities.Main.Appearance.Items do
			isHairWorn = isHairWorn or item.DefinitionId == LEGACY_ITEM_IDS[1]
		end
		assert(isHairWorn, `slot {index} lost the hair its player bought`)
	end
	assert(save.Characters[1].Identities.Main.Profile.Name == HERO_NAME, `the hero of the first slot lost its name`)
	assert(save.Characters[2].Identities.Main.Profile.Name == "", `a hero without a name was given one`)
	assert(save.ActiveCharacterId == save.Characters[1].Id, `the first character isn't the active one`)
	assert(
		SpecUtil.getIfEqual(save.Balances, {
			Credits = LEGACY_CREDITS,
			Gems = ProductDefinition.STARTING_BALANCES.Gems,
		}),
		`the old balance is off`
	)
	-- what only this game keeps is in a section of its own
	assert(
		SpecUtil.getIfEqual(save.SHL3, {
			OwnedItemIds = LEGACY_ITEM_IDS,
			OwnedPowerIds = LEGACY_POWER_IDS,
			ApartmentTier = LEGACY_APARTMENT_TIER,
			RedeemedCodeIds = LEGACY_CODE_IDS,
		}),
		`the section of the game didn't take what the old place held`
	)
	assert(countLegacyReads(fake) == 5, `the old stores were asked {countLegacyReads(fake)} times`)
	-- a menu of this game shelters, whoever joins is in one before their client can say so
	assert(session.ActiveIdentityKey == "Main" and session.IsInMenu, `the session didn't start out fresh`)
	assert(
		AttributeDefinition.get(player, AttributeDefinition.ActiveCharacterId) == save.ActiveCharacterId,
		`the player wasn't told their active character`
	)
	local held = fake:Peek(STORE.Name, key) :: any
	assert(type(held) == "table" and type(held.Lock) == "table", `the save of a session isn't locked`)

	-- an update is with the data service by the time it's made
	local nextCharacterId = save.Characters[2].Id
	update(player, function(t: PlayerSave): PlayerSave?
		t.ActiveCharacterId = nextCharacterId
		-- the section is written through the same update as the rest of the save
		local section = t.SHL3
		assert(section, `a save of the game has no section`)
		section.ApartmentTier = 1
		table.insert(section.RedeemedCodeIds, "a-code")
		return t
	end)
	save = awaitSession(player).Save
	assert(save.ActiveCharacterId == nextCharacterId, `the session didn't follow its update`)
	assert(
		SpecUtil.getIfEqual(save.SHL3, {
			OwnedItemIds = LEGACY_ITEM_IDS,
			OwnedPowerIds = LEGACY_POWER_IDS,
			ApartmentTier = 1,
			RedeemedCodeIds = { LEGACY_CODE_IDS[1], "a-code" },
		}),
		`the section didn't follow its update`
	)
	-- what isn't a section of this game's doesn't get into its save
	assert(SessionService.IsInitialized, `the session service isn't initialized`)
	local widenedRes = SessionService:Update(player, function(t: PlayerSave): PlayerSave?
		(t :: any).SHL1 = {}
		return t
	end)
	assert(widenedRes.IsErr, `the section of another game was saved`)
	assert(
		AttributeDefinition.get(player, AttributeDefinition.ActiveCharacterId) == nextCharacterId,
		`the player wasn't told about the update`
	)

	-- the server closes: the change is written + the save is let go of, marked with the import it had
	stop(destroyCallbacks)
	local closed = fake:Peek(STORE.Name, key) :: any
	assert(closed.Lock == nil, `the save is still locked after the server closed`)
	assert(closed.Data.ActiveCharacterId == nextCharacterId, `the change wasn't written as the server closed`)
	assert(closed.Data.SHL3.ApartmentTier == 1, `the section wasn't written as the server closed`)
	assert(closed.Data.LegacyImportVersion == importVersion, `the save was written without its import version`)

	-- the second visit: the save comes back the way it was left. the old stores aren't asked again, what they hold
	-- by now is never taken
	fake:Plant(LEGACY_STORES.Credits.Name, LEGACY_STORES.Credits.GetKey(userId), LEGACY_CREDITS * 100)
	start(destroyCallbacks, fake)
	session = awaitSession(player)
	assert(SpecUtil.getIfEqual(session.Save, save), `the save didn't come back the way it was left`)
	assert(countLegacyReads(fake) == 5, `the second visit asked the old stores again`)
end
-- Class
return {
	Walk = SpecUtil.newScenario(function()
		local destroyCallbacks: { () -> () } = {}
		local success, msg = pcall(walk :: any, destroyCallbacks)
		stop(destroyCallbacks)
		if not success then
			error(msg, 0)
		end
	end),

	-- the section is what the importer of the game hands its patch to. it takes no player + no service: a save + a
	-- patch go in, the save comes out
	Section = SpecUtil.newScenario(function()
		local fresh = STORE.Default()
		local other = STORE.Default()
		local patch: SavePatch = {
			Characters = other.Characters,
			ActiveCharacterId = other.Characters[2].Id,
			Balances = { Credits = 7, Gems = 0 },
			SHL3 = {
				OwnedItemIds = { "an-item" },
				OwnedPowerIds = { "a-power" },
				ApartmentTier = 2,
			},
		}
		local isPatch, patchMsg = SessionSection.Patch(patch)
		assert(isPatch, `a patch of the game was turned down: {tostring(patchMsg)}`)
		local save = TableUtil.deepCopy(fresh)
		SessionSection.Import(save, patch)
		assert(save.Characters[1].Id == other.Characters[1].Id, `the characters didn't come over`)
		assert(save.ActiveCharacterId == other.Characters[2].Id, `the active character didn't come over`)
		assert(SpecUtil.getIfEqual(save.Balances, { Credits = 7, Gems = 0 }), `the balances didn't come over`)
		-- a field of the section that the patch doesn't hold stays as it was
		assert(
			SpecUtil.getIfEqual(save.SHL3, {
				OwnedItemIds = { "an-item" },
				OwnedPowerIds = { "a-power" },
				ApartmentTier = 2,
				RedeemedCodeIds = {},
			}),
			`the section didn't come over`
		)
		-- what a client is told its player has is what the save holds, by the lists themselves
		local owned = assert(SessionSection.GetOwned, `the section doesn't say what's owned`)(save)
		assert(
			owned.ItemIds == (save.SHL3 :: any).OwnedItemIds and owned.PowerIds == (save.SHL3 :: any).OwnedPowerIds,
			`what's owned isn't read off the save`
		)
		assert(
			save.LegacyImportVersion == fresh.LegacyImportVersion,
			`the section marked the save, that's the session's`
		)
		local isSave, saveMsg = STORE.Validator(save)
		assert(isSave, `what came out isn't a save: {tostring(saveMsg)}`)

		-- a patch that holds nothing leaves the save as it starts out
		local untouched = TableUtil.deepCopy(fresh)
		SessionSection.Import(untouched, {})
		assert(SpecUtil.getIfEqual(untouched, fresh), `a patch of nothing changed the save`)

		-- only what the game keeps is taken from its importer
		local refused: { [string]: unknown } = {
			["a patch with what only another game keeps"] = { Inventory = { FurnitureIds = {}, ThemeIds = {} } },
			["a patch with the section of another game"] = { SHL1 = {} },
			["a patch with a field its section doesn't have"] = { SHL3 = { Rank = 1 } },
			["a patch with a flat below the ground"] = { SHL3 = { ApartmentTier = -1 } },
			["a text"] = "patch",
		}
		for name, value in refused do
			assert(not SessionSection.Patch(value), `{name} was taken`)
		end
	end),
}
