--!strict
-- Services
-- Packages
-- Modules
local SpecUtil = require("@game/ServerScriptService/Server/Util/Spec")
local TextLimitUtil = require("@game/ServerScriptService/Server/Util/TextLimit")
-- Types
-- Constants
local INTERVAL = TextLimitUtil.INTERVAL
-- Variables
-- References
-- Private Functions
local function getCount(ledger: TextLimitUtil.Ledger): number
	local count = 0
	for _ in ledger do
		count += 1
	end
	return count
end
-- Class
return {
	-- the platform asks for a minute between two texts of one player, nothing shorter is one
	Interval = SpecUtil.newScenario(function()
		assert(INTERVAL >= 60, `a player waits {INTERVAL} seconds between two texts`)
	end),

	-- whoever changed nothing yet waits for nothing
	Unused = SpecUtil.newScenario(function()
		local ledger: TextLimitUtil.Ledger = {}
		assert(TextLimitUtil.getWait(ledger, 1, 100) == 0, `a player who changed no text has to wait`)
		assert(getCount(ledger) == 0, `asking wrote something down`)
	end),

	-- a change is waited out for the whole of the interval, by the player who made it + nobody else
	Used = SpecUtil.newScenario(function()
		local ledger: TextLimitUtil.Ledger = {}
		TextLimitUtil.use(ledger, 1, 100)
		assert(TextLimitUtil.getWait(ledger, 1, 100) == INTERVAL, `a change isn't waited out from the start`)
		assert(TextLimitUtil.getWait(ledger, 1, 100 + INTERVAL - 0.5) == 0.5, `the wait doesn't run down`)
		assert(TextLimitUtil.getWait(ledger, 1, 100 + INTERVAL) == 0, `the wait outlasts the interval`)
		assert(TextLimitUtil.getWait(ledger, 1, 100 + INTERVAL * 2) == 0, `a wait that's over came back`)
		assert(TextLimitUtil.getWait(ledger, 2, 100) == 0, `a player waits for the change of another`)
	end),

	-- the next change starts the wait over
	UsedAgain = SpecUtil.newScenario(function()
		local ledger: TextLimitUtil.Ledger = {}
		TextLimitUtil.use(ledger, 1, 100)
		TextLimitUtil.use(ledger, 1, 100 + INTERVAL)
		assert(TextLimitUtil.getWait(ledger, 1, 100 + INTERVAL + 10) == INTERVAL - 10, `the wait didn't start over`)
	end),

	-- nobody is kept for longer than they wait
	Dropped = SpecUtil.newScenario(function()
		local ledger: TextLimitUtil.Ledger = {}
		TextLimitUtil.use(ledger, 1, 100)
		TextLimitUtil.use(ledger, 2, 100 + INTERVAL - 1)
		assert(getCount(ledger) == 2, `a player who still waits was dropped`)
		TextLimitUtil.use(ledger, 3, 100 + INTERVAL)
		assert(getCount(ledger) == 2 and ledger[1] == nil, `a player who's through with their wait is still kept`)
		assert(TextLimitUtil.getWait(ledger, 2, 100 + INTERVAL) == INTERVAL - 1, `dropping one changed another`)
	end),

	-- the line a player reads rounds a wait up, nobody is told to try again in 0 seconds
	Refusal = SpecUtil.newScenario(function()
		local text = TextLimitUtil.getRefusal(`a name can be changed`, 41.2)
		assert(text == `a name can be changed once a minute, try again in 42 seconds`, `a wait reads as "{text}"`)
		local short = TextLimitUtil.getRefusal(`a name can be changed`, 0.01)
		assert(short == `a name can be changed once a minute, try again in 1 second`, `a short wait reads as "{short}"`)
	end),
}
