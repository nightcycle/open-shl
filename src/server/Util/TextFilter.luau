--!strict
-- Services
local Players = game:GetService("Players")
local TextService = game:GetService("TextService")
-- Packages
local TypeUnionLib = require("@game/ReplicatedStorage/Packages/TypeUnionLib")
local Result = TypeUnionLib.Result
local Future = TypeUnionLib.Future
-- Modules
-- Types
type Result<V, E> = TypeUnionLib.Result<V, E>
-- what the filter made of the texts of one player
type Known = {
	Count: number,
	Texts: { [string]: string },
}
-- Constants
-- how many texts of one player are kept. whoever has the filter asked about more than that starts over
local MAX_KNOWN_COUNT = 256
-- Variables
-- what the filter made of the texts of whoever is on the server, by their user id. what a save holds goes through the
-- filter again every time it's about to be read by everybody, which is far more often than a text is written: each
-- is only asked about once for as long as its player is here
local KnownTexts: { [number]: Known } = {}
-- References
-- Private Functions
-- Class
local Util = {}

-- what the filter makes of a text of a player is kept from here on, as it is after every answer of the filter. a
-- spec says so in place of the web, which has nothing to take out of a text in studio. nothing is kept for somebody
-- who isn't on the server, + whoever left is dropped on the way
function Util.remember(text: string, userId: number, filteredText: string)
	for otherId in KnownTexts do
		if not Players:GetPlayerByUserId(otherId) then
			KnownTexts[otherId] = nil
		end
	end
	if not Players:GetPlayerByUserId(userId) then
		return
	end
	local prior = KnownTexts[userId]
	local known: Known = if prior and prior.Count < MAX_KNOWN_COUNT then prior else { Count = 0, Texts = {} }
	KnownTexts[userId] = known
	if known.Texts[text] == nil then
		known.Count += 1
	end
	known.Texts[text] = filteredText
end

-- the filter is a web call that can fail + take a while. a text of nothing but whitespace has nothing in it to take
-- out, so it isn't asked about one: it comes out empty, the way a text that was never written is. on a live server the
-- filter failed for one where studio's never does, whoever had a line break for a backstory in an old save was kicked
-- over it with every visit
function Util.filter(text: string, userId: number): TypeUnionLib.ToDo<Result<string, string>>
	return Future.toDo(function(): Result<string, string>?
		if string.match(text, "^%s*$") then
			return Result.ok("")
		end
		local known = KnownTexts[userId]
		local knownText = if known then known.Texts[text] else nil
		if knownText then
			return Result.ok(knownText)
		end
		local success, res = pcall(function(): string
			local filterResult = TextService:FilterStringAsync(text, userId, Enum.TextFilterContext.PublicChat)
			return filterResult:GetNonChatStringForBroadcastAsync()
		end)
		if not success then
			return Result.err(`filter threw: {res}`)
		end
		Util.remember(text, userId, res)
		return Result.ok(res)
	end)
end

return Util
