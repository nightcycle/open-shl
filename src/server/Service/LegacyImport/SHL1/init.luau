--!strict
-- Services
local Players = game:GetService("Players")
-- Packages
local TypeUnionLib = require("@game/ReplicatedStorage/Packages/TypeUnionLib")
local Result = TypeUnionLib.Result
local Future = TypeUnionLib.Future
-- Modules
local CharacterEditorDefinition = require("@game/ReplicatedStorage/Shared/Definition/CharacterEditor")
local Convert = require("@self/Convert")
local DataService = require("@game/ServerScriptService/Server/Service/Data")
local FreezeUtil = require("@game/ReplicatedStorage/Shared/Util/Freeze")
local LegacyStoreDefinition = require("@game/ServerScriptService/Server/Definition/LegacyStore")
local StoreDefinition = require("@game/ServerScriptService/Server/Definition/Store")
local TextFilterUtil = require("@game/ServerScriptService/Server/Util/TextFilter")
-- Types
local CharacterType = require("@game/ReplicatedStorage/Shared/Type/Character")
local LegacyImportType = require("@game/ServerScriptService/Server/Type/LegacyImport")
type Result<V, E> = TypeUnionLib.Result<V, E>
type Option<V> = TypeUnionLib.Option<V>
type ReadOnlyStore<V> = StoreDefinition.ReadOnlyStore<V>
type Character = CharacterType.Character
type IdentityKey = CharacterType.IdentityKey
type SavePatch = LegacyImportType.SavePatch
type Importer = LegacyImportType.Importer
type Stored = Convert.Stored
type Report = Convert.Report
-- Constants
local STORES = LegacyStoreDefinition.SHL1
local FILTER_TIMEOUT = 5
local MAX_NAME_LENGTH = CharacterEditorDefinition.MAX_NAME_LENGTH
-- what an identity goes by when its name was left empty, the old creator made one up the same way
local NAME_DEFAULTS: { [IdentityKey]: string } = CharacterEditorDefinition.NAME_DEFAULTS or {}
-- Variables
-- References
-- Private Functions
-- yields
local function read(store: ReadOnlyStore<unknown>, userId: number): Result<Option<unknown>, string>
	if not DataService.IsInitialized then
		return Result.err(`the data service isn't initialized`)
	end
	return DataService:Read(store, userId)
end

-- yields. three reads, one after the other: everything is asked for before any of it is used. a store that can't be
-- reached ends the import, it's tried again from the start the next time the player joins
local function readStores(userId: number): Result<Stored, string>
	local charactersRes = read(STORES.Characters, userId)
	if charactersRes.IsErr then
		return charactersRes
	end
	local currencyRes = read(STORES.Currency, userId)
	if currencyRes.IsErr then
		return currencyRes
	end
	local groupRes = read(STORES.Group, userId)
	if groupRes.IsErr then
		return groupRes
	end
	return Result.ok({
		Characters = charactersRes.Value.Value,
		Currency = currencyRes.Value.Value,
		Group = groupRes.Value.Value,
	})
end

-- what didn't make it over is only ever said here, the old stores stay as they are for whoever looks into it. a line
-- is the code + how often: nothing a player saved is in it, + nobody it was saved by
local function report(tally: Report)
	local codes: { string } = {}
	for code in tally.Skips do
		table.insert(codes, code)
	end
	table.sort(codes)
	for _, code in codes do
		warn(`legacy import left out "{code}" x{tally.Skips[code]}`)
	end
end

local function clip(text: string, maxLength: number): string
	local cutOff = utf8.offset(text, maxLength + 1)
	return if cutOff then string.sub(text, 1, cutOff - 1) else text
end

-- yields. the old place stored a name the way it was typed + had it filtered whenever it was shown, so none of them
-- is taken over the way it was stored. only what came over is gone through: a slot nobody made a character in has
-- no name on purpose
local function filterNames(characters: { Character }, userId: number): Result<{ [string]: string }, string>
	local filteredTexts: { [string]: string } = {}
	for _, character in characters do
		if not Convert.getIfConverted(character) then
			continue
		end
		for _, identity in character.Identities do
			local text = if identity then identity.Profile.Name else ""
			if text == "" or filteredTexts[text] then
				continue
			end
			local f = Future.timeout(TextFilterUtil.filter(text, userId), FILTER_TIMEOUT)
			if f.IsCanceled then
				return Result.err(`the filter took too long`)
			end
			local textRes: Result<string, string> = f.Value
			if textRes.IsErr then
				return Result.err(textRes.Value)
			end
			filteredTexts[text] = textRes.Value
		end
	end
	return Result.ok(filteredTexts)
end

-- yields. the characters that came over under names that went through the filter. one that's left without a name
-- is given the one the game makes up for it out of the name of the account: a hero without a name is a slot nobody
-- made a character in, + its row would read as empty
local function nameCharacters(characters: { Character }, userId: number): Result<{ Character }, string>
	local filteredRes = filterNames(characters, userId)
	if filteredRes.IsErr then
		return Result.err(`the names of the old characters couldn't be filtered: {filteredRes.Value}`)
	end
	local filteredTexts = filteredRes.Value
	local player = Players:GetPlayerByUserId(userId)
	local out: { Character } = {}
	for index, character in characters do
		if not Convert.getIfConverted(character) then
			out[index] = character
			continue
		end
		local names: { [string]: string } = {}
		for identityKey, identity in character.Identities do
			if not identity then
				continue
			end
			local name = filteredTexts[identity.Profile.Name] or ""
			-- a name the filter blanked out reads as unset
			if string.match(name, "^#+$") then
				name = ""
			end
			local default = NAME_DEFAULTS[identityKey :: IdentityKey]
			if name == "" and default then
				-- whoever left meanwhile has no save here to write to either
				if not player then
					return Result.err(`the old characters couldn't be named: their player isn't here`)
				end
				name = clip(string.format(default, player.Name), MAX_NAME_LENGTH)
			end
			names[identityKey] = name
		end
		out[index] = FreezeUtil.delta(character, function(t: Character): Character
			for identityKey, identity in t.Identities do
				if identity then
					identity.Profile.Name = names[identityKey] or ""
				end
			end
			return t
		end)
	end
	return Result.ok(out)
end

-- yields. a user the old stores hold nothing of gets an empty patch, an error means they couldn't be asked
local function import(userId: number): Result<SavePatch, string>
	local storedRes = readStores(userId)
	if storedRes.IsErr then
		return Result.err(`the old stores couldn't be read: {storedRes.Value}`)
	end
	local patch, tally = Convert.convert(storedRes.Value)
	report(tally)
	local characters = patch.Characters
	if not characters then
		return Result.ok(patch)
	end
	local charactersRes = nameCharacters(characters, userId)
	if charactersRes.IsErr then
		return charactersRes
	end
	return Result.ok(FreezeUtil.delta(patch, function(t: SavePatch): SavePatch
		t.Characters = charactersRes.Value
		return t
	end))
end
-- Class
-- the first superhero life: three of its stores are brought over, they're in Definition/LegacyStore. what they hold
-- is made sense of by Convert, which asks nobody anything. its other stores stay where they are: who was banned +
-- kicked, the two refunds it had written into a script, + what a build that was once published over it left behind
local Importer: Importer = table.freeze({
	Version = 1,
	Import = import,
})

return Importer
