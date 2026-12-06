--!strict
-- Packages
local IndexUtil = require("@game/ReplicatedStorage/Packages/IndexUtil")
local SimpleTest = require("@game/ReplicatedStorage/Packages/SimpleTest")
local TableUtil = require("@game/ReplicatedStorage/Packages/TableUtil")
local Parameter = SimpleTest.Parameter
-- Modules
local BaseConstructor = require("@game/ReplicatedStorage/Shared/Constructor/Base")
local FaceUtil = require("@game/ReplicatedStorage/Shared/Util/Appearance/Face")
local FurnitureDefinition = require("@game/ReplicatedStorage/Shared/Definition/Furniture")
local ItemAppearanceDefinition = require("@game/ReplicatedStorage/Shared/Definition/Appearance/Item")
local LegacyDataMigration = require("@game/ServerScriptService/Server/Util/LegacyDataMigration")
local ProductDefinition = require("@game/ReplicatedStorage/Shared/Definition/Product")
local RigUtil = require("@game/ReplicatedStorage/Shared/Util/Rig")
local SpecUtil = require("@game/ServerScriptService/Server/Util/Spec")
local StoreDefinition = require("@game/ServerScriptService/Server/Definition/Store")
local ThemeDefinition = require("@game/ReplicatedStorage/Shared/Definition/Theme")
-- Types
local CharacterType = require("@game/ReplicatedStorage/Shared/Type/Character")
type Character = CharacterType.Character
-- Constants
-- what the old game stored in place of a slot or an identity that wasn't there
local NOTHING = "None"
local MAX_SLOT_COUNT = ProductDefinition.getCharacterSlotCount({ "ExtraCharacterSlots" })
local PAD_HEIGHT_OFFSET = FurnitureDefinition.PLACEMENT.PAD_HEIGHT_OFFSET
-- the 12 numbers of a CFrame the way a piece of a base was stored: in the middle of its pad, a few studs up
local PIECE_COMPONENTS = table.freeze({ 0, 5, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 })
-- References
local StarterSuits = IndexUtil.waitForPath("game/ServerScriptService/Data/legacy/starter-suits") :: Folder
local Outfits = IndexUtil.waitForPath("game/ServerScriptService/Data/legacy/outfit") :: Folder
-- Global Variables
local OutfitNames: { string } = {}
-- Private Functions
-- a copy, the module of a fixture is shared with whoever else requires it
local function read(folder: Folder, name: string): { any }
	local module = folder:FindFirstChild(name)
	assert(module and module:IsA("ModuleScript"), `{folder.Name} has no "{name}"`)
	-- required by instance, rojo turns each json into a module
	return TableUtil.deepCopy(require(module) :: any)
end

local function readCharacter(suitIndex: number): Character
	local characterRes = LegacyDataMigration.toCharacter(read(StarterSuits, `Suit{suitIndex}`))
	assert(characterRes.IsOk, `starter suit {suitIndex} wasn't converted: {tostring(characterRes.Value)}`)
	return characterRes.Value
end

-- a starter suit is the two identities of a slot, a save has the id of the slot in front of them
local function newSlot(id: string, suitIndex: number): { unknown }
	local suit = read(StarterSuits, `Suit{suitIndex}`)
	return { id, suit[1], suit[2] }
end

local function getIds(characters: { Character }): { string }
	local out: { string } = {}
	for index, character in characters do
		out[index] = character.Id
	end
	return out
end

for _, module in Outfits:GetChildren() do
	table.insert(OutfitNames, module.Name)
end
table.sort(OutfitNames)
table.freeze(OutfitNames)
-- Class
return {
	-- missing face items survive both the original import and every saved format. the renderer must honor that
	-- absence without replaying the import over balances or character edits made afterwards
	RemovedFaces = SpecUtil.newScenario(function()
		local id = "optional-face-fixture"
		local legacyIdentity: { any } = {
			{ {} :: any, "Neutral", id, "None", "None" },
			{ "", "" },
			"Pastel brown",
		}
		local characters, problems = LegacyDataMigration.toCharacters({
			{ id :: any, TableUtil.deepCopy(legacyIdentity), TableUtil.deepCopy(legacyIdentity) },
		})
		assert(#characters == 1 and #problems == 0, `the fabricated faceless slot wasn't imported`)
		local save = TableUtil.deepCopy(StoreDefinition.Player.Default())
		save.Characters = characters
		save.ActiveCharacterId = id
		save.LegacyImportVersion = 1
		save.Balances = { Credits = 734, Gems = 19 }
		local encoded = StoreDefinition.encode(StoreDefinition.Player, save)
		assert(encoded.IsOk, `the migrated save couldn't be encoded`)
		for version = 1, save.Version do
			local document = TableUtil.deepCopy(encoded.Value :: { [string]: any })
			document.Version = version
			if version < 5 then
				document.AppliedPatches = nil
			end
			if version < 4 then
				document.IsLegacyImported = true
				document.LegacyImportVersion = nil
			end
			if version < 3 then
				document.Game = nil
			end
			if version == 1 then
				document.ArtifactIds = {}
			end
			local decoded = StoreDefinition.decode(StoreDefinition.Player, document)
			assert(decoded.IsOk, `the version {version} save couldn't be decoded`)
			assert(SpecUtil.getIfEqual(decoded.Value, save), `the version {version} save lost data`)
			local rig = Instance.new("Model")
			local head = Instance.new("Part")
			head.Name = RigUtil.FAKE_HEAD_NAME
			head.Parent = rig
			local ok, problem = pcall(function()
				for _, identity in decoded.Value.Characters[1].Identities do
					assert(identity, `the saved identity is missing`)
					assert(#identity.Appearance.Items == 0, `the import added a face item`)
					assert(FaceUtil.apply(rig, identity.Appearance).IsOk, `the saved appearance couldn't be drawn`)
					assert(head:FindFirstChild("Eyes") == nil, `the version {version} save gained eyes`)
					assert(head:FindFirstChild("Mouth") == nil, `the version {version} save gained a mouth`)
				end
			end)
			rig:Destroy()
			assert(ok, tostring(problem))
		end
	end),

	-- every suit a new player starts out with makes it over whole, without the fixture being written to
	StarterSuit = SimpleTest.Test.new(
		{ Parameter.Integer.new("Suit", 1, #StarterSuits:GetChildren()) },
		function(suitIndex: number): boolean
			local suit = read(StarterSuits, `Suit{suitIndex}`)
			local copy = TableUtil.deepCopy(suit)
			local characterRes = LegacyDataMigration.toCharacter(suit)
			assert(characterRes.IsOk, `it wasn't converted: {tostring(characterRes.Value)}`)
			local character = characterRes.Value
			local isValid, msg = CharacterType.Character(character)
			assert(isValid, `what came out isn't a character: {msg}`)
			assert(table.isfrozen(character), `the character isn't frozen`)
			assert(character.Id ~= "", `the character has no id`)
			assert(#character.Powers == #suit[2][1][1], `a power was lost on the way`)
			local secret = character.Identities.Secret
			assert(secret, `the character has no secret identity`)
			assert(character.Identities.Main.Profile.Name == suit[2][2][2], `the name of the hero is off`)
			assert(secret.Profile.Name == suit[1][2][2], `the name of the secret identity is off`)
			-- an identity is its shared values, its texts + its skin, every entry past those is an item
			assert(#character.Identities.Main.Appearance.Items == #suit[2] - 3, `the hero lost an item on the way`)
			assert(#secret.Appearance.Items == #suit[1] - 3, `the secret identity lost an item on the way`)
			assert(SpecUtil.getIfEqual(suit, copy), `the fixture was written to`)
			return SpecUtil.getIfEqual(readCharacter(suitIndex), character)
		end,
		#StarterSuits:GetChildren() + 1
	),

	-- the first starter suit, down to what it holds
	FirstStarterSuit = SpecUtil.newScenario(function()
		local character = readCharacter(1)
		assert(character.Id == "83659917629631391333", `the id is "{character.Id}"`)
		assert(
			SpecUtil.getIfEqual(character.Powers, {
				{ Id = "basic-melee_martial-arts" },
				{ Id = "transportation_flight" },
				{ Id = "ranged_laser-hand" },
				{ Id = "transportation_wall-climb" },
			}),
			`the powers are off`
		)
		local main, secret = character.Identities.Main, character.Identities.Secret
		assert(secret, `the character has no secret identity`)
		assert(main.Profile.Name == "Red Rage", `the hero is called "{main.Profile.Name}"`)
		assert(main.Profile.Alignment == "ChaoticGood", `the hero is {main.Profile.Alignment}`)
		assert(string.find(main.Profile.Backstory, "^Some people get angry"), `the backstory of the hero is off`)
		assert(secret.Profile.Name == "Chad Muller", `the secret identity is called "{secret.Profile.Name}"`)
		-- stored as the code the old game had for a text that was never written
		assert(secret.Profile.Backstory == "", `the secret identity has a backstory`)
		assert(main.Appearance.SkinColor == BrickColor.new("Pastel brown").Color, `the skin color is off`)
		assert(#main.Appearance.HiddenTags == 0, `the hero hides something`)
	end),

	-- every piece of every uniform is an item the game still has
	Outfit = SimpleTest.Test.new({ Parameter.Choose.new("Outfit", OutfitNames) }, function(name: string): boolean
		local outfit = read(Outfits, name)
		local copy = TableUtil.deepCopy(outfit)
		local outfitRes = LegacyDataMigration.convertOutfit(outfit)
		assert(outfitRes.IsOk, `it wasn't converted: {tostring(outfitRes.Value)}`)
		assert(#outfitRes.Value.Items == #outfit, `an item was lost on the way`)
		for _, item in outfitRes.Value.Items do
			assert(ItemAppearanceDefinition.get(item.Name).IsOk, `"{item.Name}" isn't an item`)
			assert(item.Primary, `"{item.Name}" lost its color`)
		end
		return SpecUtil.getIfEqual(outfit, copy)
	end, #OutfitNames + 1),

	-- a save is never turned down as a whole over a part of it
	Slots = SpecUtil.newScenario(function()
		local characters, problems = LegacyDataMigration.toCharacters({
			newSlot("slot-a", 1),
			NOTHING,
			{ "slot-c", NOTHING, NOTHING },
			newSlot("slot-d", 2),
			newSlot("slot-a", 3),
			newSlot("", 3),
			12,
		} :: { unknown })
		-- the id of a slot is the one it's stored under, the copies in its identities can be behind
		assert(SpecUtil.getIfEqual(getIds(characters), { "slot-a", "slot-d" }), `the wrong slots made it over`)
		assert(characters[1].Identities.Main.Profile.Name == "Red Rage", `the first slot isn't the first suit`)
		assert(characters[2].Identities.Main.Profile.Name == "Snow Sister", `the fourth slot isn't the second suit`)
		assert(#problems == 5, `{#problems} slots were said to be left out`)
		for index, slotIndex in { 2, 3, 5, 6, 7 } do
			assert(string.find(problems[index], `^slot {slotIndex}: `), `nothing is said about slot {slotIndex}`)
		end

		-- json has null where a list had a hole
		local holed: { [number]: unknown } = { [1] = newSlot("slot-a", 1), [3] = newSlot("slot-c", 2) }
		characters, problems = LegacyDataMigration.toCharacters(holed)
		assert(SpecUtil.getIfEqual(getIds(characters), { "slot-a", "slot-c" }), `a hole cost a save its slots`)
		assert(#problems == 1, `{#problems} slots were said to be left out of a list with one hole`)

		-- a slot the old game added for the slots pass could lose its two styles on its way through a client
		local short = newSlot("slot-a", 1)
		for index = 2, 3 do
			local shared = (short[index] :: { any })[1]
			shared[5] = nil
			shared[4] = nil
		end
		characters, problems = LegacyDataMigration.toCharacters({ short })
		assert(#characters == 1 and #problems == 0, `a slot without its styles was left out: {problems[1]}`)

		local many: { unknown } = {}
		for index = 1, MAX_SLOT_COUNT + 3 do
			many[index] = newSlot(`slot-{index}`, 1)
		end
		characters, problems = LegacyDataMigration.toCharacters(many)
		assert(#characters == MAX_SLOT_COUNT + 3, `a save lost an existing extra slot`)
		assert(#problems == 0, `an existing extra slot was treated as an error`)
		for index, character in characters do
			assert(character.Id == `slot-{index}`, `slot {index} lost its id or order`)
		end

		many[MAX_SLOT_COUNT + 4] = NOTHING
		many[MAX_SLOT_COUNT + 5] = newSlot("after-invalid", 2)
		many[MAX_SLOT_COUNT + 6] = newSlot("slot-1", 3)
		many[MAX_SLOT_COUNT + 8] = newSlot("after-hole", 3)
		characters, problems = LegacyDataMigration.toCharacters(many)
		assert(#characters == MAX_SLOT_COUNT + 5, `a bad extra slot cost a later valid one`)
		assert(#problems == 3, `bad, duplicate or empty extra slots weren't reported`)
		assert(characters[MAX_SLOT_COUNT + 4].Id == "after-invalid", `a valid extra slot moved`)
		assert(characters[MAX_SLOT_COUNT + 5].Id == "after-hole", `a sparse extra slot was lost`)
		local sourceIndices: { [string]: number }
		characters, problems, sourceIndices = LegacyDataMigration.toCharacters({
			[1] = newSlot("first", 1),
			[1000000] = newSlot("far-slot", 2),
		})
		assert(#characters == 2 and #problems == 1, `a large gap wasn't reported compactly`)
		assert(
			sourceIndices["first"] == 1 and sourceIndices["far-slot"] == 1000000,
			`the original slot indices were lost`
		)

		characters, problems = LegacyDataMigration.toCharacters({})
		assert(#characters == 0 and #problems == 0, `a save without slots didn't come out empty`)
	end),

	-- the old game kept one worn artifact per player, here it's an item of the hero that wears it
	WornArtifact = SpecUtil.newScenario(function()
		local artifact = ItemAppearanceDefinition.list("costume", "artifacts")[1]
		assert(artifact and artifact.Name, `the game has no artifact with a name`)
		local character = readCharacter(1)
		local itemCount = #character.Identities.Main.Appearance.Items

		local bareRes = LegacyDataMigration.wearArtifact(character, { NOTHING, true, true, true, true })
		assert(bareRes.IsOk and bareRes.Value == character, `wearing no artifact changed the character`)

		-- hair, masks, hoods + mouth covers: whatever wasn't left showing is hidden
		local wornRes = LegacyDataMigration.wearArtifact(character, { artifact.Name, true, false, true, false })
		assert(wornRes.IsOk, `the artifact wasn't put on: {tostring(wornRes.Value)}`)
		local appearance = wornRes.Value.Identities.Main.Appearance
		assert(#appearance.Items == itemCount + 1, `the hero doesn't wear one item more`)
		assert(appearance.Items[itemCount + 1].DefinitionId == artifact.Id, `the last item isn't the artifact`)
		assert(SpecUtil.getIfEqual(appearance.HiddenTags, { "Mask", "MouthCover" }), `the wrong items are hidden`)
		local isValid, msg = CharacterType.Character(wornRes.Value)
		assert(isValid, `a hero that wears an artifact isn't a character: {msg}`)
		assert(#character.Identities.Main.Appearance.Items == itemCount, `the character it was handed was written to`)

		local missingRes = LegacyDataMigration.wearArtifact(character, { "Spec Of Dust", true, true, true, true })
		assert(missingRes.IsErr, `an artifact the game doesn't have was put on`)
	end),

	-- the suit glitch: the old game could leave a costume on the secret identity + clothing on the hero. a slot comes
	-- over the way it was stored, each piece on the identity that had it, whatever the place is built to let be mixed
	Glitched = SpecUtil.newScenario(function()
		local suit = read(StarterSuits, "Suit1")
		-- an identity is its shared values, its texts + its skin, every entry past those is an item. a copy of the
		-- first one of a group as it was stored + the item it stands for
		local function take(identity: { any }, group: string): (unknown, string)
			for index = 4, #identity do
				local outfitRes = LegacyDataMigration.convertOutfit({ identity[index] })
				local item = if outfitRes.IsOk then outfitRes.Value.Items[1] else nil
				local indexRes = if item then ItemAppearanceDefinition.getIndex(item.Name) else nil
				if item and indexRes and indexRes.IsOk and indexRes.Value.Group == group then
					return TableUtil.deepCopy(identity[index]), item.Name
				end
			end
			error(`the first starter suit wears no "{group}"`)
		end
		local function getIfWorn(character: Character, identityKey: string, id: string): boolean
			local identity = character.Identities[identityKey]
			assert(identity, `the character has no "{identityKey}"`)
			for _, item in identity.Appearance.Items do
				if item.DefinitionId == id then
					return true
				end
			end
			return false
		end
		local plain = readCharacter(1)
		local plainSecret = plain.Identities.Secret
		assert(plainSecret, `the character has no secret identity`)
		local clothing, clothingId = take(suit[1], "clothing")
		local costume, costumeId = take(suit[2], "costume")
		assert(not getIfWorn(plain, "Secret", costumeId), `the secret identity of the suit wears a costume as it is`)
		assert(not getIfWorn(plain, "Main", clothingId), `the hero of the suit wears clothing as it is`)
		table.insert(suit[1], costume)
		table.insert(suit[2], clothing)

		local characters, problems = LegacyDataMigration.toCharacters({ { "slot-a", suit[1], suit[2] } :: { unknown } })
		assert(#characters == 1 and #problems == 0, `a glitched slot was left out: {problems[1]}`)
		local glitched = characters[1]
		local secret = glitched.Identities.Secret
		assert(secret, `the glitched character has no secret identity`)
		assert(getIfWorn(glitched, "Secret", costumeId), `the secret identity lost the costume it was stored in`)
		assert(getIfWorn(glitched, "Main", clothingId), `the hero lost the clothing it was stored in`)
		-- nothing else of either went anywhere
		assert(
			#glitched.Identities.Main.Appearance.Items == #plain.Identities.Main.Appearance.Items + 1,
			`the hero came over with another count of items`
		)
		assert(
			#secret.Appearance.Items == #plainSecret.Appearance.Items + 1,
			`the secret identity came over with another count of items`
		)
		local isValid, msg = CharacterType.Character(glitched)
		assert(isValid, `a glitched character isn't a character: {msg}`)
	end),

	-- the old game kept the furniture + the themes a player bought in one list + didn't ask if a piece was owned
	Base = SpecUtil.newScenario(function()
		local furniture, otherFurniture = FurnitureDefinition.list()[1], FurnitureDefinition.list()[2]
		local theme: ThemeDefinition.ThemeDefinition? = nil
		for _, definition in ThemeDefinition.list() do
			if definition.Id ~= ThemeDefinition.DEFAULT_ID then
				theme = definition
				break
			end
		end
		assert(furniture and otherFurniture and theme, `the game is short of furniture or themes`)

		local inventory, problems = LegacyDataMigration.toInventory({
			furniture.Name,
			theme.Name,
			furniture.Name,
			"Spec Of Dust",
		})
		assert(SpecUtil.getIfEqual(inventory.FurnitureIds, { furniture.Id }), `the furniture that's owned is off`)
		assert(
			SpecUtil.getIfEqual(inventory.ThemeIds, { ThemeDefinition.DEFAULT_ID, theme.Id }),
			`the themes that are owned are off`
		)
		assert(#problems == 1 and string.find(problems[1], "^purchase 4: "), `the purchase that's left out is off`)
		assert(table.isfrozen(inventory), `the inventory isn't frozen`)

		local layout, layoutProblems = LegacyDataMigration.toBaseLayout(
			{
				theme.Name,
				"a title that was never used",
				{ 1 :: any, furniture.Name, PIECE_COMPONENTS },
				-- a save can hold the pad as a text
				{ "2" :: any, furniture.Name, PIECE_COMPONENTS },
				{ 9 :: any, furniture.Name, PIECE_COMPONENTS },
				{ 1 :: any, otherFurniture.Name, PIECE_COMPONENTS },
				{ 1 :: any, "Spec Of Dust", PIECE_COMPONENTS },
				NOTHING,
			} :: { unknown },
			inventory
		)
		assert(layout.ThemeId == theme.Id, `the base has the "{layout.ThemeId}" theme`)
		assert(#layout.Furniture == 2, `{#layout.Furniture} pieces made it over`)
		for index, piece in layout.Furniture do
			assert(piece.Id == `imported-{index}`, `piece {index} has the id "{piece.Id}"`)
			assert(
				piece.FurnitureId == furniture.Id and piece.ZoneId == index,
				`piece {index} isn't the one that was placed`
			)
			-- a piece stands on its pad, however high the old game left it
			assert(
				piece.CFrame == CFrame.new(0, PAD_HEIGHT_OFFSET, 0),
				`piece {index} doesn't stand where it was placed`
			)
		end
		assert(#layoutProblems == 4, `{#layoutProblems} pieces were said to be left out`)
		for index, pieceIndex in { 3, 4, 5, 6 } do
			assert(
				string.find(layoutProblems[index], `^piece {pieceIndex}: `),
				`nothing is said about piece {pieceIndex}`
			)
		end
		assert(table.isfrozen(layout), `the layout isn't frozen`)

		-- a theme that was put up without being bought stays behind
		local bareLayout, bareProblems =
			LegacyDataMigration.toBaseLayout({ theme.Name, "" } :: { unknown }, BaseConstructor.newInventory())
		assert(bareLayout.ThemeId == ThemeDefinition.DEFAULT_ID, `a theme that isn't owned was put up`)
		assert(#bareProblems == 1 and string.find(bareProblems[1], "^theme: "), `nothing is said about the theme`)
	end),
}
