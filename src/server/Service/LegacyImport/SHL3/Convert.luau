--!strict
-- Services
local HttpService = game:GetService("HttpService")
-- Packages
local IndexUtil = require("@game/ReplicatedStorage/Packages/IndexUtil")
local TableUtil = require("@game/ReplicatedStorage/Packages/TableUtil")
local Type = require("@game/ReplicatedStorage/Packages/Type")
-- Modules
local AccessDefinition = require("@game/ReplicatedStorage/Shared/Definition/Access")
local ApartmentDefinition = require("@game/ReplicatedStorage/Shared/Definition/Apartment")
local AppearanceConstructor = require("@game/ReplicatedStorage/Shared/Constructor/Character/Identity/Appearance")
local CharacterEditorDefinition = require("@game/ReplicatedStorage/Shared/Definition/CharacterEditor")
local CharacterShareUtil = require("@game/ReplicatedStorage/Shared/Util/CharacterEditor/Share")
local CodeDefinition = require("@game/ServerScriptService/Server/Definition/Code")
local IdentityConstructor = require("@game/ReplicatedStorage/Shared/Constructor/Character/Identity")
local ItemAppearanceDefinition = require("@game/ReplicatedStorage/Shared/Definition/Appearance/Item")
local PatternAppearanceDefinition = require("@game/ReplicatedStorage/Shared/Definition/Appearance/Pattern")
local PowerDefinition = require("@game/ReplicatedStorage/Shared/Definition/Power")
local ProductDefinition = require("@game/ReplicatedStorage/Shared/Definition/Product")
-- Types
local AppearanceType = require("@game/ReplicatedStorage/Shared/Type/Character/Identity/Appearance")
local CharacterType = require("@game/ReplicatedStorage/Shared/Type/Character")
local EconomyType = require("@game/ReplicatedStorage/Shared/Type/Economy")
local IdentityType = require("@game/ReplicatedStorage/Shared/Type/Character/Identity")
local LegacyImportType = require("@game/ServerScriptService/Server/Type/LegacyImport")
type Character = CharacterType.Character
type Power = CharacterType.Power
type Identity = IdentityType.Identity
type Item = AppearanceType.Item
type Scale = AppearanceType.Scale
type TextureGroup = AppearanceType.TextureGroup
type TextureGroupKey = AppearanceType.TextureGroupKey
type Listing = EconomyType.Listing
type Owned = EconomyType.Owned
type SavePatch = LegacyImportType.SavePatch
type SHL3Patch = LegacyImportType.SHL3Patch
-- what the five stores that are brought over hold for a player, each the way it was read: nil where a store holds
-- nothing. none of it was checked yet, a value can be anything at all
export type Stored = {
	Characters: unknown,
	Assets: unknown,
	Credits: unknown,
	Apartment: unknown,
	Codes: unknown,
}
-- how often something came up in the values of one player, by its code. a code says what it was, never what it held
export type Tally = { [string]: number }
-- what a pass made of a player beside the patch: what didn't make it over or came out as something else, + how the
-- values were put. only the first is ever a loss
export type Report = {
	Skips: Tally,
	Shapes: Tally,
}
-- an entry the way the catalogue file of the game spells it: what the old place called a thing + the shelf it kept
-- it on, + what it is here. a suit is a piece for every limb it was worn on
type CatalogueEntry = {
	LegacyName: string,
	LegacyCategory: string,
	ItemIds: { string },
	LimbItemIds: { [string]: string }?,
}
type Catalogue = {
	Entries: { CatalogueEntry },
	Extras: { CatalogueEntry },
}
-- a pattern the way the catalogue file spells it: the image the old place drew it from, + the material where it's
-- no image at all
type CataloguePattern = {
	Key: string,
	Name: string,
	LegacyAssetId: number,
	Material: string?,
}
-- how the color of a texture group is drawn: plain, glowing, or under one of the patterns
type Finish = {
	Material: Enum.Material,
	Pattern: string?,
}
-- the catalogue by the names of the old place
type Source = {
	-- the entries of a shelf by their name
	Shelves: { [string]: { [string]: CatalogueEntry } },
	-- what a limb is in without a suit piece on, by the name of the limb
	BareLimbIds: { [string]: string },
	-- what the game holds back, by its name
	Listings: { [string]: Listing },
	-- every other name a list of what somebody had could hold: what's anybody's
	IsFree: { [string]: true },
	PowerIds: { [string]: string },
	-- by the id of the image
	Finishes: { [number]: Finish },
}
-- where a record keeps the color + the pattern of a texture group
type Channel = {
	Color: number?,
	Pattern: number?,
}
-- Constants
local isCatalogue = Type.interface({
	Entries = Type.array(Type.interface({
		LegacyName = Type.string,
		LegacyCategory = Type.string,
		ItemIds = Type.array(Type.string),
		LimbItemIds = Type.optional(Type.map(Type.string, Type.string)),
	})),
	Extras = Type.array(Type.interface({
		LegacyName = Type.string,
		LegacyCategory = Type.string,
		ItemIds = Type.array(Type.string),
		LimbItemIds = Type.optional(Type.map(Type.string, Type.string)),
	})),
})
local isCataloguePatterns = Type.array(Type.interface({
	Key = Type.string,
	Name = Type.string,
	LegacyAssetId = Type.integer,
	Material = Type.optional(Type.string),
}))
-- something of the player's that didn't come over, or came over as something else
local SKIP = table.freeze({
	CharactersNotList = "shl3/characters/not-a-list",
	CharactersThrew = "shl3/characters/threw",
	SlotPastLast = "shl3/slot/past-last",
	SlotNotList = "shl3/slot/not-a-list",
	SlotNoIdentity = "shl3/slot/identity-missing",
	SlotIdRepeated = "shl3/slot/id-repeated",
	SlotInvalid = "shl3/slot/invalid",
	SlotThrew = "shl3/slot/threw",
	ItemNotText = "shl3/item/not-text",
	ItemName = "shl3/item/unknown-name",
	ItemUnowned = "shl3/item/not-owned",
	ItemMissing = "shl3/item/not-in-library",
	LimbPiece = "shl3/limb/no-such-piece",
	AccessoriesNotList = "shl3/accessories/not-a-list",
	AccessoryTwice = "shl3/accessory/worn-twice",
	Pattern = "shl3/pattern/unknown",
	PatternNoPlace = "shl3/pattern/no-place",
	Color = "shl3/color/unreadable",
	ColorOutOfRange = "shl3/color/out-of-range",
	Size = "shl3/size/not-offered",
	TextNotText = "shl3/text/not-text",
	NameCut = "shl3/name/cut",
	BackstoryCut = "shl3/backstory/cut",
	PowersNotList = "shl3/powers/not-a-list",
	PowerNotText = "shl3/power/not-text",
	PowerName = "shl3/power/unknown-name",
	PowerUnowned = "shl3/power/not-owned",
	PowerTwice = "shl3/power/held-twice",
	PowerPastLimit = "shl3/power/past-limit",
	PowerLoadout = "shl3/power/loadout",
	AssetsNotList = "shl3/assets/not-a-list",
	AssetsThrew = "shl3/assets/threw",
	AssetNotPair = "shl3/asset/not-a-pair",
	AssetName = "shl3/asset/unknown-name",
	Credits = "shl3/credits/not-a-number",
	CreditsCapped = "shl3/credits/capped",
	Apartment = "shl3/apartment/unknown",
	CodesNotList = "shl3/codes/not-a-list",
	Code = "shl3/code/unknown",
	PatchInvalid = "shl3/patch/invalid",
})
-- how a value was put. nothing is lost by any of these
local SHAPE = table.freeze({
	NoCharacters = "shl3/shape/no-characters",
	Character = "shl3/shape/character",
	RecordEarlier = "shl3/shape/record-of-an-earlier-build",
	IdMadeUp = "shl3/shape/id-made-up",
	OwnColors = "shl3/shape/identities-in-own-colors",
	LimbBare = "shl3/shape/limb-without-a-piece",
	Pattern = "shl3/shape/pattern",
	Glow = "shl3/shape/glow",
	AssetBought = "shl3/shape/asset-bought",
	AssetFree = "shl3/shape/asset-anybody-has",
	AssetTwice = "shl3/shape/asset-listed-twice",
	CreditsWhole = "shl3/shape/credits",
	Apartment = "shl3/shape/apartment",
	NoApartment = "shl3/shape/no-apartment",
	Code = "shl3/shape/code",
})
-- where a slot keeps what, the way the old place wrote one out. 10 is a word it left in the place of something it
-- took out, 18 + 19 said whether the identities share a skin + a hair color: here that's read off the colors
local RECORD = table.freeze({
	Backstory = 1,
	Id = 2,
	EyeColor = 3,
	Eyes = 4,
	FacialHair = 5,
	HairColor = 6,
	HairPattern = 7,
	Hair = 8,
	Height = 9,
	Mouth = 11,
	SkinColor = 12,
	SkinPattern = 13,
	Width = 14,
	Super = 15,
	Secret = 16,
	Powers = 17,
	Length = 19,
})
-- the hero of a slot. its limbs come after the cape, each under its name
local SUPER = table.freeze({
	Name = 1,
	Cape = 2,
	CapeColor = 3,
	CapePattern = 4,
	FirstLimb = 5,
	SkinColor = 12,
	HairColor = 13,
	Accessories = 14,
})
local LIMB = table.freeze({
	Name = 1,
	Suit = 2,
})
local ACCESSORY_NAME = 1
-- the civilian of a slot
local SECRET = table.freeze({
	Name = 1,
	Glasses = 2,
	Hat = 3,
	Pants = 4,
	Shirt = 9,
	SkinColor = 14,
	HairColor = 15,
})
-- a power is its name + two colors the old place never read back
local POWER_NAME = 1
-- what's worn of a suit takes its three colors + their patterns from the record of its limb, the layer under it is
-- the base
local LIMB_CHANNELS: { [TextureGroupKey]: Channel } = table.freeze({
	Primary = table.freeze({ Color = 6, Pattern = 3 }),
	Secondary = table.freeze({ Color = 7, Pattern = 4 }),
	Tertiary = table.freeze({ Color = 8, Pattern = 5 }),
})
-- an emblem is kept like a limb, with nothing under it
local EMBLEM_CHANNELS: { [TextureGroupKey]: Channel } = table.freeze({
	Primary = table.freeze({ Color = 6, Pattern = 3 }),
	Secondary = table.freeze({ Color = 7, Pattern = 4 }),
})
local EMBLEM_BASE_PATTERN = 5
local ACCESSORY_CHANNELS: { [TextureGroupKey]: Channel } = table.freeze({
	Primary = table.freeze({ Color = 4, Pattern = 2 }),
	Secondary = table.freeze({ Color = 5, Pattern = 3 }),
})
-- a cape had the one color, both of its layers were drawn in it
local CAPE_CHANNELS: { [TextureGroupKey]: Channel } = table.freeze({
	Primary = table.freeze({ Color = SUPER.CapeColor, Pattern = SUPER.CapePattern }),
	Secondary = table.freeze({ Color = SUPER.CapeColor, Pattern = SUPER.CapePattern }),
})
-- clothes are a main color + a detail
local PANTS_CHANNELS: { [TextureGroupKey]: Channel } = table.freeze({
	Primary = table.freeze({ Color = 6, Pattern = 8 }),
	Secondary = table.freeze({ Color = 5, Pattern = 7 }),
})
local SHIRT_CHANNELS: { [TextureGroupKey]: Channel } = table.freeze({
	Primary = table.freeze({ Color = 11, Pattern = 12 }),
	Secondary = table.freeze({ Color = 10, Pattern = 13 }),
})
local EYE_CHANNELS: { [TextureGroupKey]: Channel } = table.freeze({
	Primary = table.freeze({ Color = RECORD.EyeColor }),
})
-- glasses, a hat + a mouth come the way they were made
local NO_CHANNELS: { [TextureGroupKey]: Channel } = table.freeze({})
-- the shelves of the old place the fields of a record name something on
local SHELF = table.freeze({
	Hair = "Hair",
	FacialHair = "FacialHair",
	Eyes = "Eyes",
	Mouths = "Mouths",
	Suits = "Suits",
	Emblems = "Emblems",
	Capes = "Capes",
	Accessories = "Accessories",
	Shirts = "Shirts",
	Pants = "Pants",
	Glasses = "Glasses",
	Hats = "Hats",
})
-- the limbs of a suit, in the order their pieces go on
local LIMB_NAMES = table.freeze({ "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg", "Head" })
local EMBLEM_LIMB_NAME = "Emblem"
-- the entry that's no suit: what a limb is in under one + without one
local BARE_SUIT_NAME = "Bodysuit"
-- a name that was on every list of the old place + never stood for anything it had
local EMPTY_ASSET_NAMES = table.freeze({ "Suspenders" })
-- what the old place kept of a pattern is the image of its swatch, as the swatch named it the day it was picked.
-- these went by the name of an upload of the place, any other by the id of an image
local PATTERN_KEYS_BY_IMAGE: { [string]: string } = table.freeze({
	["rbxgameasset://Images/circuit (1)"] = "circuits",
	["rbxgameasset://Images/fur"] = "fur",
	["rbxgameasset://Images/honeycomb"] = "honeycomb",
	["rbxgameasset://Images/leather"] = "leather",
	["rbxgameasset://Images/leopardfur (1)"] = "leopard",
	["rbxgameasset://Images/pinstriped"] = "pinstriped",
	["rbxgameasset://Images/scales (2)"] = "scales",
})
-- every way an image is named by its id
local IMAGE_ID_FORMATS = table.freeze({ "^http://www%.roblox%.com/asset/%?id=(%d+)$", "^rbxassetid://(%d+)$" })
-- the group whatever is made of hair is colored by
local HAIR_GROUP_KEY: TextureGroupKey = "Hair"
-- the swatch that took a pattern off again
local PLAIN_TEXTURE = "Plastic"
local PLAIN_MATERIAL = Enum.Material.SmoothPlastic
local PLAIN_FINISH: Finish = table.freeze({ Material = PLAIN_MATERIAL })
-- what the old place made of a color it had nothing for
local NO_COLOR = Color3.fromRGB(160, 160, 160)
-- three numbers with commas between them, the way the engine writes a color out
local COLOR_FORMAT = "^%s*([^,]-)%s*,%s*([^,]-)%s*,%s*([^,]-)%s*$"
-- a character that came over says so by its id: the number the old place gave it + that it wasn't made here. a pass
-- that comes back fixed finds by it what an earlier one brought
local ID_PREFIX = "legacy_"
local ID_FORMAT = "%.0f"
local MADE_UP_ID_FORMAT = "slot-%d"
-- no save held more slots or a hero more powers than the passes for them unlock, one a client tampered with can
local MAX_SLOT_COUNT = ProductDefinition.getCharacterSlotCount({ "ExtraCharacterSlots" })
local MAX_POWER_COUNT = PowerDefinition.PASS_LIMIT
local MAX_NAME_LENGTH = CharacterEditorDefinition.MAX_NAME_LENGTH
local MAX_BACKSTORY_LENGTH = CharacterEditorDefinition.MAX_BACKSTORY_LENGTH
local SCALE = CharacterEditorDefinition.SCALE
local SCALE_EPSILON = CharacterEditorDefinition.SCALE_EPSILON
-- the largest whole number a save holds without rounding it
local MAX_BALANCE = 2 ^ 53
-- Variables
-- References
-- rojo turns each json file of the game's data into a module
local CatalogueModule = IndexUtil.waitForPath("game/ServerScriptService/Data/catalogue/entry") :: ModuleScript
local PatternModule = IndexUtil.waitForPath("game/ServerScriptService/Data/catalogue/pattern") :: ModuleScript
-- Private Functions
local function count(tally: Tally, code: string, amount: number?)
	tally[code] = (tally[code] or 0) + (amount or 1)
end

-- what a list holds at a place, nil for anything that isn't a list
local function at(value: unknown, index: number): unknown
	if type(value) ~= "table" then
		return nil
	end
	return (value :: { [unknown]: unknown })[index]
end

-- the last place of a list that holds something: json has null where a list had a hole, so one that's read back can
-- skip an index
local function getLength(list: { [unknown]: unknown }): number
	local length = 0
	for key in list do
		if type(key) == "number" and key >= 1 and key % 1 == 0 and key > length then
			length = key
		end
	end
	return length
end

local function getIfFinite(number: number): boolean
	return number == number and math.abs(number) ~= math.huge
end

-- a store that holds json holds a list. one that holds the list itself is read as well, nil for anything else
local function toList(value: unknown): { [unknown]: unknown }?
	local list: unknown = value
	if type(value) == "string" then
		local success, decoded = pcall(function(): unknown
			return HttpService:JSONDecode(value)
		end)
		list = if success then decoded else nil
	end
	return if type(list) == "table" then list :: { [unknown]: unknown } else nil
end

-- the tables are read as the server starts: one that's off stops it, not the first player who comes back
local function newSource(): Source
	local catalogue = require(CatalogueModule) :: unknown
	assert(isCatalogue(catalogue))
	local patterns = require(PatternModule) :: unknown
	assert(isCataloguePatterns(patterns))
	local source: Source = {
		Shelves = {},
		BareLimbIds = {},
		Listings = {},
		IsFree = {},
		PowerIds = {},
		Finishes = {},
	}
	for _, shelfName: string in SHELF :: { [string]: string } do
		source.Shelves[shelfName] = {}
	end
	for _, entry in (catalogue :: Catalogue).Entries do
		local shelf = source.Shelves[entry.LegacyCategory]
		assert(shelf, `"{entry.LegacyName}" is on the shelf "{entry.LegacyCategory}", which no record names`)
		assert(shelf[entry.LegacyName] == nil, `two entries are called "{entry.LegacyName}"`)
		shelf[entry.LegacyName] = entry
		source.IsFree[entry.LegacyName] = true
	end
	for _, entry in (catalogue :: Catalogue).Extras do
		if entry.LegacyName == BARE_SUIT_NAME then
			source.BareLimbIds = entry.LimbItemIds or {}
		end
	end
	for _, limbName in LIMB_NAMES do
		local bareId = source.BareLimbIds[limbName]
		-- a head goes bare, it's the one limb with nothing under its piece
		assert(bareId == nil or ItemAppearanceDefinition.get(bareId).IsOk, `the bare "{limbName}" isn't in the library`)
	end
	for _, pattern in patterns :: { CataloguePattern } do
		local isGlow = pattern.Material ~= nil
		assert(isGlow or PatternAppearanceDefinition.get(pattern.Key).IsOk, `no pattern "{pattern.Key}"`)
		source.Finishes[pattern.LegacyAssetId] = if isGlow
			then { Material = Enum.Material.Neon }
			else { Material = PLAIN_MATERIAL, Pattern = pattern.Key }
		source.IsFree[pattern.Name] = true
	end
	for _, key in PATTERN_KEYS_BY_IMAGE do
		assert(PatternAppearanceDefinition.get(key).IsOk, `no pattern "{key}"`)
	end
	for _, definition in PowerDefinition.list() do
		assert(source.PowerIds[definition.Name] == nil, `two powers are called "{definition.Name}"`)
		source.PowerIds[definition.Name] = definition.Id
		source.IsFree[definition.Name] = true
	end
	for _, name in EMPTY_ASSET_NAMES do
		source.IsFree[name] = true
	end
	-- a listing goes by the name the old place sold it under, which is the one a list of what somebody had holds
	for _, listing in AccessDefinition.list() do
		assert(source.Listings[listing.Name] == nil, `two listings are called "{listing.Name}"`)
		assert(source.IsFree[listing.Name] or listing.PowerId, `the listing "{listing.Name}" is of nothing here`)
		source.Listings[listing.Name] = listing
		source.IsFree[listing.Name] = nil
	end
	TableUtil.deepFreeze(source)
	return source
end
local SOURCE: Source = newSource()

-- a color the way the old place wrote one out, each channel held to what a color has. nil for one that was never
-- written or can't be read
local function toColor(value: unknown, report: Report): Color3?
	if value == nil or value == "" then
		return nil
	end
	if type(value) ~= "string" then
		count(report.Skips, SKIP.Color)
		return nil
	end
	local red, green, blue = string.match(value, COLOR_FORMAT)
	local r: number? = if red then tonumber(red) else nil
	local g: number? = if green then tonumber(green) else nil
	local b: number? = if blue then tonumber(blue) else nil
	if not r or not g or not b or r ~= r or g ~= g or b ~= b then
		count(report.Skips, SKIP.Color)
		return nil
	end
	if math.min(r, g, b) < 0 or math.max(r, g, b) > 1 then
		count(report.Skips, SKIP.ColorOutOfRange)
	end
	return Color3.new(math.clamp(r, 0, 1), math.clamp(g, 0, 1), math.clamp(b, 0, 1))
end

-- whether a field that keeps a pattern holds one
local function getIfPatterned(value: unknown): boolean
	return value ~= nil and value ~= "" and value ~= PLAIN_TEXTURE
end

-- how a color is drawn, from the image the old place kept of its pattern
local function toFinish(value: unknown, report: Report): Finish
	if not getIfPatterned(value) then
		return PLAIN_FINISH
	end
	local finish: Finish? = nil
	if type(value) == "string" then
		local key = PATTERN_KEYS_BY_IMAGE[value]
		if key then
			finish = { Material = PLAIN_MATERIAL, Pattern = key }
		end
		for _, format in IMAGE_ID_FORMATS do
			local digits = string.match(value, format)
			local id: number? = if digits then tonumber(digits) else nil
			finish = finish or (if id then SOURCE.Finishes[id] else nil)
		end
	end
	if not finish then
		count(report.Skips, SKIP.Pattern)
		return PLAIN_FINISH
	end
	count(report.Shapes, if finish.Pattern then SHAPE.Pattern else SHAPE.Glow)
	return finish
end

-- the entry a field of a record names on a shelf, nil where it names nothing or nothing that's there
local function findEntry(shelfName: string, name: unknown, report: Report): CatalogueEntry?
	if name == nil or name == "" then
		return nil
	end
	if type(name) ~= "string" then
		count(report.Skips, SKIP.ItemNotText)
		return nil
	end
	local entry = SOURCE.Shelves[shelfName][name]
	if not entry then
		count(report.Skips, SKIP.ItemName)
	end
	return entry
end

-- puts an item on in the colors + patterns the record has for the groups of it. one that was never theirs to wear
-- stays off: the old place stored what a client handed it, whatever that had on
local function wear(
	items: { Item },
	itemId: string?,
	record: unknown,
	channels: { [TextureGroupKey]: Channel },
	owned: Owned,
	report: Report
): boolean
	if not itemId then
		return false
	end
	local definitionRes = ItemAppearanceDefinition.get(itemId)
	if definitionRes.IsErr then
		count(report.Skips, SKIP.ItemMissing)
		return false
	end
	if not AccessDefinition.getIfOwned(owned, itemId) then
		count(report.Skips, SKIP.ItemUnowned)
		return false
	end
	local item: Item = {
		DefinitionId = itemId,
		TextureGroups = {},
	}
	for _, key: TextureGroupKey in definitionRes.Value.TextureGroups do
		local channel = channels[key]
		if not channel or not channel.Color then
			continue
		end
		local finish = if channel.Pattern then toFinish(at(record, channel.Pattern), report) else PLAIN_FINISH
		item.TextureGroups[key] = {
			Color = toColor(at(record, channel.Color), report) or NO_COLOR,
			Material = finish.Material,
			Transparency = 0,
			Pattern = finish.Pattern,
		}
	end
	table.insert(items, item)
	return true
end

-- what a field names on a shelf, put on. nothing is worn where it names nothing
local function wearNamed(
	items: { Item },
	shelfName: string,
	name: unknown,
	record: unknown,
	channels: { [TextureGroupKey]: Channel },
	owned: Owned,
	report: Report
)
	local entry = findEntry(shelfName, name, report)
	if entry then
		wear(items, entry.ItemIds[1], record, channels, owned, report)
	end
end

-- a head of hair or a beard, in the hair color of the identity it's worn by: the two of a slot could each have
-- theirs, + the old place dyed whatever was made of hair in it
local function wearHair(items: { Item }, shelfName: string, name: unknown, color: Color3, owned: Owned, report: Report)
	local entry = findEntry(shelfName, name, report)
	if not entry or not wear(items, entry.ItemIds[1], nil, NO_CHANNELS, owned, report) then
		return
	end
	items[#items].TextureGroups[HAIR_GROUP_KEY] = {
		Color = color,
		Material = PLAIN_MATERIAL,
		Transparency = 0,
	}
end

-- the record of a limb of the hero, which goes by its name wherever it sits behind the cape
local function findLimb(super: unknown, limbName: string): unknown
	if type(super) ~= "table" then
		return nil
	end
	for index = SUPER.FirstLimb, getLength(super :: { [unknown]: unknown }) do
		local limb = at(super, index)
		if at(limb, LIMB.Name) == limbName then
			return limb
		end
	end
	return nil
end

-- the piece of a suit that goes on a limb, or what the limb is in under one where the record names none it can
-- wear: no limb but the head is ever left bare
local function wearLimb(items: { Item }, super: unknown, limbName: string, owned: Owned, report: Report)
	local limb = findLimb(super, limbName)
	local entry = findEntry(SHELF.Suits, at(limb, LIMB.Suit), report)
	local limbItemIds: { [string]: string } = if entry and entry.LimbItemIds then entry.LimbItemIds else {}
	local itemId = limbItemIds[limbName]
	if entry and not itemId then
		count(report.Skips, SKIP.LimbPiece)
	end
	if wear(items, itemId, limb, LIMB_CHANNELS, owned, report) then
		return
	end
	count(report.Shapes, SHAPE.LimbBare)
	wear(items, SOURCE.BareLimbIds[limbName], limb, LIMB_CHANNELS, owned, report)
end

-- one of each: the old place let the same extra be put on over + over, a look holds an item once
local function wearAccessories(items: { Item }, accessories: unknown, owned: Owned, report: Report)
	if accessories == nil then
		return
	end
	if type(accessories) ~= "table" then
		count(report.Skips, SKIP.AccessoriesNotList)
		return
	end
	local isWorn: { [string]: true } = {}
	for index = 1, getLength(accessories :: { [unknown]: unknown }) do
		local accessory = at(accessories, index)
		local entry = findEntry(SHELF.Accessories, at(accessory, ACCESSORY_NAME), report)
		if not entry then
			continue
		end
		if isWorn[entry.LegacyName] then
			count(report.Skips, SKIP.AccessoryTwice)
			continue
		end
		if wear(items, entry.ItemIds[1], accessory, ACCESSORY_CHANNELS, owned, report) then
			isWorn[entry.LegacyName] = true
		end
	end
end

local function clip(text: string, maxLength: number): string
	local cutOff = utf8.offset(text, maxLength + 1)
	return if cutOff then string.sub(text, 1, cutOff - 1) else text
end

-- a text of a slot, cut to what the game keeps of one. the old place cut what was typed + never what it made up
-- itself: a backstory it dealt runs longer than any that was written, + ends with its last whole word here the way
-- one that's dealt here does
local function toText(value: unknown, maxLength: number, cutCode: string, isWordKept: boolean, report: Report): string
	if value == nil then
		return ""
	end
	local length = if type(value) == "string" then utf8.len(value) else nil
	if type(value) ~= "string" or not length then
		count(report.Skips, SKIP.TextNotText)
		return ""
	end
	if length <= maxLength then
		return value
	end
	count(report.Skips, cutCode)
	if not isWordKept then
		return clip(value, maxLength)
	end
	-- one character more than fits: a word that ends right at the limit is still whole
	return string.match(clip(value, maxLength + 1), "^(.*%S)%s+%S*$") or clip(value, maxLength)
end

-- a size is kept when it's one the game offers, any other is the size a body starts at: the same is asked of a
-- character that's saved here
local function toScale(height: unknown, width: unknown, report: Report): Scale?
	if not SCALE then
		return nil
	end
	if type(height) == "number" and type(width) == "number" and getIfFinite(height) and getIfFinite(width) then
		local isHeightOffered, isRatioOffered = false, false
		for _, offered in SCALE.Heights do
			isHeightOffered = isHeightOffered or math.abs(height - offered) < SCALE_EPSILON
		end
		for _, ratio in SCALE.WidthRatios do
			isRatioOffered = isRatioOffered or (isHeightOffered and math.abs(width / height - ratio) < SCALE_EPSILON)
		end
		if isRatioOffered then
			return { Height = height, Width = width }
		end
	end
	count(report.Skips, SKIP.Size)
	return SCALE.Default
end

-- the powers a slot holds, each once + no more of them than the pass for them allows. one that had to be bought +
-- wasn't stays behind like anything else that was never theirs
local function toPowers(value: unknown, owned: Owned, report: Report): { Power }
	local powers: { Power } = {}
	if value == nil then
		return powers
	end
	if type(value) ~= "table" then
		count(report.Skips, SKIP.PowersNotList)
		return powers
	end
	local ids: { string } = {}
	for index = 1, getLength(value :: { [unknown]: unknown }) do
		local name = at(at(value, index), POWER_NAME)
		-- the old place passed over a power without a name as well
		if name == nil then
			continue
		end
		local id = if type(name) == "string" then SOURCE.PowerIds[name] else nil
		if type(name) ~= "string" then
			count(report.Skips, SKIP.PowerNotText)
		elseif not id then
			count(report.Skips, SKIP.PowerName)
		elseif not AccessDefinition.getIfOwned(owned, id) then
			count(report.Skips, SKIP.PowerUnowned)
		elseif table.find(ids, id) then
			count(report.Skips, SKIP.PowerTwice)
		elseif #ids >= MAX_POWER_COUNT then
			count(report.Skips, SKIP.PowerPastLimit)
		else
			table.insert(ids, id)
			table.insert(powers, { Id = id })
		end
	end
	-- what a character may hold is one question of the powers of the game, a save + an editor ask the same one
	if PowerDefinition.getLoadoutError(ids, MAX_POWER_COUNT) then
		count(report.Skips, SKIP.PowerLoadout, #powers)
		return {}
	end
	return powers
end

-- the id a slot comes over under. the old place numbered its slots, one whose number can't be read goes by where
-- it sat
local function toId(value: unknown, index: number, report: Report): string
	if type(value) == "number" and getIfFinite(value) then
		return ID_PREFIX .. string.format(ID_FORMAT, value)
	end
	count(report.Shapes, SHAPE.IdMadeUp)
	return ID_PREFIX .. string.format(MADE_UP_ID_FORMAT, index)
end

-- the color of an identity's skin or hair. a build before the last kept one of each for the whole slot, which is
-- where a record of it still has them
local function toIdentityColor(value: unknown, earlierValue: unknown, report: Report): Color3
	return toColor(value, report) or toColor(earlierValue, report) or NO_COLOR
end

local function newIdentity(name: string, backstory: string, items: { Item }, skinColor: Color3, scale: Scale?): Identity
	local identity = TableUtil.deepCopy(IdentityConstructor.new())
	identity.Profile.Name = name
	identity.Profile.Backstory = backstory
	identity.Appearance.Items = items
	identity.Appearance.SkinColor = skinColor
	identity.Appearance.Scale = scale
	identity.Appearance = AppearanceConstructor.fix(identity.Appearance)
	return identity
end

-- a slot of the old place as a character: its hero in the pieces of up to six suits, its civilian in plain clothes,
-- + the hair, the face, the size + the story they share. nil for a slot neither identity of which can be read
local function newCharacter(record: unknown, index: number, owned: Owned, report: Report): Character?
	if type(record) ~= "table" then
		count(report.Skips, SKIP.SlotNotList)
		return nil
	end
	local super, secret = at(record, RECORD.Super), at(record, RECORD.Secret)
	if type(super) ~= "table" or type(secret) ~= "table" then
		count(report.Skips, SKIP.SlotNoIdentity)
		return nil
	end
	if getLength(record :: { [unknown]: unknown }) < RECORD.Length then
		count(report.Shapes, SHAPE.RecordEarlier)
	end
	-- the old place drew a pattern on nothing but what's worn: the fields it kept for hair, for skin + for under an
	-- emblem stayed empty
	local emblem = findLimb(super, EMBLEM_LIMB_NAME)
	for _, patternIndex in { RECORD.HairPattern, RECORD.SkinPattern } do
		if getIfPatterned(at(record, patternIndex)) then
			count(report.Skips, SKIP.PatternNoPlace)
		end
	end
	if getIfPatterned(at(emblem, EMBLEM_BASE_PATTERN)) then
		count(report.Skips, SKIP.PatternNoPlace)
	end
	local earlierHairColor, earlierSkinColor = at(record, RECORD.HairColor), at(record, RECORD.SkinColor)
	local superSkinColor = toIdentityColor(at(super, SUPER.SkinColor), earlierSkinColor, report)
	local secretSkinColor = toIdentityColor(at(secret, SECRET.SkinColor), earlierSkinColor, report)
	local superHairColor = toIdentityColor(at(super, SUPER.HairColor), earlierHairColor, report)
	local secretHairColor = toIdentityColor(at(secret, SECRET.HairColor), earlierHairColor, report)
	if superSkinColor ~= secretSkinColor or superHairColor ~= secretHairColor then
		count(report.Shapes, SHAPE.OwnColors)
	end

	-- what both identities wear: they're one person
	local function wearShared(items: { Item }, hairColor: Color3, sharedReport: Report)
		wearHair(items, SHELF.Hair, at(record, RECORD.Hair), hairColor, owned, sharedReport)
		wearHair(items, SHELF.FacialHair, at(record, RECORD.FacialHair), hairColor, owned, sharedReport)
		wearNamed(items, SHELF.Eyes, at(record, RECORD.Eyes), record, EYE_CHANNELS, owned, sharedReport)
		wearNamed(items, SHELF.Mouths, at(record, RECORD.Mouth), nil, NO_CHANNELS, owned, sharedReport)
	end

	local superItems: { Item } = {}
	wearShared(superItems, superHairColor, report)
	for _, limbName in LIMB_NAMES do
		wearLimb(superItems, super, limbName, owned, report)
	end
	wearNamed(superItems, SHELF.Emblems, at(emblem, LIMB.Suit), emblem, EMBLEM_CHANNELS, owned, report)
	wearNamed(superItems, SHELF.Capes, at(super, SUPER.Cape), super, CAPE_CHANNELS, owned, report)
	wearAccessories(superItems, at(super, SUPER.Accessories), owned, report)

	-- what's shared was counted with the hero, the same things aren't said twice of a slot
	local secretItems: { Item } = {}
	wearShared(secretItems, secretHairColor, { Skips = {}, Shapes = {} })
	wearNamed(secretItems, SHELF.Shirts, at(secret, SECRET.Shirt), secret, SHIRT_CHANNELS, owned, report)
	wearNamed(secretItems, SHELF.Pants, at(secret, SECRET.Pants), secret, PANTS_CHANNELS, owned, report)
	wearNamed(secretItems, SHELF.Glasses, at(secret, SECRET.Glasses), nil, NO_CHANNELS, owned, report)
	wearNamed(secretItems, SHELF.Hats, at(secret, SECRET.Hat), nil, NO_CHANNELS, owned, report)

	local scale = toScale(at(record, RECORD.Height), at(record, RECORD.Width), report)
	local backstory = toText(at(record, RECORD.Backstory), MAX_BACKSTORY_LENGTH, SKIP.BackstoryCut, true, report)
	local superName = toText(at(super, SUPER.Name), MAX_NAME_LENGTH, SKIP.NameCut, false, report)
	local secretName = toText(at(secret, SECRET.Name), MAX_NAME_LENGTH, SKIP.NameCut, false, report)
	-- whatever the record made of it, what the identities of the game have the same is the hero's
	local character = CharacterShareUtil.apply({
		Id = toId(at(record, RECORD.Id), index, report),
		Powers = toPowers(at(record, RECORD.Powers), owned, report),
		Identities = {
			Main = newIdentity(superName, backstory, superItems, superSkinColor, scale),
			Secret = newIdentity(secretName, backstory, secretItems, secretSkinColor, scale),
		},
	}, "Main")
	if not CharacterType.Character(character) then
		count(report.Skips, SKIP.SlotInvalid)
		return nil
	end
	return character
end

-- every slot that can be read, in the order they were kept, up to as many as the pass for them unlocks. the old
-- place dropped a slot that had the id of one before it, so does this
local function toCharacters(value: unknown, owned: Owned, report: Report): { Character }
	local characters: { Character } = {}
	if value == nil then
		return characters
	end
	local records = toList(value)
	if not records then
		count(report.Skips, SKIP.CharactersNotList)
		return characters
	end
	local length = getLength(records)
	if length == 0 then
		count(report.Shapes, SHAPE.NoCharacters)
	end
	local isIdTaken: { [string]: true } = {}
	for index = 1, length do
		if #characters >= MAX_SLOT_COUNT then
			count(report.Skips, SKIP.SlotPastLast)
			continue
		end
		local success, character = pcall(newCharacter, records[index], index, owned, report)
		if not success then
			count(report.Skips, SKIP.SlotThrew)
		elseif character and isIdTaken[character.Id] then
			count(report.Skips, SKIP.SlotIdRepeated)
		elseif character then
			isIdTaken[character.Id] = true
			count(report.Shapes, SHAPE.Character)
			table.insert(characters, character)
		end
	end
	return characters
end

-- what the player bought of what the game holds back, from the list of everything they had. the list names a thing
-- + the shelf it was filed on, only the name is gone by: the old place filed some on the wrong one
local function toOwned(value: unknown, report: Report): Owned
	local owned: Owned = {
		ItemIds = {},
		PowerIds = {},
	}
	if value == nil then
		return owned
	end
	local entries = toList(value)
	if not entries then
		count(report.Skips, SKIP.AssetsNotList)
		return owned
	end
	for index = 1, getLength(entries) do
		local name = at(entries[index], 1)
		if type(name) ~= "string" then
			count(report.Skips, SKIP.AssetNotPair)
			continue
		end
		local listing = SOURCE.Listings[name]
		if not listing and SOURCE.IsFree[name] then
			count(report.Shapes, SHAPE.AssetFree)
			continue
		elseif not listing then
			count(report.Skips, SKIP.AssetName)
			continue
		end
		local powerId = listing.PowerId
		local ids: { string } = if powerId then { powerId } else listing.ItemIds or {}
		local held = if powerId then owned.PowerIds else owned.ItemIds
		if #ids > 0 and table.find(held, ids[1]) then
			count(report.Shapes, SHAPE.AssetTwice)
			continue
		end
		count(report.Shapes, SHAPE.AssetBought)
		for _, id in ids do
			table.insert(held, id)
		end
	end
	return owned
end

-- a balance is a whole number that's never under 0, the old place saw to neither
local function toBalance(value: unknown, report: Report): number?
	if type(value) ~= "number" or value ~= value then
		count(report.Skips, SKIP.Credits)
		return nil
	end
	local balance = math.clamp(math.floor(value), 0, MAX_BALANCE)
	if balance == math.floor(value) then
		count(report.Shapes, SHAPE.CreditsWhole)
	else
		count(report.Skips, SKIP.CreditsCapped)
	end
	return balance
end

-- the kind of flat a player had, by the name the old place kept of it. it kept an empty one for nobody's
local function toApartmentTier(value: unknown, report: Report): number?
	if value == "" then
		count(report.Shapes, SHAPE.NoApartment)
		return nil
	end
	for _, row in ApartmentDefinition.list() do
		if row.Id == value then
			count(report.Shapes, SHAPE.Apartment)
			return row.Tier
		end
	end
	count(report.Skips, SKIP.Apartment)
	return nil
end

-- the codes a player was paid for, by the word the old place kept of each. it only ever took the exact word
local function toCodeIds(value: unknown, report: Report): { string }
	local ids: { string } = {}
	if type(value) ~= "table" then
		count(report.Skips, SKIP.CodesNotList)
		return ids
	end
	for index = 1, getLength(value :: { [unknown]: unknown }) do
		local text = at(value, index)
		local id: string? = nil
		for _, definition in CodeDefinition.list() do
			if definition.Text == text then
				id = definition.Id
			end
		end
		if not id then
			count(report.Skips, SKIP.Code)
		elseif not table.find(ids, id) then
			count(report.Shapes, SHAPE.Code)
			table.insert(ids, id)
		end
	end
	return ids
end
-- Class
-- what the stores of superhero life 3's old place hold of a player, as what a save of this game takes of it. its
-- scripts wrote down whatever a client handed them: nothing a value holds is trusted to be what they would have
-- written, + none makes it throw
local Module = {}

Module.SKIP = SKIP
Module.SHAPE = SHAPE
Module.MAX_SLOT_COUNT = MAX_SLOT_COUNT

-- whether a character is one that was brought over, as opposed to one that was made here
function Module.getIfConverted(character: Character): boolean
	return string.sub(character.Id, 1, #ID_PREFIX) == ID_PREFIX
end

-- a player the stores hold nothing of gets an empty patch. the texts of the characters are the way they were kept,
-- cut to length: the old place left it to a client to have them filtered, whoever stores them sees to it first
function Module.convert(stored: Stored): (SavePatch, Report)
	local report: Report = {
		Skips = {},
		Shapes = {},
	}
	local patch: SavePatch = {}
	local section: SHL3Patch = {}

	-- what was bought goes first, a slot only comes over in what its player had
	local ownedSuccess, owned = pcall(toOwned, stored.Assets, report)
	if not ownedSuccess then
		count(report.Skips, SKIP.AssetsThrew)
		owned = { ItemIds = {}, PowerIds = {} }
	end
	if #owned.ItemIds > 0 then
		section.OwnedItemIds = owned.ItemIds
	end
	if #owned.PowerIds > 0 then
		section.OwnedPowerIds = owned.PowerIds
	end

	local charactersSuccess, characters = pcall(toCharacters, stored.Characters, owned, report)
	if not charactersSuccess then
		count(report.Skips, SKIP.CharactersThrew)
	elseif #characters > 0 then
		patch.Characters = characters
		-- the old place had nobody come back as anybody, a visit began among the slots
		patch.ActiveCharacterId = characters[1].Id
	end

	if stored.Credits ~= nil then
		local credits = toBalance(stored.Credits, report)
		if credits then
			patch.Balances = {
				Credits = credits,
				Gems = ProductDefinition.STARTING_BALANCES.Gems,
			}
		end
	end

	if stored.Apartment ~= nil then
		section.ApartmentTier = toApartmentTier(stored.Apartment, report)
	end

	if stored.Codes ~= nil then
		local codeIds = toCodeIds(stored.Codes, report)
		if #codeIds > 0 then
			section.RedeemedCodeIds = codeIds
		end
	end

	if next(section) ~= nil then
		patch.SHL3 = section
	end
	-- a patch the save turns down would keep its player out for good, so nothing goes over before that does
	if not LegacyImportType.SHL3SavePatch(patch) then
		count(report.Skips, SKIP.PatchInvalid)
		patch = {}
	end
	TableUtil.deepFreeze(patch)
	TableUtil.deepFreeze(report)
	return patch, report
end

return Module
