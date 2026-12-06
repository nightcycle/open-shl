--!strict
-- Packages
local TypeUnionLib = require("@game/ReplicatedStorage/Packages/TypeUnionLib")
local Result = TypeUnionLib.Result
local Future = TypeUnionLib.Future
-- Modules
local FreezeUtil = require("@game/ReplicatedStorage/Shared/Util/Freeze")
local TextFilterUtil = require("@game/ServerScriptService/Server/Util/TextFilter")
-- Types
local CharacterType = require("@game/ReplicatedStorage/Shared/Type/Character")

type Character = CharacterType.Character
type Result<V, E> = TypeUnionLib.Result<V, E>
-- Constants
local FILTER_TIMEOUT = 5
-- References
-- Global Variables
-- Private Functions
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

return Util
