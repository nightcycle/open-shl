--!strict
-- Services
local Players = game:GetService("Players")
-- Packages
local TableUtil = require("@game/ReplicatedStorage/Packages/TableUtil")
-- Modules
local AttributeDefinition = require("@game/ReplicatedStorage/Shared/Definition/Attribute")
local DataService = require("@game/ServerScriptService/Server/Service/Data")
local FakeDataStoreUtil = require("@game/ServerScriptService/Server/Util/FakeDataStore")
local LegacyConvert = require("@game/ServerScriptService/Server/Service/LegacyImport/SHL1/Convert")
local LegacyImportService = require("@game/ServerScriptService/Server/Service/LegacyImport")
local LegacyStoreDefinition = require("@game/ServerScriptService/Server/Definition/LegacyStore")
local NetworkService = require("@game/ServerScriptService/Server/Service/Network")
local ProductDefinition = require("@game/ReplicatedStorage/Shared/Definition/Product")
local SessionSection = require("@game/ServerScriptService/Server/Service/Session/SHL1")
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
local LEGACY_STORES = LegacyStoreDefinition.SHL1
-- what the old place holds of the player in the walk: nothing in its first row, a character in its second. made up
-- for the spec. the hero has a name, the secret identity none: that one is named after the account
local HERO_NAME = "Red Comet"
local LEGACY_ROW_INDEX = 2
local LEGACY_ROWS = `[null,[[["decal","Head2"],["name",""],["isRP",true],["SkinColor","Nougat"]],`
	.. `[["decal","Head2"],["Alignment","VILLAIN"],["tool","Katana"],["name","{HERO_NAME}"],["SkinColor","Nougat"]]]]`
local LEGACY_CREDITS = 120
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
	fake:Plant(LEGACY_STORES.Characters.Name, LEGACY_STORES.Characters.GetKey(userId), LEGACY_ROWS)
	fake:Plant(LEGACY_STORES.Currency.Name, LEGACY_STORES.Currency.GetKey(userId), LEGACY_CREDITS)
	fake:Plant(LEGACY_STORES.Group.Name, LEGACY_STORES.Group.GetKey(userId), true)

	-- the first visit: a new save, with what the old stores held in place of what it starts out with
	start(destroyCallbacks, fake)
	local session = awaitSession(player)
	local save = session.Save
	assert(LegacyImportService.IsInitialized, `the legacy import service isn't initialized`)
	local importVersion = LegacyImportService.Version
	assert(importVersion >= 1, `the game has no importer, this spec is out of date`)
	assert(save.LegacyImportVersion == importVersion, `the first save wasn't marked with the import it had`)
	assert(
		#save.Characters == ProductDefinition.getCharacterSlotCount({}),
		`a player who came over has {#save.Characters} characters`
	)
	-- every row the old place saved to is the slot of its number: the one that held a character has it, the others
	-- have nobody in them yet
	local legacyId = LegacyConvert.getId(LEGACY_ROW_INDEX)
	for index, character in save.Characters do
		local name = character.Identities.Main.Profile.Name
		if index == LEGACY_ROW_INDEX then
			assert(character.Id == legacyId and name == HERO_NAME, `the old character didn't make it into its slot`)
			local secret = character.Identities.Secret
			assert(
				secret and secret.Profile.Name == player.Name,
				`a secret identity without a name isn't its account's`
			)
			assert(#character.Powers == 1, `the tool of the old character isn't its power`)
		else
			assert(name == "", `slot {index} isn't empty`)
		end
	end
	assert(save.ActiveCharacterId == legacyId, `the character that came over isn't the active one`)
	assert(SpecUtil.getIfEqual(save.Balances, { Credits = LEGACY_CREDITS, Gems = 0 }), `the old balance is off`)
	-- what only this game keeps is in a section of its own: nothing is rented, the group was seen + the character
	-- that's out sat fights out
	assert(
		SpecUtil.getIfEqual(save.SHL1, { RentedItemIds = {}, IsGroupPerkGranted = true, IsPeaceful = true }),
		`the section of the game didn't take what the old place held`
	)
	assert(countLegacyReads(fake) == 3, `the old stores were asked {countLegacyReads(fake)} times`)
	-- a menu of this game shelters, whoever joins is in one before their client can say so. + nobody comes in as a
	-- hero: that's somebody a player turns into
	assert(session.ActiveIdentityKey == "Secret" and session.IsInMenu, `the session didn't start out fresh`)
	assert(
		AttributeDefinition.get(player, AttributeDefinition.ActiveCharacterId) == save.ActiveCharacterId,
		`the player wasn't told their active character`
	)
	local held = fake:Peek(STORE.Name, key) :: any
	assert(type(held) == "table" and type(held.Lock) == "table", `the save of a session isn't locked`)

	-- an update is with the data service by the time it's made
	local nextCharacterId = save.Characters[LEGACY_ROW_INDEX + 1].Id
	update(player, function(t: PlayerSave): PlayerSave?
		t.ActiveCharacterId = nextCharacterId
		-- the section is written through the same update as the rest of the save
		local section = t.SHL1
		assert(section, `a save of the game has no section`)
		section.IsPeaceful = false
		table.insert(section.RentedItemIds, "an-item")
		return t
	end)
	save = awaitSession(player).Save
	assert(save.ActiveCharacterId == nextCharacterId, `the session didn't follow its update`)
	assert(
		SpecUtil.getIfEqual(save.SHL1, { RentedItemIds = { "an-item" }, IsGroupPerkGranted = true, IsPeaceful = false }),
		`the section didn't follow its update`
	)
	-- what isn't a section of this game's doesn't get into its save
	assert(SessionService.IsInitialized, `the session service isn't initialized`)
	local widenedRes = SessionService:Update(player, function(t: PlayerSave): PlayerSave?
		(t :: any).SHL3 = {}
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
	assert(closed.Data.SHL1.IsPeaceful == false, `the section wasn't written as the server closed`)
	assert(closed.Data.LegacyImportVersion == importVersion, `the save was written without its import version`)

	-- the second visit: the save comes back the way it was left, but for what ended with the first one: nothing is
	-- rented any more. the old stores aren't asked again, what they hold by now is never taken
	fake:Plant(LEGACY_STORES.Currency.Name, LEGACY_STORES.Currency.GetKey(userId), LEGACY_CREDITS * 100)
	start(destroyCallbacks, fake)
	session = awaitSession(player)
	local left = TableUtil.deepCopy(save)
	assert(left.SHL1, `a save of the game has no section`)
	left.SHL1.RentedItemIds = {}
	assert(SpecUtil.getIfEqual(session.Save, left), `the save didn't come back the way it was left`)
	assert(
		AttributeDefinition.get(player, AttributeDefinition.RentedIds) == "",
		`the player is told of something rented on a visit that rented nothing`
	)
	assert(countLegacyReads(fake) == 3, `the second visit asked the old stores again`)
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
			SHL1 = {
				IsGroupPerkGranted = true,
				IsPeaceful = false,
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
			SpecUtil.getIfEqual(save.SHL1, { RentedItemIds = {}, IsGroupPerkGranted = true, IsPeaceful = false }),
			`the section didn't come over`
		)
		-- a flag the patch holds as off is taken as well: it's a value, not a hole
		local peaceful = TableUtil.deepCopy(fresh)
		assert(peaceful.SHL1, `a save of the game has no section`)
		peaceful.SHL1.IsPeaceful = true
		SessionSection.Import(peaceful, patch)
		assert(peaceful.SHL1.IsPeaceful == false, `a flag that's off in the patch didn't come over`)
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
			["a patch with the section of another game"] = { SHL3 = {} },
			["a patch with a field its section doesn't have"] = { SHL1 = { Rank = 1 } },
			["a patch with a flag that's a text"] = { SHL1 = { IsPeaceful = "yes" } },
			["a text"] = "patch",
		}
		for name, value in refused do
			assert(not SessionSection.Patch(value), `{name} was taken`)
		end
	end),
}
