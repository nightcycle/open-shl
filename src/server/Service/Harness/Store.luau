--!strict
-- Services
local HttpService = game:GetService("HttpService")
local ServerStorage = game:GetService("ServerStorage")
-- Packages
local ServiceLocker = require("@game/ReplicatedStorage/Packages/ServiceLocker")
local Type = require("@game/ReplicatedStorage/Packages/Type")
local TypeUnionLib = require("@game/ReplicatedStorage/Packages/TypeUnionLib")
local Result = TypeUnionLib.Result
-- Modules
local DataService = require("@game/ServerScriptService/Server/Service/Data")
local FakeDataStoreUtil = require("@game/ServerScriptService/Server/Util/FakeDataStore")
-- Types
type Result<V, E> = TypeUnionLib.Result<V, E>
type FakeDataStoreService = FakeDataStoreUtil.FakeDataStoreService
export type Call = FakeDataStoreUtil.Call
-- what data stores hold: every key of a store by the name of the store
export type Contents = { [string]: { [string]: unknown } }
type HarnessStoreServiceImpl = {
	__index: HarnessStoreServiceImpl,
	-- everything the data stores hold by now, what was planted + what the game wrote since
	GetContents: (self: HarnessStoreService) -> Result<Contents, string>,
	-- every call the data stores were asked so far, in order
	GetCalls: (self: HarnessStoreService) -> Result<{ Call }, string>,
}
export type HarnessStoreService = typeof(setmetatable(
	{} :: {
		IsInitialized: true,
		-- the stand-in the data service was handed, nil where the data stores are real ones
		_Fake: FakeDataStoreService?,
		_Problem: string,
		_Planted: Contents,
	},
	{} :: HarnessStoreServiceImpl
))
-- Constants
-- a StringValue an agent leaves in ServerStorage before it presses play, its value the json of the contents
local PLANT_NAME = "HarnessStore"
local isContents = Type.map(Type.string, Type.map(Type.string, Type.any))
-- Variables
-- References
-- Private Functions
-- what an agent left in the place for the data stores to hold, nothing when it left nothing
local function readPlant(): Result<Contents, string>
	local plant = ServerStorage:FindFirstChild(PLANT_NAME)
	if not plant then
		return Result.ok({})
	end
	if not plant:IsA("StringValue") then
		return Result.err(`{plant:GetFullName()} is a {plant.ClassName}, what's planted is the json of a StringValue`)
	end
	local isDecoded, contents = pcall(function(): unknown
		return HttpService:JSONDecode(plant.Value)
	end)
	if not isDecoded then
		return Result.err(`{plant:GetFullName()} isn't json: {contents}`)
	end
	local isValid, msg = isContents(contents)
	if not isValid then
		return Result.err(`{plant:GetFullName()} isn't a value by key by store: {msg}`)
	end
	return Result.ok(contents :: Contents)
end
-- Class
local HarnessStoreService = {} :: HarnessStoreServiceImpl
HarnessStoreService.__index = HarnessStoreService

function HarnessStoreService:GetContents(): Result<Contents, string>
	local fake = self._Fake
	if not fake then
		return Result.err(self._Problem)
	end
	local out: Contents = {}
	-- the stand-in doesn't say which keys it holds: every one of them was planted or asked for
	local function add(storeName: string, key: string)
		local value = fake:Peek(storeName, key)
		if value == nil then
			return
		end
		local values = out[storeName] or {}
		out[storeName] = values
		values[key] = value
	end
	for storeName, values in self._Planted do
		for key in values do
			add(storeName, key)
		end
	end
	for _, call in fake:GetCalls() do
		add(call.StoreName, call.Key)
	end
	return Result.ok(out)
end

function HarnessStoreService:GetCalls(): Result<{ Call }, string>
	local fake = self._Fake
	if not fake then
		return Result.err(self._Problem)
	end
	return Result.ok(fake:GetCalls())
end

-- a place that isn't published keeps its saves in memory, so a play-test never meets a save that was there before it:
-- no player of the old place, nobody coming back. here an agent says what the data stores hold as the server starts
-- (the stores of the old place, the save another play-test left), + reads what they hold + what they were asked. the
-- data service is handed the stand-in before any save is asked for, which is why this starts right after it + not
-- with the rest of the harness
return ServiceLocker(function(): HarnessStoreService
	assert(DataService.IsInitialized, `the data service isn't initialized`)
	local self = setmetatable({
		IsInitialized = true :: true,
		_Fake = nil :: FakeDataStoreService?,
		_Problem = "",
		_Planted = {} :: Contents,
	}, HarnessStoreService)

	-- the data stores of a published place are the real ones: nothing is put in front of them, nothing is planted
	if game.GameId ~= 0 then
		self._Problem = `the place is published, its data stores aren't the harness's to plant in or to read`
		return self
	end
	local fake = FakeDataStoreUtil.new()
	local plantRes = readPlant()
	local keyCount = 0
	if plantRes.IsOk then
		self._Planted = plantRes.Value
		for storeName, values in self._Planted do
			for key, value in values do
				fake:Plant(storeName, key, value)
				keyCount += 1
			end
		end
	else
		warn(`[harness] nothing was planted: {plantRes.Value}`)
	end
	DataService:SetDataStoreService(fake)
	self._Fake = fake

	-- what an agent looks for before it reads a session that should have come from what it planted
	print(`[harness] store ok ({keyCount} keys planted)`)

	return self
end, function(self: HarnessStoreService)
	table.clear(self :: any)
end)
