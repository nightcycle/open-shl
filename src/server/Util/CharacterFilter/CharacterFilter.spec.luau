--!strict
-- Services
local Players = game:GetService("Players")
-- Packages
local TableUtil = require("@game/ReplicatedStorage/Packages/TableUtil")
-- Modules
local CharacterConstructor = require("@game/ReplicatedStorage/Shared/Constructor/Character")
local CharacterEditorDefinition = require("@game/ReplicatedStorage/Shared/Definition/CharacterEditor")
local CharacterFilterUtil = require("@game/ServerScriptService/Server/Util/CharacterFilter")
local SpecUtil = require("@game/ServerScriptService/Server/Util/Spec")
local TextFilterUtil = require("@game/ServerScriptService/Server/Util/TextFilter")
-- Types
local CharacterType = require("@game/ReplicatedStorage/Shared/Type/Character")
type Character = CharacterType.Character
type IdentityKey = CharacterType.IdentityKey
-- Constants
-- the filter is asked about the texts of a player who's on the server, so the specs wait for whoever play-tests
local PLAYER_TIMEOUT = 30
local MAX_NAME_LENGTH = CharacterEditorDefinition.MAX_NAME_LENGTH
local NAME_DEFAULTS = CharacterEditorDefinition.NAME_DEFAULTS
-- Variables
-- References
-- Private Functions
-- yields
local function awaitPlayer(): Player
	local startTime = os.clock()
	while #Players:GetPlayers() == 0 do
		assert(os.clock() - startTime < PLAYER_TIMEOUT, `nobody joined, the filter is only asked in a play-test`)
		task.wait()
	end
	return Players:GetPlayers()[1]
end

local function newCharacter(name: string, backstory: string): Character
	local character = TableUtil.deepCopy(CharacterConstructor.new())
	character.Identities.Main.Profile.Name = name
	character.Identities.Main.Profile.Backstory = backstory
	return character
end

-- what the game makes up for a hero whose name is all gone, "" where it makes nothing up
local function getDefaultName(player: Player): string
	local identityKey: IdentityKey = "Main"
	local default = if NAME_DEFAULTS then NAME_DEFAULTS[identityKey] else nil
	if not default then
		return ""
	end
	local name = string.format(default, player.Name)
	local cutOff = utf8.offset(name, MAX_NAME_LENGTH + 1)
	return if cutOff then string.sub(name, 1, cutOff - 1) else name
end
-- Class
return {
	-- what the filter leaves alone comes back as the character that went in, so nothing is written for it
	Kept = SpecUtil.newScenario(function()
		local player = awaitPlayer()
		local character = newCharacter("a kept name", "a kept backstory")
		TextFilterUtil.remember("a kept name", player.UserId, "a kept name")
		TextFilterUtil.remember("a kept backstory", player.UserId, "a kept backstory")
		local filteredRes = CharacterFilterUtil.refilter(character, player.UserId)
		assert(filteredRes.IsOk, `a character wasn't filtered: {tostring(filteredRes.Value)}`)
		assert(filteredRes.Value == character, `a character the filter left alone came back as another`)
	end),

	-- what the filter takes out by now is gone from the character that comes back, + from nothing but its texts
	Changed = SpecUtil.newScenario(function()
		local player = awaitPlayer()
		local character = newCharacter("a stored name", "a stored backstory")
		local stored = TableUtil.deepCopy(character)
		TextFilterUtil.remember("a stored name", player.UserId, "a #### name")
		TextFilterUtil.remember("a stored backstory", player.UserId, "a #### backstory")
		local filteredRes = CharacterFilterUtil.refilter(character, player.UserId)
		assert(filteredRes.IsOk, `a character wasn't filtered: {tostring(filteredRes.Value)}`)
		assert(SpecUtil.getIfEqual(character, stored), `the character that went in was changed`)
		local expected = TableUtil.deepCopy(stored)
		expected.Identities.Main.Profile.Name = "a #### name"
		expected.Identities.Main.Profile.Backstory = "a #### backstory"
		assert(
			SpecUtil.getIfEqual(filteredRes.Value, expected),
			`the texts didn't come back the way the filter has them`
		)
		assert(table.isfrozen(filteredRes.Value), `the character that came back isn't frozen`)
	end),

	-- a name that's all gone reads as one that was never written: the game's own where it makes one up
	Blanked = SpecUtil.newScenario(function()
		local player = awaitPlayer()
		local character = newCharacter("a gone name", "")
		TextFilterUtil.remember("a gone name", player.UserId, "###########")
		local filteredRes = CharacterFilterUtil.refilter(character, player.UserId)
		assert(filteredRes.IsOk, `a character wasn't filtered: {tostring(filteredRes.Value)}`)
		local name = filteredRes.Value.Identities.Main.Profile.Name
		assert(name == getDefaultName(player), `a name the filter took all of came back as "{name}"`)
	end),

	-- a text of nothing but whitespace comes back empty + the filter isn't asked about it, not even for an answer it
	-- gave before: a live server's fails for one, a character isn't turned down over a line break
	Whitespace = SpecUtil.newScenario(function()
		local player = awaitPlayer()
		TextFilterUtil.remember(" \t", player.UserId, "an answer for a blank name")
		TextFilterUtil.remember("\n", player.UserId, "an answer for a line break")
		local filteredRes = CharacterFilterUtil.filter({ newCharacter(" \t", "\n") }, player.UserId)
		assert(filteredRes.IsOk, `a character wasn't filtered: {tostring(filteredRes.Value)}`)
		local profile = filteredRes.Value[1].Identities.Main.Profile
		assert(profile.Name == "", `a name of whitespace came back as "{profile.Name}"`)
		assert(profile.Backstory == "", `a backstory of whitespace came back as "{profile.Backstory}"`)
	end),

	-- a text is asked about once for as long as its player is here, the answer is the same every time after
	Remembered = SpecUtil.newScenario(function()
		local player = awaitPlayer()
		TextFilterUtil.remember("a remembered text", player.UserId, "a ########## text")
		-- what's said of somebody who isn't on the server is kept for nobody, least of all for another player
		TextFilterUtil.remember("a remembered text", -1, "a text of nobody")
		TextFilterUtil.remember("another remembered text", player.UserId, "another text")
		for _ = 1, 2 do
			local filteredRes = CharacterFilterUtil.refilter(newCharacter("a remembered text", ""), player.UserId)
			assert(
				filteredRes.IsOk and filteredRes.Value.Identities.Main.Profile.Name == "a ########## text",
				`the answer of the filter wasn't kept`
			)
		end
	end),
}
