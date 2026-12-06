--!strict
-- Packages
local IndexUtil = require("@game/ReplicatedStorage/Packages/IndexUtil")
local TableUtil = require("@game/ReplicatedStorage/Packages/TableUtil")
-- Modules
local AttributeDefinition = require("@game/ReplicatedStorage/Shared/Definition/Attribute")
local AvatarService = require("@game/ServerScriptService/Server/Service/Avatar")
local CharacterConstructor = require("@game/ReplicatedStorage/Shared/Constructor/Character")
local CharacterService = require("@game/ServerScriptService/Server/Service/Character")
local DataService = require("@game/ServerScriptService/Server/Service/Data")
local FakeDataStoreUtil = require("@game/ServerScriptService/Server/Util/FakeDataStore")
local FurnitureDefinition = require("@game/ReplicatedStorage/Shared/Definition/Furniture")
local ItemAppearanceDefinition = require("@game/ReplicatedStorage/Shared/Definition/Appearance/Item")
local LegacyImportService = require("@game/ServerScriptService/Server/Service/LegacyImport")
local LegacyStoreDefinition = require("@game/ServerScriptService/Server/Definition/LegacyStore")
local NetworkService = require("@game/ServerScriptService/Server/Service/Network")
local ProductDefinition = require("@game/ReplicatedStorage/Shared/Definition/Product")
local RemoteDefinition = require("@game/ReplicatedStorage/Shared/Definition/Remote")
local Request = require("@game/ServerScriptService/Server/Service/Harness/Request")
local SessionSection = require("@game/ServerScriptService/Server/Service/Session/SHL2")
local SessionService = require("@game/ServerScriptService/Server/Service/Session")
local SpecUtil = require("@game/ServerScriptService/Server/Util/Spec")
local StoreDefinition = require("@game/ServerScriptService/Server/Definition/Store")
local ThemeDefinition = require("@game/ReplicatedStorage/Shared/Definition/Theme")
-- Types
local CharacterType = require("@game/ReplicatedStorage/Shared/Type/Character")
local LegacyImportType = require("@game/ServerScriptService/Server/Type/LegacyImport")
local SaveType = require("@game/ServerScriptService/Server/Type/Save")
type Character = CharacterType.Character
type PlayerSave = SaveType.PlayerSave
type SavePatch = LegacyImportType.SavePatch
type Session = SessionService.Session
type FakeDataStoreService = FakeDataStoreUtil.FakeDataStoreService
type ReadOnlyStore<V> = StoreDefinition.ReadOnlyStore<V>
-- Constants
local STORE = StoreDefinition.Player
-- a session takes a player + the server has no way to make one up, so the walk waits for whoever play-tests
local PLAYER_TIMEOUT = 30
local SESSION_TIMEOUT = 30
-- the data service writes what changed every 30 seconds
local AUTOSAVE_TIMEOUT = 45
-- what the old stores hold of the player before their first visit
local SLOT_IDS = table.freeze({ "slot-1", "slot-2", "slot-3" })
local LAST_SLOT_INDEX = 2
local LAST_SLOT_NAME = "Snow Sister"
local CREDITS = 1234
local DAILY_REWARD_AT = 1700000000
-- the 12 numbers of a CFrame the way a piece of a base was stored
local PIECE_COMPONENTS = table.freeze({ 0, 5, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 })
-- References
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local StarterSuits = IndexUtil.waitForPath("game/ServerScriptService/Data/legacy/starter-suits") :: Folder
-- Global Variables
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

local function startCharacters(destroyCallbacks: { () -> () })
	assert(not AvatarService.IsInitialized, `the avatar service is already initialized`)
	table.insert(destroyCallbacks, AvatarService.init())
	assert(not CharacterService.IsInitialized, `the character service is already initialized`)
	table.insert(destroyCallbacks, CharacterService.init())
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

-- yields. what the key of the player holds, once it holds what's waited for
local function awaitStored(
	fake: FakeDataStoreService,
	key: string,
	timeout: number,
	problem: string,
	getIfDone: (envelope: any) -> boolean
): any
	local startTime = os.clock()
	while true do
		local envelope = fake:Peek(STORE.Name, key) :: any
		if type(envelope) == "table" and getIfDone(envelope) then
			return envelope
		end
		assert(os.clock() - startTime < timeout, problem)
		task.wait()
	end
end

local function getIds(characters: { Character }): { string }
	local out: { string } = {}
	for index, character in characters do
		out[index] = character.Id
	end
	return out
end

-- yields. one player, from before their first visit to their second. it's a single walk because the server has a
-- single player to walk it with. where it stops short: a load that fails ends in a kick + a save is let go of as its
-- player leaves, either one costs the play-test its only player + studio closes a server the last player left
-- before the rest of the specs are through. the data service is held to both without a player, see its spec
local function walk(destroyCallbacks: { () -> () })
	local player = awaitPlayer()
	local userId = player.UserId
	local key = STORE.GetKey(userId)
	local fake = FakeDataStoreUtil.new()
	local function plant<V>(store: ReadOnlyStore<V>, value: unknown)
		fake:Plant(store.Name, store.GetKey(userId), value)
	end

	local furniture = FurnitureDefinition.list()[1]
	local artifact = ItemAppearanceDefinition.list("costume", "artifacts")[1]
	local theme: ThemeDefinition.ThemeDefinition? = nil
	for _, definition in ThemeDefinition.list() do
		if definition.Id ~= ThemeDefinition.DEFAULT_ID then
			theme = definition
			break
		end
	end
	assert(furniture and artifact and theme, `the game is short of furniture, artifacts or themes`)
	local slots: { unknown } = {}
	for index, id in SLOT_IDS do
		local module = StarterSuits:FindFirstChild(`Suit{index}`)
		assert(module and module:IsA("ModuleScript"), `no starter suit {index}`)
		-- required by instance, rojo turns each json into a module
		local suit = require(module) :: any
		slots[index] = { id, suit[1], suit[2] }
	end
	plant(LegacyStoreDefinition.Characters, HttpService:JSONEncode(slots))
	plant(LegacyStoreDefinition.LastCharacterId, SLOT_IDS[LAST_SLOT_INDEX])
	plant(LegacyStoreDefinition.Credits, CREDITS + 0.9)
	plant(LegacyStoreDefinition.Gems, -5)
	-- the mask is the one thing that wasn't left showing under it
	plant(LegacyStoreDefinition.WornArtifact, { artifact.Name :: any, true, false, true, true })
	plant(LegacyStoreDefinition.Furniture, { furniture.Name, theme.Name })
	plant(
		LegacyStoreDefinition.BaseLayout,
		HttpService:JSONEncode({ theme.Name :: any, "a title", { 1 :: any, furniture.Name, PIECE_COMPONENTS } })
	)
	plant(LegacyStoreDefinition.Tutorial, false)
	plant(LegacyStoreDefinition.DailyReward, DAILY_REWARD_AT)

	-- the first visit: a new save, with what the old stores held in place of what it starts out with
	start(destroyCallbacks, fake)
	local session = awaitSession(player)
	local save = session.Save
	assert(LegacyImportService.IsInitialized, `the legacy import service isn't initialized`)
	local importVersion = LegacyImportService.Version
	assert(importVersion >= 1, `the game has no importer, this spec is out of date`)
	assert(save.LegacyImportVersion == importVersion, `the first save wasn't marked with the import it had`)
	assert(SpecUtil.getIfEqual(getIds(save.Characters), SLOT_IDS), `the old slots didn't make it into the save`)
	assert(save.ActiveCharacterId == SLOT_IDS[LAST_SLOT_INDEX], `the slot that was played last isn't the active one`)
	local appearance = save.Characters[LAST_SLOT_INDEX].Identities.Main.Appearance
	assert(
		save.Characters[LAST_SLOT_INDEX].Identities.Main.Profile.Name == LAST_SLOT_NAME,
		`the name of the hero didn't make it through the filter`
	)
	assert(appearance.Items[#appearance.Items].DefinitionId == artifact.Id, `the hero doesn't wear the artifact`)
	assert(SpecUtil.getIfEqual(appearance.HiddenTags, { "Mask" }), `the artifact hides the wrong items`)
	assert(SpecUtil.getIfEqual(save.Balances, { Credits = CREDITS, Gems = 0 }), `the old balances are off`)
	local inventory, layout = save.Inventory, save.BaseLayout
	assert(inventory and layout, `the save has no base`)
	assert(table.find(inventory.FurnitureIds, furniture.Id), `the old furniture isn't owned`)
	assert(layout.ThemeId == theme.Id and #layout.Furniture == 1, `the old base is off`)
	assert(not save.IsTutorialEnabled and save.LastDailyRewardAt == DAILY_REWARD_AT, `the old settings are off`)
	assert(session.ActiveIdentityKey == "Main" and not session.IsInMenu, `the session didn't start out fresh`)
	assert(
		AttributeDefinition.get(player, AttributeDefinition.ActiveCharacterId) == save.ActiveCharacterId,
		`the player wasn't told their active character`
	)
	local held = fake:Peek(STORE.Name, key) :: any
	assert(type(held) == "table" and type(held.Lock) == "table", `the save of a session isn't locked`)
	assert(held.Data == nil, `the save was written before the autosave got to it`)

	-- an update is with the data service by the time it's made, the autosave writes it without letting go of it
	local isApartmentLocked = not save.IsApartmentLocked
	update(player, function(t: PlayerSave): PlayerSave?
		t.IsApartmentLocked = isApartmentLocked
		return t
	end)
	assert(awaitSession(player).Save.IsApartmentLocked == isApartmentLocked, `the session didn't follow its update`)
	assert(
		AttributeDefinition.get(player, AttributeDefinition.IsApartmentLocked) == isApartmentLocked,
		`the player wasn't told about the update`
	)
	local saved = awaitStored(fake, key, AUTOSAVE_TIMEOUT, `the autosave never wrote the save`, function(envelope: any)
		return envelope.Data ~= nil
	end)
	assert(type(saved.Lock) == "table", `the autosave let go of the save`)
	assert(
		saved.Data.IsApartmentLocked == isApartmentLocked and saved.Data.LegacyImportVersion == importVersion,
		`the autosave wrote less than the session holds`
	)

	-- the server closes: the last change is written + the save is let go of
	update(player, function(t: PlayerSave): PlayerSave?
		t.IsTutorialEnabled = true
		return t
	end)
	save = awaitSession(player).Save
	stop(destroyCallbacks)
	local closed = fake:Peek(STORE.Name, key) :: any
	assert(closed.Lock == nil, `the save is still locked after the server closed`)
	assert(closed.Data.IsTutorialEnabled == true, `the last change wasn't written as the server closed`)

	-- the second visit: the save comes back the way it was left + the old stores aren't asked again, they'd hand out
	-- the same thing on top of whatever the player did since
	plant(LegacyStoreDefinition.Credits, CREDITS * 100)
	local callCount = #fake:GetCalls()
	start(destroyCallbacks, fake)
	session = awaitSession(player)
	assert(SpecUtil.getIfEqual(session.Save, save), `the save didn't come back the way it was left`)
	local calls = fake:GetCalls()
	for index = callCount + 1, #calls do
		assert(calls[index].StoreName == STORE.Name, `"{calls[index].StoreName}" was asked for a second import`)
	end

	-- the third visit, of a save that's behind the importer: one from before the game had it, or from before it was
	-- fixed. it's due the pass it didn't have, whatever was done with it since
	stop(destroyCallbacks)
	local behind = fake:Peek(STORE.Name, key) :: any
	assert(behind.Data.LegacyImportVersion == importVersion, `the save was let go of without its import version`)
	behind.Data.LegacyImportVersion = importVersion - 1
	fake:Plant(STORE.Name, key, behind)
	start(destroyCallbacks, fake)
	session = awaitSession(player)
	assert(session.Save.LegacyImportVersion == importVersion, `a save behind the importer wasn't caught up with it`)
	assert(session.Save.Balances.Credits == CREDITS * 100, `the pass a save was due didn't bring over the old stores`)
end
-- Class
return {
	ExtraSuits = SpecUtil.newScenario(function()
		local destroyCallbacks: { () -> () } = {}
		local success, problem = pcall(function()
			local player = awaitPlayer()
			local fake = FakeDataStoreUtil.new()
			local save = TableUtil.deepCopy(STORE.Default())
			save.LegacyImportVersion = 1
			save.Balances = { Credits = 907, Gems = 32 }
			save.AppliedPatches = { ["conversion/shl2-optional-faces-v1"] = true }
			save.Characters = {}
			local slots: { unknown } = {}
			for index = 1, 23 do
				local id = `session-extra-{index}`
				local identity: { any } = { { {} :: any, "Neutral", id, "None", "None" }, { "", "" }, "Pastel brown" }
				slots[index] = { id :: any, identity, identity }
				if index <= 20 then
					local character = TableUtil.deepCopy(CharacterConstructor.new())
					character.Id = id
					character.Identities.Main.Profile.Name = "a current edit"
					table.insert(save.Characters, character)
				end
			end
			save.ActiveCharacterId = save.Characters[2].Id
			local encoded = StoreDefinition.encode(STORE, save)
			assert(encoded.IsOk, `the extra-suit fixture wasn't encoded`)
			fake:Plant(STORE.Name, STORE.GetKey(player.UserId), { Data = encoded.Value })
			fake:Plant(
				LegacyStoreDefinition.Characters.Name,
				LegacyStoreDefinition.Characters.GetKey(player.UserId),
				HttpService:JSONEncode(slots)
			)
			start(destroyCallbacks, fake)
			local recovered = awaitSession(player).Save
			assert(
				#recovered.Characters == 23 and recovered.ActiveCharacterId == save.ActiveCharacterId,
				`repair lost extra suits or changed the current selection`
			)
			assert(SpecUtil.getIfEqual(recovered.Balances, save.Balances), `repair reimported balances`)
			for index = 1, 20 do
				assert(
					SpecUtil.getIfEqual(recovered.Characters[index], save.Characters[index]),
					`repair changed existing slot {index}`
				)
			end
			startCharacters(destroyCallbacks)
			assert(#awaitSession(player).Save.Characters == 23, `the character service truncated extra suits`)
			local edited = TableUtil.deepCopy(recovered.Characters[23])
			table.insert(
				edited.Identities.Main.Appearance.Items,
				{ DefinitionId = "cosmetics_eyes_neutral", TextureGroups = {} }
			)
			local saved = Request.invoke(player, RemoteDefinition.SaveCharacter, edited)
			assert(saved.IsOk, `an existing extra suit couldn't be saved: {tostring(saved.Value)}`)
			assert(
				Request.invoke(player, RemoteDefinition.SelectCharacter, edited.Id).IsOk,
				`an existing extra suit couldn't be selected`
			)
			assert(awaitSession(player).Save.ActiveCharacterId == edited.Id, `the extra suit wasn't active`)
			local forged = TableUtil.deepCopy(edited)
			forged.Id = "a-new-excess-slot"
			local refused = Request.invoke(player, RemoteDefinition.SaveCharacter, forged)
			assert(refused.IsErr and refused.Value == "no slot holds the character", `a client created an excess slot`)
			local expected = awaitSession(player).Save
			assert(#expected.Characters == 23, `saving an existing slot created another one`)
			stop(destroyCallbacks)
			local callsBefore = #fake:GetCalls()
			start(destroyCallbacks, fake)
			assert(
				SpecUtil.getIfEqual(awaitSession(player).Save, expected),
				`rejoining lost the recovered suit, its edit or selection`
			)
			for index = callsBefore + 1, #fake:GetCalls() do
				assert(fake:GetCalls()[index].StoreName == STORE.Name, `completed recovery read old stores again`)
			end
			-- normal slot grants still stop at their entitlement limit
			update(player, function(draft: PlayerSave): PlayerSave
				draft.Characters = { draft.Characters[1] }
				draft.ActiveCharacterId = draft.Characters[1].Id
				return draft
			end)
			startCharacters(destroyCallbacks)
			assert(
				#awaitSession(player).Save.Characters == ProductDefinition.getCharacterSlotCount({}),
				`ordinary slots exceeded their entitlement`
			)
			assert(SessionService.IsInitialized, `the session service isn't initialized`)
			assert(
				SessionService:SetPassEntitlements(player, { "ExtraCharacterSlots" }).IsOk,
				`the slot entitlement wasn't granted`
			)
			task.wait()
			assert(
				#awaitSession(player).Save.Characters
					== ProductDefinition.getCharacterSlotCount({ "ExtraCharacterSlots" }),
				`the slot pass granted excess slots`
			)
		end)
		stop(destroyCallbacks)
		assert(success, tostring(problem))
	end),

	-- the old saved document is repaired before a session is visible, and the completion marker survives a rejoin
	Repair = SpecUtil.newScenario(function()
		local destroyCallbacks: { () -> () } = {}
		local success, problem = pcall(function()
			local player = awaitPlayer()
			local userId = player.UserId
			local fake = FakeDataStoreUtil.new()
			local save = TableUtil.deepCopy(STORE.Default())
			local character = TableUtil.deepCopy(CharacterConstructor.new())
			character.Id = "session-repair-fixture"
			local eye = { DefinitionId = "cosmetics_eyes_neutral", TextureGroups = {} }
			table.insert(character.Identities.Main.Appearance.Items, eye)
			save.Characters = { character }
			save.ActiveCharacterId = character.Id
			save.LegacyImportVersion = 1
			save.Balances = { Credits = 945, Gems = 23 }
			local encoded = StoreDefinition.encode(STORE, save)
			assert(encoded.IsOk, `the repair fixture wasn't encoded`)
			local old = TableUtil.deepCopy(encoded.Value :: { [string]: any })
			old.Version = 4
			old.AppliedPatches = nil
			fake:Plant(STORE.Name, STORE.GetKey(userId), { Data = old })
			local identity: { any } = {
				{ {} :: any, "Neutral", character.Id, "None", "None" },
				{ "", "" },
				"Pastel brown",
			}
			fake:Plant(
				LegacyStoreDefinition.Characters.Name,
				LegacyStoreDefinition.Characters.GetKey(userId),
				HttpService:JSONEncode({ { character.Id :: any, identity, identity } })
			)
			start(destroyCallbacks, fake)
			local repaired = awaitSession(player).Save
			assert(#repaired.Characters[1].Identities.Main.Appearance.Items == 0, `the session exposed an unwanted eye`)
			assert(SpecUtil.getIfEqual(repaired.Balances, save.Balances), `repair reimported the old balances`)
			assert(
				repaired.ActiveCharacterId == save.ActiveCharacterId and repaired.LegacyImportVersion == 1,
				`repair changed the active slot or import pass`
			)
			assert(
				repaired.AppliedPatches and repaired.AppliedPatches["conversion/shl2-optional-faces-v1"],
				`repair wasn't recorded`
			)
			-- choosing neutral after this repair is an intentional edit and must survive every subsequent join
			local edited = update(player, function(draft: PlayerSave): PlayerSave
				table.insert(draft.Characters[1].Identities.Main.Appearance.Items, eye)
				return draft
			end)
			stop(destroyCallbacks)
			local callsBefore = #fake:GetCalls()
			start(destroyCallbacks, fake)
			assert(
				SpecUtil.getIfEqual(awaitSession(player).Save, edited),
				`the rejoin lost the later neutral face edit`
			)
			for index = callsBefore + 1, #fake:GetCalls() do
				assert(
					fake:GetCalls()[index].StoreName == STORE.Name,
					`a completed repair read the legacy stores again`
				)
			end
		end)
		stop(destroyCallbacks)
		assert(success, tostring(problem))
	end),

	Walk = SpecUtil.newScenario(function()
		local destroyCallbacks: { () -> () } = {}
		local success, msg = pcall(walk :: any, destroyCallbacks)
		stop(destroyCallbacks)
		if not success then
			error(msg, 0)
		end
	end),

	-- what the game before this one left a player gets into their save through the section of the game. it takes no
	-- player + no service: a save + a patch go in, the save comes out
	Section = SpecUtil.newScenario(function()
		local furniture = FurnitureDefinition.list()[1]
		assert(furniture, `the game has no furniture`)
		local fresh = STORE.Default()
		local other = STORE.Default()
		assert(other.Inventory, `a new save has no inventory`)
		local inventory = TableUtil.deepCopy(other.Inventory)
		table.insert(inventory.FurnitureIds, furniture.Id)
		local patch: SavePatch = {
			Characters = other.Characters,
			ActiveCharacterId = other.Characters[2].Id,
			Balances = { Credits = CREDITS, Gems = 3 },
			Inventory = inventory,
			BaseLayout = other.BaseLayout,
			IsTutorialEnabled = not fresh.IsTutorialEnabled,
			LastDailyRewardAt = DAILY_REWARD_AT,
		}
		local isPatch, patchMsg = SessionSection.Patch(patch)
		assert(isPatch, `a patch of the game was turned down: {tostring(patchMsg)}`)
		local save = TableUtil.deepCopy(fresh)
		SessionSection.Import(save, patch)
		assert(
			SpecUtil.getIfEqual(getIds(save.Characters), getIds(other.Characters)),
			`the characters didn't come over`
		)
		assert(save.ActiveCharacterId == other.Characters[2].Id, `the active character didn't come over`)
		assert(SpecUtil.getIfEqual(save.Balances, { Credits = CREDITS, Gems = 3 }), `the balances didn't come over`)
		assert(
			save.Inventory and table.find(save.Inventory.FurnitureIds, furniture.Id),
			`the furniture didn't come over`
		)
		assert(save.IsTutorialEnabled ~= fresh.IsTutorialEnabled, `the tutorial setting didn't come over`)
		assert(save.LastDailyRewardAt == DAILY_REWARD_AT, `the daily reward didn't come over`)
		assert(save.IsApartmentLocked == fresh.IsApartmentLocked, `what no patch holds was changed`)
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
			["a patch with the section of another game"] = { SHL3 = {} },
			["a patch with a field no game has"] = { Rank = 1 },
			["a patch with a daily reward before time began"] = { LastDailyRewardAt = -1 },
			["a text"] = "patch",
		}
		for name, value in refused do
			assert(not SessionSection.Patch(value), `{name} was taken`)
		end
	end),
}
