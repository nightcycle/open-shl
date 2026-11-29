--!strict
-- Services
-- Packages
-- Modules
local CharacterEditorDefinition = require("@game/ReplicatedStorage/Shared/Definition/CharacterEditor")
local ItemAppearanceDefinition = require("@game/ReplicatedStorage/Shared/Definition/Appearance/Item")
local PageUtil = require("@game/ReplicatedStorage/Shared/Util/CharacterEditor/Page")
local WardrobeDefinition = require("@game/ReplicatedStorage/Shared/Definition/Appearance/Wardrobe")
-- Types
local AppearanceType = require("@game/ReplicatedStorage/Shared/Type/Character/Identity/Appearance")
local CharacterType = require("@game/ReplicatedStorage/Shared/Type/Character")
type Character = CharacterType.Character
type IdentityKey = CharacterType.IdentityKey
type ItemGroup = AppearanceType.ItemGroup
export type Misworn = {
	IdentityKey: IdentityKey,
	DefinitionId: string,
}
-- Constants
-- the order a character is gone through in
local IDENTITY_KEYS: { IdentityKey } = table.freeze({ "Main" :: IdentityKey, "Secret" })
-- Variables
-- References
-- Private Functions
-- Class
-- a character held to who wears what, for whoever stores one. an editor never makes one that isn't: its pages go by
-- the same rule
local Util = {}

-- if an item may be put on an identity. what's anybody's or its own always is. what was made for the other one only
-- where the place has the two mixed, + only off a page the editor shows that identity: the mix is what an editor
-- can dress, never an item no page of it holds. an item the game doesn't have is nobody's to ask about here
function Util.getIfWearable(identityKey: IdentityKey, definitionId: string): boolean
	local indexRes = ItemAppearanceDefinition.getIndex(definitionId)
	if indexRes.IsErr then
		return true
	end
	local group: ItemGroup = indexRes.Value.Group
	local owner = WardrobeDefinition.getOwner(group)
	if owner == nil or owner == identityKey then
		return true
	end
	if not WardrobeDefinition.getIfWearable(identityKey, group) then
		return false
	end
	local pathOpt = CharacterEditorDefinition.getItemPath(definitionId)
	return pathOpt.IsSome and not PageUtil.getIfClosed(identityKey, pathOpt.Value)
end

-- the first thing a character wears that couldn't have been put on it, nil when there's none. what's kept isn't
-- asked about: a piece stays on the identity that had it, the way it does where it's asked who owns it
function Util.getMisworn(character: Character, keptItemIds: { [IdentityKey]: { [string]: true } }?): Misworn?
	for _, identityKey: IdentityKey in IDENTITY_KEYS do
		local identity = character.Identities[identityKey]
		local keptIds = if keptItemIds then keptItemIds[identityKey] else nil
		if not identity then
			continue
		end
		for _, item in identity.Appearance.Items do
			if keptIds and keptIds[item.DefinitionId] then
				continue
			end
			if not Util.getIfWearable(identityKey, item.DefinitionId) then
				return table.freeze({ IdentityKey = identityKey, DefinitionId = item.DefinitionId })
			end
		end
	end
	return nil
end

return Util
