--!strict
-- Services
-- Packages
local Type = require("@game/ReplicatedStorage/Packages/Type")
local TypeUnionLib = require("@game/ReplicatedStorage/Packages/TypeUnionLib")
local Result = TypeUnionLib.Result
-- Modules
local Argument = require("@game/ServerScriptService/Server/Service/Harness/Argument")
local DataService = require("@game/ServerScriptService/Server/Service/Data")
local Harness = require("@game/ReplicatedStorage/Shared/Harness")
local HarnessStoreService = require("@game/ServerScriptService/Server/Service/Harness/Store")
local StoreDefinition = require("@game/ServerScriptService/Server/Definition/Store")
-- Types
local HarnessTypes = require("@game/ServerScriptService/Server/Service/Harness/Types")
type Result<V, E> = TypeUnionLib.Result<V, E>
type Command = Harness.Command
type Context = HarnessTypes.Context
-- Constants
local STORE = Harness.newArgument("Store", "string", Type.string, "the name of a data store, every one when left out")
-- Variables
-- References
-- Private Functions
-- Class
local Module = {}

Module.list = function(context: Context): { Command }
	return {
		Harness.newCommand(
			"store.get",
			"what the stand-in data stores hold, by store + key: as the json of ServerStorage.HarnessStore it's what the next play starts on",
			{ Harness.optional(STORE) },
			function(args: { [string]: any }): Result<any, string>
				assert(HarnessStoreService.IsInitialized, `the harness store service isn't initialized`)
				local contentsRes = HarnessStoreService:GetContents()
				if contentsRes.IsErr or not args.Store then
					return contentsRes
				end
				return Result.ok({
					[args.Store] = contentsRes.Value[args.Store],
				})
			end
		),
		Harness.newCommand(
			"store.calls",
			"every call the stand-in data stores were asked so far, in order: the method, the store, the key + how it failed",
			{ Harness.optional(STORE) },
			function(args: { [string]: any }): Result<any, string>
				assert(HarnessStoreService.IsInitialized, `the harness store service isn't initialized`)
				local callsRes = HarnessStoreService:GetCalls()
				if callsRes.IsErr or not args.Store then
					return callsRes
				end
				local out: { any } = {}
				for _, call in callsRes.Value do
					if call.StoreName == args.Store then
						table.insert(out, call)
					end
				end
				return Result.ok(out)
			end
		),
		Harness.newCommand(
			"store.release",
			"writes the save of a player + lets go of it, the way the server does as they leave. nothing of theirs is saved after it: read the store, stop the play",
			{ Argument.Player },
			function(args: { [string]: any }): Result<any, string>
				assert(HarnessStoreService.IsInitialized, `the harness store service isn't initialized`)
				assert(DataService.IsInitialized, `the data service isn't initialized`)
				-- a save in a real data store is never the harness's to let go of
				local callsRes = HarnessStoreService:GetCalls()
				if callsRes.IsErr then
					return callsRes
				end
				local playerRes = context.Bodies:GetPlayer(args.Player)
				if playerRes.IsErr then
					return playerRes
				end
				return DataService:Release(StoreDefinition.Player, playerRes.Value.UserId)
			end
		),
	}
end

return Module
