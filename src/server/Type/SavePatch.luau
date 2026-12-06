--!strict
-- Packages
local TypeUnionLib = require("@game/ReplicatedStorage/Packages/TypeUnionLib")
-- Modules
-- Types
local SaveType = require("@game/ServerScriptService/Server/Type/Save")
local StoreDefinition = require("@game/ServerScriptService/Server/Definition/Store")
type Result<V, E> = TypeUnionLib.Result<V, E>
type Option<V> = TypeUnionLib.Option<V>
type ReadOnlyStore<V> = StoreDefinition.ReadOnlyStore<V>
export type Context = {
	UserId: number,
	PriorImportVersion: number,
	Read: <V>(store: ReadOnlyStore<V>) -> Result<Option<V>, string>,
}
export type Patch = {
	Id: string,
	-- the runner owns this mutable copy; returning an error discards every change in the batch
	Apply: (save: SaveType.PlayerSave, context: Context) -> Result<true, string>,
}
export type Pipeline = {
	Conversion: { Patch },
	General: { Patch },
}
-- Constants
-- References
-- Global Variables
-- Private Functions
-- Class
return {}
