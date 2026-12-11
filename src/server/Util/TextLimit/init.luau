--!strict
-- Services
-- Packages
-- Modules
-- Types
-- when each player last changed a text of theirs, by their user id + on whatever clock the caller keeps
export type Ledger = { [number]: number }
-- Constants
-- a text a player writes for others to read is no chat, however well it's filtered: the guidelines of the platform
-- hold each player to one of them a minute. https://create.roblox.com/docs/chat/guidelines
local INTERVAL = 60
-- Variables
-- References
-- Private Functions
-- Class
local Util = {}

Util.INTERVAL = INTERVAL

-- how many seconds are left until the player may change a text again, 0 once they may
function Util.getWait(ledger: Ledger, userId: number, now: number): number
	local usedAt = ledger[userId]
	if not usedAt then
		return 0
	end
	return math.max(usedAt + INTERVAL - now, 0)
end

-- the player changed a text. whoever is through with their wait is dropped on the way, so a ledger never holds more
-- than the players of the last minute. it goes by the user + not by the player: leaving + coming back ends no wait
function Util.use(ledger: Ledger, userId: number, now: number)
	for otherId, usedAt in ledger do
		if now - usedAt >= INTERVAL then
			ledger[otherId] = nil
		end
	end
	ledger[userId] = now
end

-- the line whoever has to wait is turned down with, it ends up in front of them as it is. the subject is what they
-- asked for: "a name can be changed"
function Util.getRefusal(subject: string, wait: number): string
	local seconds = math.max(math.ceil(wait), 1)
	return `{subject} once a minute, try again in {seconds} {if seconds == 1 then "second" else "seconds"}`
end

return Util
