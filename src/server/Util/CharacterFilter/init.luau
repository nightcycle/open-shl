--!strict
-- Services
local Players = game:GetService("Players")
-- Packages
local TypeUnionLib = require("@game/ReplicatedStorage/Packages/TypeUnionLib")
local Result = TypeUnionLib.Result
local Future = TypeUnionLib.Future
-- Modules
local CharacterEditorDefinition = require("@game/ReplicatedStorage/Shared/Definition/CharacterEditor")
local FreezeUtil = require("@game/ReplicatedStorage/Shared/Util/Freeze")
local TextFilterUtil = require("@game/ServerScriptService/Server/Util/TextFilter")
-- Types
local CharacterType = require("@game/ReplicatedStorage/Shared/Type/Character")

type Character = CharacterType.Character
type IdentityKey = CharacterType.IdentityKey
type Result<V, E> = TypeUnionLib.Result<V, E>
-- Constants
local FILTER_TIMEOUT = 5
local MAX_NAME_LENGTH = CharacterEditorDefinition.MAX_NAME_LENGTH
-- what an identity goes by when its name was left empty, nil in a game where an empty name stays empty
local NAME_DEFAULTS = CharacterEditorDefinition.NAME_DEFAULTS
-- References
-- Global Variables
-- Private Functions
-- the name the game makes up for an identity whose own the filter took all of, "" where it makes none up or its
-- player isn't here to name it after
local function getDefaultName(identityKey: IdentityKey, userId: number): string
	local default = if NAME_DEFAULTS then NAME_DEFAULTS[identityKey] else nil
	local player = Players:GetPlayerByUserId(userId)
	if not default or not player then
		return ""
	end
	local name = string.format(default, player.Name)
	local cutOff = utf8.offset(name, MAX_NAME_LENGTH + 1)
	return if cutOff then string.sub(name, 1, cutOff - 1) else name
end
-- Class
local Util = {}

-- yields. legacy text was client-controlled; initial conversion and later recovery must use the same filter
function Util.filter(characters: { Character }, userId: number): Result<{ Character }, string>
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

-- yields. a character a save held, through the filter again: its texts went through as they were stored, which says
-- nothing of the filter of today. it's asked for whoever is about to be played, they're read by everybody on the
-- server. the character itself comes back when the filter leaves all of it as it is, so whoever asked can tell
-- there's nothing to write. an error is a filter that had no answer: what's stored went through it once
function Util.refilter(character: Character, userId: number): Result<Character, string>
	local filteredRes = Util.filter({ character }, userId)
	if filteredRes.IsErr then
		return Result.err(filteredRes.Value)
	end
	local isKept = true
	local filtered = FreezeUtil.delta(filteredRes.Value[1], function(t: Character): Character
		for identityKey, identity in t.Identities do
			local stored = character.Identities[identityKey]
			if not identity or not stored then
				continue
			end
			-- a name that was there + is all gone is made up anew where the game makes names up: a hero without
			-- one reads as a slot nobody made a character in
			if identity.Profile.Name == "" and stored.Profile.Name ~= "" then
				identity.Profile.Name = getDefaultName(identityKey :: IdentityKey, userId)
			end
			isKept = isKept
				and identity.Profile.Name == stored.Profile.Name
				and identity.Profile.Backstory == stored.Profile.Backstory
		end
		return t
	end)
	return Result.ok(if isKept then character else filtered)
end

return Util
