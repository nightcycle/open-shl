--!strict
-- Services
local Players = game:GetService("Players")
-- Packages
local TableUtil = require("@game/ReplicatedStorage/Packages/TableUtil")
-- Modules
local AvatarService = require("@game/ServerScriptService/Server/Service/Avatar")
local CharacterEditorDefinition = require("@game/ReplicatedStorage/Shared/Definition/CharacterEditor")
local CharacterService = require("@game/ServerScriptService/Server/Service/Character")
local DataService = require("@game/ServerScriptService/Server/Service/Data")
local FakeDataStoreUtil = require("@game/ServerScriptService/Server/Util/FakeDataStore")
local GameDefinition = require("@game/ReplicatedStorage/Shared/Definition/Game")
local LegacyImportService = require("@game/ServerScriptService/Server/Service/LegacyImport")
local NetworkService = require("@game/ServerScriptService/Server/Service/Network")
local RemoteDefinition = require("@game/ReplicatedStorage/Shared/Definition/Remote")
local Request = require("@game/ServerScriptService/Server/Service/Harness/Request")
local SessionService = require("@game/ServerScriptService/Server/Service/Session")
local SpecUtil = require("@game/ServerScriptService/Server/Util/Spec")
local StoreDefinition = require("@game/ServerScriptService/Server/Definition/Store")
local TextFilterUtil = require("@game/ServerScriptService/Server/Util/TextFilter")
-- Types
local CharacterType = require("@game/ReplicatedStorage/Shared/Type/Character")
local SaveType = require("@game/ServerScriptService/Server/Type/Save")
type Character = CharacterType.Character
type IdentityKey = CharacterType.IdentityKey
type FakeDataStoreService = FakeDataStoreUtil.FakeDataStoreService
type PlayerSave = SaveType.PlayerSave
-- Constants
local STORE = StoreDefinition.Player
-- a session takes a player + the server has no way to make one up, so the scenario waits for whoever play-tests
local PLAYER_TIMEOUT = 30
local SESSION_TIMEOUT = 30
local MAX_NAME_LENGTH = CharacterEditorDefinition.MAX_NAME_LENGTH
local NAME_DEFAULTS = CharacterEditorDefinition.NAME_DEFAULTS
-- what two slots of the player hold from an earlier visit, + what the filter makes of each by now. studio's filter
-- takes nothing out of a text, so it's told what to answer
local PLAYED_NAME = "a played name of before"
local PLAYED_FILTERED_NAME = "a played name of ######"
local PLAYED_SECRET_NAME = "a secret name of before"
local PLAYED_SECRET_FILTERED_NAME = "#######################"
local SHELVED_NAME = "a shelved name of before"
local SHELVED_FILTERED_NAME = "a shelved name of ######"
local RENTED_FILTERED_NAME = "a rented name of ######"
-- Variables
-- References
-- Private Functions
-- yields
local function awaitPlayer(): Player
	local startTime = os.clock()
	while #Players:GetPlayers() == 0 do
		assert(os.clock() - startTime < PLAYER_TIMEOUT, `nobody joined, a session is only tested in a play-test`)
		task.wait()
	end
	return Players:GetPlayers()[1]
end

-- yields. a load that fails ends in a kick, so a player who's gone is a session that isn't coming
local function awaitSave(player: Player): PlayerSave
	local startTime = os.clock()
	while true do
		assert(SessionService.IsInitialized, `the session service isn't initialized`)
		local sessionOpt = SessionService:Get(player)
		if sessionOpt.IsSome then
			return sessionOpt.Value.Save
		end
		assert(player.Parent ~= nil, `{player.Name} was kicked instead of handed a session`)
		assert(os.clock() - startTime < SESSION_TIMEOUT, `{player.Name} wasn't handed a session`)
		task.wait()
	end
end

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

local function startAvatar(): () -> ()
	assert(not AvatarService.IsInitialized, `the avatar service is already initialized`)
	return AvatarService.init()
end

local function startCharacter(): () -> ()
	assert(not CharacterService.IsInitialized, `the character service is already initialized`)
	return CharacterService.init()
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

local function getCharacter(save: PlayerSave, characterId: string): Character
	for _, character in save.Characters do
		if character.Id == characterId then
			return character
		end
	end
	error(`no slot holds "{characterId}"`)
end

local function getName(save: PlayerSave, characterId: string, identityKey: IdentityKey): string
	local identity = getCharacter(save, characterId).Identities[identityKey]
	assert(identity, `"{characterId}" has no {identityKey} identity`)
	return identity.Profile.Name
end

-- what the game makes up for an identity whose name is all gone, "" where it makes nothing up
local function getDefaultName(player: Player, identityKey: IdentityKey): string
	local default = if NAME_DEFAULTS then NAME_DEFAULTS[identityKey] else nil
	if not default then
		return ""
	end
	local name = string.format(default, player.Name)
	local cutOff = utf8.offset(name, MAX_NAME_LENGTH + 1)
	return if cutOff then string.sub(name, 1, cutOff - 1) else name
end

-- yields. one player who comes back to names the filter takes apart by now: whoever is played goes through it before
-- anybody hears of the session, whoever is shelved as they're taken out
local function walk(destroyCallbacks: { () -> () })
	local player = awaitPlayer()
	local userId = player.UserId
	local key = STORE.GetKey(userId)
	local fake = FakeDataStoreUtil.new()
	local save = TableUtil.deepCopy(STORE.Default())
	local played = save.Characters[1]
	-- a game that starts a player out with one slot is given another to shelve
	if not save.Characters[2] then
		local copy = TableUtil.deepCopy(played)
		copy.Id = "refilter-shelved"
		save.Characters[2] = copy
	end
	local shelved = save.Characters[2]
	local playedSecret = played.Identities.Secret
	assert(playedSecret, `a character of a new save has no secret identity`)
	save.ActiveCharacterId = played.Id
	played.Identities.Main.Profile.Name = PLAYED_NAME
	playedSecret.Profile.Name = PLAYED_SECRET_NAME
	shelved.Identities.Main.Profile.Name = SHELVED_NAME
	local encoded = StoreDefinition.encode(STORE, save)
	assert(encoded.IsOk, `the save wasn't encoded: {tostring(encoded.Value)}`)
	fake:Plant(STORE.Name, key, { Data = encoded.Value })
	TextFilterUtil.remember(PLAYED_NAME, userId, PLAYED_FILTERED_NAME)
	TextFilterUtil.remember(PLAYED_SECRET_NAME, userId, PLAYED_SECRET_FILTERED_NAME)
	TextFilterUtil.remember(SHELVED_NAME, userId, SHELVED_FILTERED_NAME)

	-- the visit starts: the character that's played reads the way the filter has it, a name that's all gone as one
	-- nobody wrote. whoever is shelved wasn't asked about, nobody reads them
	start(destroyCallbacks, fake)
	local loaded = awaitSave(player)
	assert(loaded.ActiveCharacterId == played.Id, `the save came back with another character played`)
	assert(getName(loaded, played.Id, "Main") == PLAYED_FILTERED_NAME, `the name that's played wasn't filtered again`)
	assert(
		getName(loaded, played.Id, "Secret") == getDefaultName(player, "Secret"),
		`a name the filter took all of is "{getName(loaded, played.Id, "Secret")}"`
	)
	assert(getName(loaded, shelved.Id, "Main") == SHELVED_NAME, `a name nobody reads was filtered again`)

	-- whoever is taken out goes through the filter on the way
	table.insert(destroyCallbacks, startAvatar())
	table.insert(destroyCallbacks, startCharacter())
	local selectRes = Request.invoke(player, RemoteDefinition.SelectCharacter, shelved.Id)
	assert(selectRes.IsOk, `the shelved character wasn't selected: {tostring(selectRes.Value)}`)
	local selected = awaitSave(player)
	assert(selected.ActiveCharacterId == shelved.Id, `the shelved character isn't played`)
	assert(
		getName(selected, shelved.Id, "Main") == SHELVED_FILTERED_NAME,
		`the name of whoever was taken out wasn't filtered again`
	)

	-- whoever is rented for is played from there, what their slot held as it was goes through the same
	if GameDefinition.FEATURES.Rent then
		local RentService = require("@game/ServerScriptService/Server/Service/Rent")
		assert(not RentService.IsInitialized, `the rent service is already initialized`)
		table.insert(destroyCallbacks, RentService.init())
		TextFilterUtil.remember(PLAYED_FILTERED_NAME, userId, RENTED_FILTERED_NAME)
		local rentRes = Request.invoke(player, RemoteDefinition.RentCharacter, getCharacter(selected, played.Id))
		assert(rentRes.IsOk, `the character wasn't rented: {tostring(rentRes.Value)}`)
		local rented = awaitSave(player)
		assert(rented.ActiveCharacterId == played.Id, `the rented character isn't played`)
		assert(
			getName(rented, played.Id, "Main") == RENTED_FILTERED_NAME,
			`the name of whoever was rented for wasn't filtered again`
		)
	end

	-- the server closes: what the filter made of the names is what the store holds from here
	local last = awaitSave(player)
	stop(destroyCallbacks)
	local closed = fake:Peek(STORE.Name, key) :: any
	assert(type(closed) == "table" and closed.Lock == nil, `the save is still locked after the server closed`)
	local storedRes = StoreDefinition.decode(STORE, closed.Data)
	assert(storedRes.IsOk, `what the store holds isn't a save: {tostring(storedRes.Value)}`)
	local stored = storedRes.Value
	for _, character in last.Characters do
		assert(
			getName(stored, character.Id, "Main") == getName(last, character.Id, "Main"),
			`the store holds a name of "{character.Id}" the filter has since taken apart`
		)
	end
	assert(
		getName(stored, played.Id, "Secret") == getDefaultName(player, "Secret"),
		`the store holds a name that's gone`
	)
end
-- Class
return SpecUtil.newScenario(function()
	local destroyCallbacks: { () -> () } = {}
	local success, problem = pcall(function()
		walk(destroyCallbacks)
	end)
	stop(destroyCallbacks)
	assert(success, tostring(problem))
end)
