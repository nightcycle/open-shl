--!strict
-- Services
local HttpService = game:GetService("HttpService")
-- Packages
local IndexUtil = require("@game/ReplicatedStorage/Packages/IndexUtil")
local TableUtil = require("@game/ReplicatedStorage/Packages/TableUtil")
local Type = require("@game/ReplicatedStorage/Packages/Type")
-- Modules
local AppearanceConstructor = require("@game/ReplicatedStorage/Shared/Constructor/Character/Identity/Appearance")
local CharacterEditorDefinition = require("@game/ReplicatedStorage/Shared/Definition/CharacterEditor")
local CharacterSlotUtil = require("@game/ServerScriptService/Server/Util/CharacterSlot")
local FreezeUtil = require("@game/ReplicatedStorage/Shared/Util/Freeze")
local ItemAppearanceDefinition = require("@game/ReplicatedStorage/Shared/Definition/Appearance/Item")
local ItemConstructor = require("@game/ReplicatedStorage/Shared/Constructor/Character/Identity/Appearance/Item")
local PaletteUtil = require("@game/ReplicatedStorage/Shared/Util/CharacterEditor/Palette")
local PowerDefinition = require("@game/ReplicatedStorage/Shared/Definition/Power")
local ProductDefinition = require("@game/ReplicatedStorage/Shared/Definition/Product")
local PseudoEnum = require("@game/ReplicatedStorage/Generated/PseudoEnum")
local TextureGroupConstructor =
	require("@game/ReplicatedStorage/Shared/Constructor/Character/Identity/Appearance/Item/TextureGroup")
-- Types
local AppearanceType = require("@game/ReplicatedStorage/Shared/Type/Character/Identity/Appearance")
local CharacterType = require("@game/ReplicatedStorage/Shared/Type/Character")
local IdentityType = require("@game/ReplicatedStorage/Shared/Type/Character/Identity")
local LegacyImportType = require("@game/ServerScriptService/Server/Type/LegacyImport")
type Character = CharacterType.Character
type Power = CharacterType.Power
type Identity = IdentityType.Identity
type Item = AppearanceType.Item
type ItemDefinition = AppearanceType.ItemDefinition
type TextureGroup = AppearanceType.TextureGroup
type TextureGroupKey = AppearanceType.TextureGroupKey
type SavePatch = LegacyImportType.SavePatch
type SHL1Patch = LegacyImportType.SHL1Patch
-- what the three stores that are brought over hold for a player, each the way it was read: nil where a store holds
-- nothing. none of it was checked yet, a value can be anything at all
export type Stored = {
	Characters: unknown,
	Currency: unknown,
	Group: unknown,
}
-- how often something came up in the values of one player, by its code. a code says what it was, never what it held
export type Tally = { [string]: number }
-- what a pass made of a player beside the patch: what didn't make it over or came out as something else, + how the
-- values were put. only the first is ever a loss
export type Report = {
	Skips: Tally,
	Shapes: Tally,
}
-- an entry the way the catalogue file of the game spells it: what the old creator called a thing + what it is here.
-- a suit is five things, one for every limb it was worn on
type CatalogueEntry = {
	LegacyName: string,
	LegacyCategory: string,
	ItemIds: { string },
	LimbItemIds: { [string]: string }?,
}
type Catalogue = {
	Entries: { CatalogueEntry },
	Empty: { CatalogueEntry },
}
-- the catalogue by the names of the old creator
type Source = {
	Entries: { [string]: CatalogueEntry },
	-- the entries of a list that stood for going without, each by the category it leaves bare
	EmptyCategories: { [string]: string },
}
-- where a record of a thing that's worn has a color, + whether that color glows
type Channel = {
	Key: TextureGroupKey,
	Color: number,
	Glow: number?,
}
-- what the records of one identity came to
type Side = {
	Costume: { [string]: Item? }, -- by what it takes the place of: a category, or the thing itself where many go on
	CostumeKeys: { string }, -- in the order they were met
	Hair: Item?,
	IsHairRead: boolean, -- a record said what's on the head, which can be nothing
	FaceId: string?,
	IsFaceRead: boolean,
	SkinColor: Color3?,
	Name: string?,
	Alignment: PseudoEnum.Alignment?,
	IsPeaceful: boolean?,
	PowerIds: { [string]: string }, -- by the key of the slot
	ReadCount: number,
}
-- Constants
local isCatalogue = Type.interface({
	Entries = Type.array(Type.interface({
		LegacyName = Type.string,
		LegacyCategory = Type.string,
		ItemIds = Type.array(Type.string),
		LimbItemIds = Type.optional(Type.map(Type.string, Type.string)),
	})),
	Empty = Type.array(Type.interface({
		LegacyName = Type.string,
		LegacyCategory = Type.string,
	})),
})
-- something of the player's that didn't come over, or came over as something else
local SKIP = table.freeze({
	NotJson = "shl1/characters/not-json",
	RowPastLast = "shl1/characters/row-past-last",
	RowNotList = "shl1/row/not-a-list",
	RowNothingRead = "shl1/row/nothing-read",
	RowInvalid = "shl1/row/invalid",
	RowEarlierSave = "shl1/row/earlier-save",
	RecordNotList = "shl1/record/not-a-list",
	RecordType = "shl1/record/unknown-type",
	SuitName = "shl1/suit/unknown-name",
	SuitPart = "shl1/suit/unknown-part",
	SuitMissing = "shl1/suit/not-in-library",
	SuitTaken = "shl1/suit/place-taken",
	Color = "shl1/color/unknown",
	ColorOffPalette = "shl1/color/off-palette",
	FaceName = "shl1/face/unknown-name",
	ToolName = "shl1/tool/unknown-name",
	ToolMissing = "shl1/tool/not-in-game",
	ToolTaken = "shl1/tool/slot-taken",
	NameNotText = "shl1/name/not-text",
	NameCut = "shl1/name/cut",
	Alignment = "shl1/alignment/unknown",
	Mode = "shl1/mode/unknown",
	Currency = "shl1/currency/not-a-number",
	CurrencyCapped = "shl1/currency/capped",
	Group = "shl1/group/not-a-flag",
})
-- how a value was put. nothing is lost by any of these
local SHAPE = table.freeze({
	RowsKeyed = "shl1/shape/rows-keyed-by-text",
	Row = "shl1/shape/row",
	RowEmpty = "shl1/shape/row-empty",
	Character = "shl1/shape/character",
	RecordDoubled = "shl1/shape/record-doubled",
	WornNothing = "shl1/shape/worn-nothing",
	FaceDefault = "shl1/shape/face-of-a-new-character",
	ChannelUnsaved = "shl1/shape/channel-unsaved",
	ChannelUnlisted = "shl1/shape/channel-unlisted",
	Glow = "shl1/shape/glow",
	SecretCostume = "shl1/shape/costume-on-secret",
	OwnHair = "shl1/shape/identities-differ-in-hair",
	OwnFace = "shl1/shape/identities-differ-in-face",
	OwnSkin = "shl1/shape/identities-differ-in-skin",
	AlignmentNone = "shl1/shape/alignment-never-picked",
	Clothes = "shl1/shape/own-clothes",
	Peaceful = "shl1/shape/peaceful",
	GroupOff = "shl1/shape/group-flag-off",
})
-- the rows of the old save list, each is the slot of the same number here
local ROW_COUNT = ProductDefinition.getCharacterSlotCount({})
-- a character that came over says so by its id: the row it was + that it wasn't made here. a pass that comes back
-- fixed finds by it what an earlier one brought
local ID_PREFIX = "legacy_"
local MAX_NAME_LENGTH = CharacterEditorDefinition.MAX_NAME_LENGTH
-- the largest whole number a save holds without rounding it
local MAX_BALANCE = 2 ^ 53
-- the words a record starts with, by which it's told what it is. where one sits in its list says nothing
local RECORD = table.freeze({
	Suit = "suit",
	Face = "decal",
	Tool = "tool",
	Shirt = "shirt",
	Pants = "pants",
	Name = "name",
	Mode = "isRP",
	Skin = "SkinColor",
	Alignment = "Alignment",
})
-- a record of a thing that's worn is its type, the name of what it's a piece of, where it's welded, three colors, a
-- skin color that never made it into the json, a hair color, the name of the piece + whether each color glows
local SUIT_NAME_INDEX = 2
local SUIT_PART_INDEX = 9
local CHANNELS: { Channel } = table.freeze({
	table.freeze({ Key = "Primary", Color = 4, Glow = 10 } :: Channel),
	table.freeze({ Key = "Secondary", Color = 5, Glow = 11 } :: Channel),
	table.freeze({ Key = "Tertiary", Color = 6, Glow = 12 } :: Channel),
	table.freeze({ Key = "Hair", Color = 8 } :: Channel),
})
-- what a color that isn't there was saved as: a piece without the part, + a piece that isn't hair
local NO_COLORS = table.freeze({ "None", "none" })
local GLOW_ON = "true"
local GLOW_OFF = "false"
local GLOW_MATERIAL = Enum.Material.Neon
local PLAIN_MATERIAL = Enum.Material.SmoothPlastic
local HAIR_CATEGORY = "hair"
-- the one list of the old creator a hero wore more than one thing of
local MANY_CATEGORY = "extras"
-- the three sides of the old creator, in the words it saved. it had no second axis, so each is the middle of ours
local ALIGNMENTS: { [string]: PseudoEnum.Alignment } = table.freeze({
	HERO = PseudoEnum.Alignment.NeutralGood :: PseudoEnum.Alignment,
	VILLAIN = PseudoEnum.Alignment.NeutralEvil :: PseudoEnum.Alignment,
	OTHER = PseudoEnum.Alignment.TrueNeutral :: PseudoEnum.Alignment,
})
-- what the board read until a side was picked
local NO_ALIGNMENT = "None"
-- what a character that wore no shirt or no pants was saved with
local NO_CLOTHES = "none"
-- every tool of the old place by the name it was saved under, + the power it is here
local TOOL_POWER_IDS: { [string]: string } = table.freeze({
	["Bo Staff"] = "basic-melee_bo-staff",
	["Martial Arts"] = "basic-melee_martial-arts",
	["Katana"] = "basic-melee_katana",
	["Sai"] = "basic-melee_sai",
	["Hammer"] = "basic-melee_hammer",
	["Bow"] = "ranged_bow",
	["Fire"] = "ranged_fire-hand",
	["Ice"] = "ranged_ice-charge",
	["Kunai"] = "ranged_kunai",
	["Laser Blast"] = "ranged_laser-ray",
	["Laser Vision"] = "ranged_laser-vision",
	["Lightning"] = "ranged_lightning-hand",
	["Machine Gun"] = "ranged_machine-gun",
	["Throwing Star"] = "ranged_returning-star",
	["Fly"] = "transportation_flight",
	["Super Speed"] = "transportation_super-speed",
	["Grappling Hook"] = "transportation_grapple",
	["Super Jump"] = "transportation_super-jump",
	["Portal"] = "transportation_portals",
	["Energy Field"] = "special_energy-field",
	["Healing"] = "special_healing-ray",
	["Invisibility"] = "special_invisibility",
})
-- Variables
-- read the first time it's asked for
local Source: Source? = nil
-- References
-- rojo turns each json file of the game's data into a module
local CatalogueModule = IndexUtil.waitForPath("game/ServerScriptService/Data/catalogue/entry") :: ModuleScript
-- Private Functions
local function count(tally: Tally, code: string, amount: number?)
	tally[code] = (tally[code] or 0) + (amount or 1)
end

-- a key of a table as the place in a list it stands for, nil for one that stands for none
local function toIndex(key: unknown): number?
	local index = if type(key) == "number" then key elseif type(key) == "string" then tonumber(key) else nil
	return if index and index >= 1 and index % 1 == 0 then index else nil
end

-- what a table holds under a number. json keys a list that has a hole in it by text, so that's looked under as well
local function at(value: unknown, index: number): unknown
	if type(value) ~= "table" then
		return nil
	end
	local list = value :: { [unknown]: unknown }
	local entry = list[index]
	if entry == nil then
		entry = list[tostring(index)]
	end
	return entry
end

-- what a table holds under its whole numbers, in their order + without the holes. nil for anything but a table
local function toList(value: unknown): { unknown }?
	if type(value) ~= "table" then
		return nil
	end
	local indices: { number } = {}
	for key in value :: { [unknown]: unknown } do
		local index = toIndex(key)
		if index and not table.find(indices, index) then
			table.insert(indices, index)
		end
	end
	table.sort(indices)
	local out: { unknown } = {}
	for _, index in indices do
		table.insert(out, at(value, index))
	end
	return out
end

local function getSource(): Source
	if Source then
		return Source
	end
	local catalogue = require(CatalogueModule) :: unknown
	assert(isCatalogue(catalogue))
	local out: Source = {
		Entries = {},
		EmptyCategories = {},
	}
	local categories: { [string]: string } = {}
	for _, entry in (catalogue :: Catalogue).Entries do
		out.Entries[entry.LegacyName] = entry
		local indexRes = ItemAppearanceDefinition.getIndex(entry.ItemIds[1] or "")
		if indexRes.IsOk then
			categories[entry.LegacyCategory] = indexRes.Value.Category
		end
	end
	for _, entry in (catalogue :: Catalogue).Empty do
		out.EmptyCategories[entry.LegacyName] = categories[entry.LegacyCategory]
	end
	table.freeze(out.Entries)
	table.freeze(out.EmptyCategories)
	table.freeze(out)
	Source = out
	return out
end

-- a color the way the old place saved one: by the name of a brick color. nil for a name there's no such color for,
-- which the engine would answer with a grey
local function toColor(name: unknown): Color3?
	if type(name) ~= "string" then
		return nil
	end
	local success, brickColor = pcall(function(): BrickColor
		return BrickColor.new(name :: any)
	end)
	if not success or brickColor.Name ~= name then
		return nil
	end
	return brickColor.Color
end

local function clip(text: string, maxLength: number): string?
	local length = utf8.len(text)
	if not length then
		return nil
	end
	if length <= maxLength then
		return text
	end
	local cutOff = utf8.offset(text, maxLength + 1)
	return if cutOff then string.sub(text, 1, cutOff - 1) else text
end

-- a row was added to by every save of a visit, never emptied: one that was saved twice holds its character twice
-- over, the newer after the older. each save ends on the record of the skin, so what's past the one before the last
-- is the last save, which is the character the way its player left it
local function getLastSave(records: { unknown }): ({ unknown }, number)
	local closing: number? = nil
	for index = #records, 1, -1 do
		if at(records[index], 1) == RECORD.Skin then
			closing = index
			break
		end
	end
	local start = 1
	local earlierCount = 0
	if closing then
		for index = closing - 1, 1, -1 do
			if at(records[index], 1) == RECORD.Skin then
				start = math.max(start, index + 1)
				earlierCount += 1
			end
		end
	end
	if start == 1 then
		return records, 0
	end
	return table.move(records, start, #records, 1, {}), earlierCount
end

local function newSide(): Side
	return {
		Costume = {},
		CostumeKeys = {},
		IsHairRead = false,
		IsFaceRead = false,
		PowerIds = {},
		ReadCount = 0,
	}
end

-- a thing that's worn in the colors its record has for it. a color the record doesn't have is the one the thing was
-- made in, one the thing has no part for is left behind
local function newItem(itemDef: ItemDefinition, record: unknown, report: Report): Item
	local groups: { [TextureGroupKey]: TextureGroup? } = {}
	for _, channel in CHANNELS do
		local saved = at(record, channel.Color)
		local isSaved = saved ~= nil and table.find(NO_COLORS, saved :: any) == nil
		if table.find(itemDef.TextureGroups, channel.Key) == nil then
			if isSaved then
				count(report.Shapes, SHAPE.ChannelUnlisted)
			end
			continue
		end
		if not isSaved then
			count(report.Shapes, SHAPE.ChannelUnsaved)
			continue
		end
		local color = toColor(saved)
		if not color then
			count(report.Skips, SKIP.Color)
			continue
		end
		-- it stays the color it was until the look is held to the palette as a whole, which is what a save does
		if not CharacterEditorDefinition.getPaletteColor(color) then
			count(report.Skips, SKIP.ColorOffPalette)
		end
		local defaultRes = ItemAppearanceDefinition.getDefaultTextureGroup(itemDef.Id, channel.Key)
		local material = if defaultRes.IsOk then defaultRes.Value.Material else PLAIN_MATERIAL
		local glow = if channel.Glow then at(record, channel.Glow) else nil
		-- only a part that was one of the two was saved as either, any other stays what the thing was made of
		if glow == GLOW_ON then
			material = GLOW_MATERIAL
			count(report.Shapes, SHAPE.Glow)
		elseif glow == GLOW_OFF then
			material = PLAIN_MATERIAL
		end
		groups[channel.Key] =
			TextureGroupConstructor.new(color, material, if defaultRes.IsOk then defaultRes.Value.Transparency else 0)
	end
	return {
		DefinitionId = itemDef.Id,
		TextureGroups = groups,
	}
end

local function getIfSameItem(a: Item, b: Item): boolean
	if a.DefinitionId ~= b.DefinitionId then
		return false
	end
	for _, channel in CHANNELS do
		local group, otherGroup = a.TextureGroups[channel.Key], b.TextureGroups[channel.Key]
		if (group == nil) ~= (otherGroup == nil) then
			return false
		end
		if group and otherGroup and (group.Color ~= otherGroup.Color or group.Material ~= otherGroup.Material) then
			return false
		end
	end
	return true
end

-- a thing that's read where another was read already: a row that was loaded into a body that still wore the last
-- one saved both. the same thing twice is nothing lost, another one is
local function countTaken(worn: Item, item: Item?, report: Report)
	if item and getIfSameItem(worn, item) then
		count(report.Shapes, SHAPE.RecordDoubled)
	else
		count(report.Skips, SKIP.SuitTaken)
	end
end

-- puts a thing where another may be already, the later one stays
local function wear(side: Side, key: string, item: Item?, report: Report)
	local worn = side.Costume[key]
	if worn then
		countTaken(worn, item, report)
	end
	if not table.find(side.CostumeKeys, key) then
		table.insert(side.CostumeKeys, key)
	end
	side.Costume[key] = item
end

local function readSuit(side: Side, record: unknown, report: Report): boolean
	local source = getSource()
	local name = at(record, SUIT_NAME_INDEX)
	if type(name) ~= "string" then
		count(report.Skips, SKIP.SuitName)
		return false
	end
	-- going without was an entry of some lists
	local emptyCategory = source.EmptyCategories[name]
	if emptyCategory then
		count(report.Shapes, SHAPE.WornNothing)
		if emptyCategory == HAIR_CATEGORY then
			side.Hair = nil
			side.IsHairRead = true
		else
			wear(side, emptyCategory, nil, report)
		end
		return false
	end
	local entry = source.Entries[name]
	if not entry then
		count(report.Skips, SKIP.SuitName)
		return false
	end
	local itemId: string? = entry.ItemIds[1]
	if entry.LimbItemIds then
		local part = at(record, SUIT_PART_INDEX)
		itemId = if type(part) == "string" then entry.LimbItemIds[part] else nil
		if not itemId then
			count(report.Skips, SKIP.SuitPart)
			return false
		end
	end
	local itemDefRes = ItemAppearanceDefinition.get(itemId or "")
	local indexRes = ItemAppearanceDefinition.getIndex(itemId or "")
	if itemDefRes.IsErr or indexRes.IsErr then
		count(report.Skips, SKIP.SuitMissing)
		return false
	end
	-- a face is a record of its own, a piece that's named after one is no piece
	if itemDefRes.Value.Type ~= "Model" then
		count(report.Skips, SKIP.SuitName)
		return false
	end
	local item = newItem(itemDefRes.Value, record, report)
	local category = indexRes.Value.Category
	if category == HAIR_CATEGORY then
		if side.Hair then
			countTaken(side.Hair, item, report)
		end
		side.Hair = item
		side.IsHairRead = true
	else
		wear(side, if category == MANY_CATEGORY then itemDefRes.Value.Id else category, item, report)
	end
	return true
end

local function readFace(side: Side, record: unknown, report: Report): boolean
	local name = at(record, 2)
	local entry = if type(name) == "string" then getSource().Entries[name] else nil
	local itemDefRes = ItemAppearanceDefinition.get(if entry then entry.ItemIds[1] or "" else "")
	local itemDef: ItemDefinition? = if itemDefRes.IsOk then itemDefRes.Value else nil
	if not itemDef or itemDef.Type ~= "Face" then
		count(report.Skips, SKIP.FaceName)
		return false
	end
	side.IsFaceRead = true
	-- the face nobody picked is on no list here, a character has it for as long as it wears none
	if itemDef.Id == ItemAppearanceDefinition.getDefaultFaceId(itemDef.Slot) then
		count(report.Shapes, SHAPE.FaceDefault)
		side.FaceId = nil
		return false
	end
	side.FaceId = itemDef.Id
	return true
end

local function readTool(side: Side, record: unknown, report: Report): boolean
	local name = at(record, 2)
	local powerId = if type(name) == "string" then TOOL_POWER_IDS[name] else nil
	if not powerId then
		count(report.Skips, SKIP.ToolName)
		return false
	end
	local slot = PowerDefinition.getSlot(powerId)
	if PowerDefinition.get(powerId).IsErr or not slot then
		count(report.Skips, SKIP.ToolMissing)
		return false
	end
	local heldId = side.PowerIds[slot.Key]
	if heldId == powerId then
		count(report.Shapes, SHAPE.RecordDoubled)
	elseif heldId then
		count(report.Skips, SKIP.ToolTaken)
	end
	side.PowerIds[slot.Key] = powerId
	return true
end

local function readName(side: Side, record: unknown, report: Report): boolean
	local text = at(record, 2)
	local name = if type(text) == "string" then clip(text, MAX_NAME_LENGTH) else nil
	if not name then
		count(report.Skips, SKIP.NameNotText)
		return false
	end
	if name ~= text then
		count(report.Skips, SKIP.NameCut)
	end
	side.Name = name
	return true
end

-- the old place stored a flag as itself + read it back as either that or its text
local function readMode(side: Side, record: unknown, report: Report): boolean
	local value = at(record, 2)
	if value == true or value == "true" then
		side.IsPeaceful = true
	elseif value == false or value == "false" then
		side.IsPeaceful = false
	else
		count(report.Skips, SKIP.Mode)
	end
	return true
end

local function readSkin(side: Side, record: unknown, report: Report): boolean
	local color = toColor(at(record, 2))
	if not color then
		count(report.Skips, SKIP.Color)
		return false
	end
	if not CharacterEditorDefinition.getPaletteColor(color) then
		count(report.Skips, SKIP.ColorOffPalette)
	end
	side.SkinColor = color
	return true
end

local function readAlignment(side: Side, record: unknown, report: Report): boolean
	local value = at(record, 2)
	if value == NO_ALIGNMENT then
		count(report.Shapes, SHAPE.AlignmentNone)
		return false
	end
	local alignment: PseudoEnum.Alignment? = if type(value) == "string" then ALIGNMENTS[value] else nil
	if not alignment then
		count(report.Skips, SKIP.Alignment)
		return false
	end
	side.Alignment = alignment
	return true
end

-- what the last save of an identity holds + how many saves the row holds of it ahead of that one. a record that
-- can't be read is passed over, the rest of them stay
local function readSide(items: unknown, report: Report): (Side, number)
	local side = newSide()
	local records, earlierCount = getLastSave(toList(items) or {})
	for _, record in records do
		if type(record) ~= "table" then
			count(report.Skips, SKIP.RecordNotList)
			continue
		end
		local recordType = at(record, 1)
		local isRead = false
		if recordType == RECORD.Suit then
			isRead = readSuit(side, record, report)
		elseif recordType == RECORD.Face then
			isRead = readFace(side, record, report)
		elseif recordType == RECORD.Tool then
			isRead = readTool(side, record, report)
		elseif recordType == RECORD.Name then
			isRead = readName(side, record, report)
		elseif recordType == RECORD.Mode then
			isRead = readMode(side, record, report)
		elseif recordType == RECORD.Skin then
			isRead = readSkin(side, record, report)
		elseif recordType == RECORD.Alignment then
			isRead = readAlignment(side, record, report)
		elseif recordType == RECORD.Shirt or recordType == RECORD.Pants then
			-- a secret identity wears what its player wears on roblox by now, not what they wore the day it was saved.
			-- nobody is made out of a shirt alone
			if at(record, 2) ~= NO_CLOTHES then
				count(report.Shapes, SHAPE.Clothes)
			end
		else
			count(report.Skips, SKIP.RecordType)
		end
		if isRead then
			side.ReadCount += 1
		end
	end
	return side, earlierCount
end

local function listItems(side: Side): { Item }
	local out: { Item } = {}
	for _, key in side.CostumeKeys do
		local item = side.Costume[key]
		if item then
			table.insert(out, item)
		end
	end
	if side.Hair then
		table.insert(out, side.Hair)
	end
	if side.FaceId then
		table.insert(out, ItemConstructor.new(side.FaceId))
	end
	return out
end

-- the powers of a hero, in the order the game lists its slots
local function listPowers(side: Side): { Power }
	local out: { Power } = {}
	for _, slot in PowerDefinition.listSlots() do
		local powerId = side.PowerIds[slot.Key]
		if powerId then
			table.insert(out, { Id = powerId })
		end
	end
	return out
end

-- a row of the old list as the character of its slot + whether it sat fights out: nil for one that holds nothing
-- that can be read
local function newCharacter(rowIndex: number, row: unknown, report: Report): (Character?, boolean?)
	if type(row) ~= "table" then
		count(report.Skips, SKIP.RowNotList)
		return nil, nil
	end
	local secret, earlierSecretCount = readSide(at(row, 1), report)
	local hero, earlierHeroCount = readSide(at(row, 2), report)
	if secret.ReadCount + hero.ReadCount == 0 then
		count(report.Skips, SKIP.RowNothingRead)
		return nil, nil
	end
	-- the looks a row held before the one its player left it with stay behind
	if math.max(earlierSecretCount, earlierHeroCount) > 0 then
		count(report.Skips, SKIP.RowEarlierSave, math.max(earlierSecretCount, earlierHeroCount))
	end
	-- the old place dressed its two bodies apart, each out of its own records: a hero can be of another skin, another
	-- head of hair + another face than whoever it is in secret. they come over the way they were
	if hero.IsHairRead and secret.IsHairRead then
		local hair, secretHair = hero.Hair, secret.Hair
		local isSame = if hair and secretHair then getIfSameItem(hair, secretHair) else hair == secretHair
		if not isSame then
			count(report.Shapes, SHAPE.OwnHair)
		end
	end
	if hero.IsFaceRead and secret.IsFaceRead and hero.FaceId ~= secret.FaceId then
		count(report.Shapes, SHAPE.OwnFace)
	end
	if hero.SkinColor and secret.SkinColor and hero.SkinColor ~= secret.SkinColor then
		count(report.Shapes, SHAPE.OwnSkin)
	end
	if #secret.CostumeKeys > 0 then
		count(report.Shapes, SHAPE.SecretCostume)
	end
	local alignment: PseudoEnum.Alignment? = hero.Alignment or secret.Alignment
	-- a tool was only ever saved with the hero, one that's found with the secret identity is the hero's all the same
	for slotKey, powerId in secret.PowerIds do
		if hero.PowerIds[slotKey] == nil then
			hero.PowerIds[slotKey] = powerId
		elseif hero.PowerIds[slotKey] ~= powerId then
			count(report.Skips, SKIP.ToolTaken)
		end
	end
	local powers = listPowers(hero)
	local character = FreezeUtil.delta(CharacterSlotUtil.newBlank(), function(t: Character): Character
		t.Id = `{ID_PREFIX}{rowIndex}`
		t.Powers = powers
		for identityKey, identity in t.Identities do
			if not identity then
				continue
			end
			local side = if identityKey == "Main" then hero else secret
			identity.Profile.Name = side.Name or ""
			if alignment then
				identity.Profile.Alignment = alignment
			end
			if side.SkinColor then
				identity.Appearance.SkinColor = side.SkinColor
			end
			identity.Appearance.Items = listItems(side)
		end
		return t
	end)
	-- held to the game the way a save holds what a client hands in: no thing twice + every color one of the palette.
	-- what an editor has the two identities share is left to the first save its player makes of it
	character = FreezeUtil.delta(character, function(t: Character): Character
		for _, identity in t.Identities do
			if identity then
				identity.Appearance = PaletteUtil.apply(AppearanceConstructor.fix(identity.Appearance))
			end
		end
		return t
	end)
	local powerIds: { string } = {}
	for _, power in character.Powers do
		table.insert(powerIds, power.Id)
	end
	if
		not CharacterType.Character(character)
		or PowerDefinition.getLoadoutError(powerIds, PowerDefinition.DEFAULT_LIMIT) ~= nil
	then
		count(report.Skips, SKIP.RowInvalid)
		return nil, nil
	end
	count(report.Shapes, SHAPE.Character)
	if secret.IsPeaceful ~= nil then
		return character, secret.IsPeaceful
	end
	return character, hero.IsPeaceful
end

-- the rows of the old list by their number. the old place stored them as json, a list with a hole in it comes out of
-- that keyed by text
local function readRows(value: unknown, report: Report): { [number]: unknown }
	if value == nil then
		return {}
	end
	local rows: unknown = nil
	if type(value) == "string" then
		local success, decoded = pcall(function(): unknown
			return HttpService:JSONDecode(value)
		end)
		rows = if success then decoded else nil
	end
	if type(rows) ~= "table" then
		count(report.Skips, SKIP.NotJson)
		return {}
	end
	local out: { [number]: unknown } = {}
	for key, row in rows :: { [unknown]: unknown } do
		local index = toIndex(key)
		if type(key) ~= "number" then
			report.Shapes[SHAPE.RowsKeyed] = 1
		end
		if not index or index > ROW_COUNT then
			count(report.Skips, SKIP.RowPastLast)
			continue
		end
		out[index] = row
	end
	return out
end

-- a balance is a whole number that's never under 0, the old place saw to neither
local function toBalance(value: unknown, report: Report): number?
	if type(value) ~= "number" or value ~= value then
		count(report.Skips, SKIP.Currency)
		return nil
	end
	local balance = math.max(0, math.floor(value))
	if balance > MAX_BALANCE then
		count(report.Skips, SKIP.CurrencyCapped)
		return MAX_BALANCE
	end
	return balance
end
-- Class
-- what superhero life kept of a player, turned into what's kept of one here. it asks nobody anything: the values go
-- in the way the stores had them + what comes out is the patch along with what was made of them. no value is ever
-- trusted to be what the old place would have written, + none makes it throw
local Module = {}

Module.SKIP = SKIP
Module.SHAPE = SHAPE
Module.ROW_COUNT = ROW_COUNT

-- whether a character is one that was brought over, as opposed to one that was made here
function Module.getIfConverted(character: Character): boolean
	return string.sub(character.Id, 1, #ID_PREFIX) == ID_PREFIX
end

-- the id of the character a row of the old list came over as
function Module.getId(rowIndex: number): string
	return `{ID_PREFIX}{rowIndex}`
end

-- a player the stores hold nothing of gets an empty patch. the names of the characters are the way they were saved,
-- cut to length: the old place had them filtered as they were shown, whoever stores them sees to it first
function Module.convert(stored: Stored): (SavePatch, Report)
	local report: Report = {
		Skips = {},
		Shapes = {},
	}
	local patch: SavePatch = {}
	local section: SHL1Patch = {}

	local rows = readRows(stored.Characters, report)
	local characters: { Character } = {}
	local activeId: string? = nil
	for rowIndex = 1, if next(rows) ~= nil then ROW_COUNT else 0 do
		local row = rows[rowIndex]
		local character: Character?, isPeaceful: boolean? = nil, nil
		if row == nil then
			count(report.Shapes, SHAPE.RowEmpty)
		else
			count(report.Shapes, SHAPE.Row)
			character, isPeaceful = newCharacter(rowIndex, row, report)
		end
		-- the first of them is the one that's out: the old place had nobody come back as anybody, a visit began in
		-- its creator. whether its player sat fights out was the character's to say there, here it's the player's
		if character and not activeId then
			activeId = character.Id
			if isPeaceful ~= nil then
				section.IsPeaceful = isPeaceful
				if isPeaceful then
					count(report.Shapes, SHAPE.Peaceful)
				end
			end
		end
		-- a row nothing came out of is the slot nobody made a character in yet
		table.insert(characters, character or CharacterSlotUtil.newBlank())
	end
	if activeId then
		patch.Characters = characters
		patch.ActiveCharacterId = activeId
	end

	if stored.Currency ~= nil then
		local credits = toBalance(stored.Currency, report)
		if credits then
			patch.Balances = {
				Credits = credits,
				Gems = ProductDefinition.STARTING_BALANCES.Gems,
			}
		end
	end

	-- the old place only ever wrote it for somebody it had seen in the group
	if stored.Group == true then
		section.IsGroupPerkGranted = true
	elseif stored.Group == false then
		count(report.Shapes, SHAPE.GroupOff)
	elseif stored.Group ~= nil then
		count(report.Skips, SKIP.Group)
	end

	if next(section) ~= nil then
		patch.SHL1 = section
	end
	TableUtil.deepFreeze(patch)
	TableUtil.deepFreeze(report)
	return patch, report
end

return Module
