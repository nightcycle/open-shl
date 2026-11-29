--!strict
-- Services
-- Packages
-- Modules
local ChoiceDefinitionConstructor = require("@game/ReplicatedStorage/Shared/Constructor/ChoiceDefinition")
local EditorPageDefinition = require("@game/ReplicatedStorage/Shared/Definition/CharacterEditor/Page")
local PageBuilder = require("@game/ReplicatedStorage/Shared/Builder/CharacterEditorPageDefinition")
local WardrobeDefinition = require("@game/ReplicatedStorage/Shared/Definition/Appearance/Wardrobe")
local getDeathStyleChoices = EditorPageDefinition.getDeathStyleChoices
local getPowerGroupChoices = EditorPageDefinition.getPowerGroupChoices
local getTransformationStyleChoices = EditorPageDefinition.getTransformationStyleChoices
local newAccessoryPageBuilder = EditorPageDefinition.newAccessoryPageBuilder
local newEmblemPageBuilder = EditorPageDefinition.newEmblemPageBuilder
local newItemPage = EditorPageDefinition.newItemPage
local newMaskPageBuilder = EditorPageDefinition.newMaskPageBuilder
-- Types
type PageBuilder = PageBuilder.Builder
local AppearanceType = require("@game/ReplicatedStorage/Shared/Type/Character/Identity/Appearance")
type ItemDefinition = AppearanceType.ItemDefinition
type ItemGroup = AppearanceType.ItemGroup
local CharacterEditorType = require("@game/ReplicatedStorage/Shared/Type/CharacterEditor")
type EditorDefinition = CharacterEditorType.EditorDefinition
type PageDefinition = CharacterEditorType.PageDefinition
type Tag = CharacterEditorType.Tag
type WearRule = CharacterEditorType.WearRule
local CharacterType = require("@game/ReplicatedStorage/Shared/Type/Character")
type IdentityKey = CharacterType.IdentityKey
-- Constants
local ROOT_KEY = EditorPageDefinition.ROOT_KEY
-- the server cuts a saved name + backstory down to the same lengths
local MAX_NAME_LENGTH = 30
local MAX_BACKSTORY_LENGTH = 150
-- what a page is hidden by while that identity is the one on the stand, in the order the tags go on
local IDENTITY_TAGS: { { IdentityKey: IdentityKey, Tag: Tag } } = table.freeze({
	table.freeze({ IdentityKey = "Main" :: IdentityKey, Tag = "IsSuper" :: Tag }),
	table.freeze({ IdentityKey = "Secret" :: IdentityKey, Tag = "IsSecret" :: Tag }),
})
-- Variables
-- References
-- Private Functions
-- the items of one category, hidden from the identity that doesn't wear them: a costume is the hero's + clothing
-- the secret identity's, until the place has the two mixed. the server holds a save to the same answer
local function newWardrobePage(
	key: string,
	group: ItemGroup,
	category: string,
	wearRule: WearRule,
	fn: (ItemDefinition, WearRule) -> PageBuilder
): PageDefinition
	local builder = newItemPage(key, group, category, wearRule, fn)
	for _, identity in IDENTITY_TAGS do
		if not WardrobeDefinition.getIfWearable(identity.IdentityKey, group) then
			builder = builder:insertExclusionTag(identity.Tag)
		end
	end
	return builder:build()
end
-- Class
local ROOT: PageDefinition = PageBuilder.new(ROOT_KEY)
	:addChild(PageBuilder.new("Basic Information")
		:addChild(
			PageBuilder.new("Name")
				:insertTextField({ Type = "Profile", Key = "Name" }, "Insert Name Here", MAX_NAME_LENGTH)
				:insertGenerateAliasField({ Type = "Profile", Key = "Name" }, { "IsSecret" :: Tag })
				:build()
		)
		:addChild(
			PageBuilder.new("Backstory")
				:insertTextField(
					{ Type = "Profile", Key = "Backstory" },
					"Insert Story Here",
					MAX_BACKSTORY_LENGTH,
					true
				)
				:build()
		)
		:addChild(PageBuilder.new("Alignment")
			:insertChooseField({ Type = "Alignment", Axis = "Morality" }, {
				ChoiceDefinitionConstructor.text("Evil"),
				ChoiceDefinitionConstructor.text("Neutral"),
				ChoiceDefinitionConstructor.text("Good"),
			}, "Choose One:")
			:insertChooseField({ Type = "Alignment", Axis = "Order" }, {
				ChoiceDefinitionConstructor.text("Chaotic"),
				ChoiceDefinitionConstructor.text("Neutral"),
				ChoiceDefinitionConstructor.text("Lawful"),
			}, "Choose One:")
			:build())
		:addChild(
			PageBuilder.new("Powers")
				:insertSectionHeaderField("Choose Four Powers", { Type = "PowerLimit" })
				:insertChoiceListField(
					{ Type = "Powers", Group = "basic-melee" },
					getPowerGroupChoices("basic-melee"),
					"-Basic Melee-"
				)
				:insertChoiceListField(
					{ Type = "Powers", Group = "advanced-melee" },
					getPowerGroupChoices("advanced-melee"),
					"-Advanced Melee-"
				)
				:insertChoiceListField(
					{ Type = "Powers", Group = "ranged" },
					getPowerGroupChoices("ranged"),
					"-Ranged-"
				)
				:insertChoiceListField(
					{ Type = "Powers", Group = "transportation" },
					getPowerGroupChoices("transportation"),
					"-Transportation-"
				)
				:insertChoiceListField(
					{ Type = "Powers", Group = "special" },
					getPowerGroupChoices("special"),
					"-Special-"
				)
				:build()
		)
		:addChild(PageBuilder.new("Skin Color"):insertColorField({ Type = "SkinColor" }):build())
		:addChild(
			PageBuilder.new("Death Style")
				:insertChooseField(
					{ Type = "Transition", TransitionType = "Death" },
					getDeathStyleChoices(),
					"Choose a Death Style",
					true
				)
				:build()
		)
		:addChild(
			PageBuilder.new("Transformation Style")
				:insertChooseField(
					{ Type = "Transition", TransitionType = "Transformation" },
					getTransformationStyleChoices(),
					"Choose a Transformation Style",
					true
				)
				:build()
		)
		:build())
	:addChild(newWardrobePage("Arm Armor", "costume", "arm-armor", "Multi", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Chest Armor", "costume", "chest-armor", "Multi", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Emblems", "costume", "emblems", "Single", newEmblemPageBuilder))
	:addChild(newWardrobePage("Mouth Covers", "costume", "mouth-covers", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Masks", "costume", "masks", "Single", newMaskPageBuilder))
	:addChild(newWardrobePage("Hoods", "costume", "hoods", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Shorts", "costume", "shorts", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Boots", "costume", "boots", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Capes", "costume", "capes", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Suit", "costume", "suit", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Leg Armor", "costume", "leg-armor", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Glasses", "clothing", "glasses", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Gloves", "clothing", "gloves", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Hats", "clothing", "hats", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Jackets", "clothing", "jackets", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Pants", "clothing", "pants", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Shirts", "clothing", "shirts", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Shoes", "clothing", "shoes", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Socks", "clothing", "socks", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Accessories", "clothing", "accessories", "Multi", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Eyebrows", "cosmetics", "eyebrows", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Eyes", "cosmetics", "eyes", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Facial Hair", "cosmetics", "facial-hair", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Mouths", "cosmetics", "mouth", "Single", newAccessoryPageBuilder))
	:addChild(newWardrobePage("Hair", "cosmetics", "hair", "MultiHair", newAccessoryPageBuilder))
	:build()
local EDITOR: EditorDefinition = {
	MaxNameLength = MAX_NAME_LENGTH,
	MaxBackstoryLength = MAX_BACKSTORY_LENGTH,
	Root = ROOT,
}
return EDITOR
