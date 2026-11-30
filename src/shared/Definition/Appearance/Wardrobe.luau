--!strict
-- Services
-- Packages
-- Modules
local BUILD_CONFIG = require("@game/ReplicatedStorage/Generated/BUILD_CONFIG")
local GameDefinition = require("@game/ReplicatedStorage/Shared/Definition/Game")
-- Types
local AppearanceType = require("@game/ReplicatedStorage/Shared/Type/Character/Identity/Appearance")
local CharacterType = require("@game/ReplicatedStorage/Shared/Type/Character")
type IdentityKey = CharacterType.IdentityKey
type ItemGroup = AppearanceType.ItemGroup
type Owners = { [ItemGroup]: IdentityKey? }
-- Constants
local NO_OWNERS: Owners = table.freeze({})
local SHL2_OWNERS: Owners = table.freeze({
	costume = "Main" :: IdentityKey,
	clothing = "Secret" :: IdentityKey,
})
-- the identity a group of items was made for, a group that isn't listed is anybody's. a game that lists none holds
-- no identity to its own: what its editor shows whom is all there is to it
local OWNERS: Owners = GameDefinition.tune(NO_OWNERS, {
	shl2 = SHL2_OWNERS,
})
-- the suit glitch: the old shl2 could leave a costume on the secret identity + clothing on the hero, its players
-- dressed by it for years. a place only has it back when it's built with it
local IS_MIXED: boolean = BUILD_CONFIG.SUIT_GLITCH_ENABLED
-- Variables
-- References
-- Private Functions
-- Class
-- who wears what: the one rule the pages of an editor + the server that stores a character go by
local Module = {}

-- if the identities of this place wear what was made for each other. nothing else reads the switch: whoever has a
-- server or a player say it instead changes this + nothing else
Module.getIfMixed = function(): boolean
	return IS_MIXED
end

-- nil for a group that's anybody's
Module.getOwner = function(group: ItemGroup): IdentityKey?
	return OWNERS[group]
end

-- an identity wears what's anybody's + what's its own, what's the other's only where they're mixed. isMixed is the
-- place's own unless it's said: a spec holds the rule to both
Module.getIfWearable = function(identityKey: IdentityKey, group: ItemGroup, isMixed: boolean?): boolean
	local owner = OWNERS[group]
	if owner == nil or owner == identityKey then
		return true
	end
	return if isMixed ~= nil then isMixed else Module.getIfMixed()
end

return Module
