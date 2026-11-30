--!strict
-- Services
-- Packages
local TypeUnionLib = require("@game/ReplicatedStorage/Packages/TypeUnionLib")
local Result = TypeUnionLib.Result
local Future = TypeUnionLib.Future
-- Modules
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
type ReadOnlyStore<V> = StoreDefinition.ReadOnlyStore<V>
type Character = CharacterType.Character
type SavePatch = LegacyImportType.SavePatch
type Importer = LegacyImportType.Importer
type Stored = Convert.Stored
type Tally = Convert.Tally
-- Constants
local STORES = LegacyStoreDefinition.SHL3
local FILTER_TIMEOUT = 5
-- Variables
-- References
-- Private Functions
-- yields. what a store holds for the user, nil for nothing
local function read(store: ReadOnlyStore<unknown>, userId: number): Result<unknown, string>
	if not DataService.IsInitialized then
		return Result.err(`the data service isn't initialized`)
	end
	local valueRes = DataService:Read(store, userId)
	if valueRes.IsErr then
		return valueRes
	end
	return Result.ok(valueRes.Value.Value)
end

-- yields. everything is asked for before any of it is used: a store that can't be reached ends the import, it's
-- tried again from the start the next time the player joins. five reads, one fewer than the old place made itself
-- for everybody who joined
local function readStores(userId: number): Result<Stored, string>
	local charactersRes = read(STORES.Characters, userId)
	if charactersRes.IsErr then
		return charactersRes
	end
	local assetsRes = read(STORES.Assets, userId)
	if assetsRes.IsErr then
		return assetsRes
	end
	local creditsRes = read(STORES.Credits, userId)
	if creditsRes.IsErr then
		return creditsRes
	end
	local apartmentRes = read(STORES.Apartment, userId)
	if apartmentRes.IsErr then
		return apartmentRes
	end
	local codesRes = read(STORES.Codes, userId)
	if codesRes.IsErr then
		return codesRes
	end
	return Result.ok({
		Characters = charactersRes.Value,
		Assets = assetsRes.Value,
		Credits = creditsRes.Value,
		Apartment = apartmentRes.Value,
		Codes = codesRes.Value,
	})
end

-- what didn't make it over is only ever said here, the old stores stay as they are for whoever looks into it. a line
-- names what it was + how often, never whose or what it held: the same thing reads the same for every player, so
-- the lines of a day add up
local function report(skips: Tally)
	local codes: { string } = {}
	for code in skips do
		table.insert(codes, code)
	end
	table.sort(codes)
	for _, code in codes do
		warn(`legacy import left out {code} x{skips[code]}`)
	end
end

-- yields. the old place left it to the client to have a name + a backstory filtered, so none of them is taken over
-- the way it was stored
local function filterCharacters(characters: { Character }, userId: number): Result<{ Character }, string>
	local filteredTexts: { [string]: string } = {}
	for _, character in characters do
		for _, identity in character.Identities do
			if not identity then
				continue
			end
			for _, text in { identity.Profile.Name, identity.Profile.Backstory } do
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
	end
	local out: { Character } = {}
	for index, character in characters do
		out[index] = FreezeUtil.delta(character, function(t: Character): Character
			for _, identity in t.Identities do
				if not identity then
					continue
				end
				local profile = identity.Profile
				local name = filteredTexts[profile.Name] or ""
				-- a name the filter blanked out reads as unset, the name tag shows the user name for it
				profile.Name = if string.match(name, "^#+$") then "" else name
				profile.Backstory = filteredTexts[profile.Backstory] or ""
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
	local patch, conversion = Convert.convert(storedRes.Value)
	report(conversion.Skips)
	local characters = patch.Characters
	if not characters then
		return Result.ok(patch)
	end
	local charactersRes = filterCharacters(characters, userId)
	if charactersRes.IsErr then
		return Result.err(`the text of the old characters couldn't be filtered: {charactersRes.Value}`)
	end
	local filteredPatch = table.clone(patch)
	filteredPatch.Characters = charactersRes.Value
	table.freeze(filteredPatch)
	return Result.ok(filteredPatch)
end
-- Class
-- the place superhero life 3 was before it was rewritten: its stores are in Definition/LegacyStore, what they hold is
-- made sense of by Convert
local Importer: Importer = table.freeze({
	Version = 1,
	Import = import,
})

return Importer
