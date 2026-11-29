--!strict
-- Services
-- Packages
local SimpleTest = require("@game/ReplicatedStorage/Packages/SimpleTest")
-- Modules
local CharacterConstructor = require("@game/ReplicatedStorage/Shared/Constructor/Character")
local CharacterEditorDefinition = require("@game/ReplicatedStorage/Shared/Definition/CharacterEditor")
local FreezeUtil = require("@game/ReplicatedStorage/Shared/Util/Freeze")
local GameDefinition = require("@game/ReplicatedStorage/Shared/Definition/Game")
local ItemAppearanceDefinition = require("@game/ReplicatedStorage/Shared/Definition/Appearance/Item")
local PageUtil = require("@game/ReplicatedStorage/Shared/Util/CharacterEditor/Page")
local SpecUtil = require("@game/ServerScriptService/Server/Util/Spec")
local WardrobeDefinition = require("@game/ReplicatedStorage/Shared/Definition/Appearance/Wardrobe")
local WardrobeUtil = require("@game/ReplicatedStorage/Shared/Util/CharacterEditor/Wardrobe")
-- Types
local AppearanceType = require("@game/ReplicatedStorage/Shared/Type/Character/Identity/Appearance")
local CharacterType = require("@game/ReplicatedStorage/Shared/Type/Character")
type Character = CharacterType.Character
type IdentityKey = CharacterType.IdentityKey
type ItemGroup = AppearanceType.ItemGroup
type TestMap = SimpleTest.TestMap
-- Constants
local MAIN: IdentityKey = "Main"
local SECRET: IdentityKey = "Secret"
local CLOTHING: ItemGroup = "clothing"
local COSTUME: ItemGroup = "costume"
local COSMETICS: ItemGroup = "cosmetics"
local IDENTITY_KEYS: { IdentityKey } = table.freeze({ MAIN, SECRET })
local GROUPS: { ItemGroup } = table.freeze({ CLOTHING, COSTUME, COSMETICS, "body" :: ItemGroup })
-- what the place was built with: every walk below says what both ways of it come to, the place picks which is held
local IS_MIXED = WardrobeDefinition.getIfMixed()
-- Variables
-- References
-- Private Functions
-- the first item of a shelf that a page of the editor holds, the first that none does where that's asked for
local function getId(group: ItemGroup, category: string?, isPaged: boolean): string
	for _, definition in ItemAppearanceDefinition.list(group, category) do
		if CharacterEditorDefinition.getItemPath(definition.Id).IsSome == isPaged then
			return definition.Id
		end
	end
	error(`the game has no "{group}/{category or "*"}" {if isPaged then "on" else "off"} a page`)
end

-- a character of nobody's, each identity in the items it's handed
local function newCharacter(mainIds: { string }, secretIds: { string }): Character
	return FreezeUtil.delta(CharacterConstructor.new(), function(t: Character): Character
		t.Id = "the-slot"
		for identityKey, ids in { Main = mainIds, Secret = secretIds } :: { [string]: { string } } do
			local identity = t.Identities[identityKey]
			assert(identity, `a new character has no "{identityKey}"`)
			for _, id in ids do
				table.insert(identity.Appearance.Items, { DefinitionId = id, TextureGroups = {} })
			end
		end
		return t
	end)
end

local function getIfMisworn(character: Character, identityKey: IdentityKey, id: string, kept: { string }?): boolean
	local keptItemIds: { [IdentityKey]: { [string]: true } }? = nil
	if kept then
		local ids: { [string]: true } = {}
		for _, keptId in kept do
			ids[keptId] = true
		end
		keptItemIds = { [identityKey] = ids }
	end
	local misworn = WardrobeUtil.getMisworn(character, keptItemIds)
	assert(
		misworn == nil or (misworn.IdentityKey == identityKey and misworn.DefinitionId == id),
		`something else than "{id}" on {identityKey} was turned down`
	)
	return misworn ~= nil
end

-- a game that holds no identity to its own turns nothing down, whoever wears it
local function walkUnowned()
	local ids: { string } = {}
	for _, group: ItemGroup in GROUPS do
		local definition = ItemAppearanceDefinition.list(group)[1]
		if definition then
			table.insert(ids, definition.Id)
		end
	end
	assert(WardrobeUtil.getMisworn(newCharacter(ids, ids)) == nil, `a game without owners turned an item down`)
	for _, identityKey: IdentityKey in IDENTITY_KEYS do
		for _, id in ids do
			assert(WardrobeUtil.getIfWearable(identityKey, id), `{identityKey} can't wear "{id}"`)
		end
	end
end

local function walkOwned()
	local mask = getId(COSTUME, "masks", true)
	local hat = getId(CLOTHING, "hats", true)
	local hair = getId(COSMETICS, "hair", true)
	local artifact = getId(COSTUME, "artifacts", false)

	-- each in its own + in what's both's: let through whatever the place was built with
	local plain = newCharacter({ mask, hair, artifact }, { hat, hair })
	assert(WardrobeUtil.getMisworn(plain) == nil, `a character that keeps to its own was turned down`)

	-- both ways of the glitch: turned down unless the place has the two mixed
	local masked = newCharacter({ mask, hair }, { hat, hair, mask })
	assert(getIfMisworn(masked, SECRET, mask) == not IS_MIXED, `a costume on the secret identity: mixed {IS_MIXED}`)
	local hatted = newCharacter({ mask, hair, hat }, { hat, hair })
	assert(getIfMisworn(hatted, MAIN, hat) == not IS_MIXED, `clothing on the hero: mixed {IS_MIXED}`)
	local both = newCharacter({ hat }, { mask })
	assert(getIfMisworn(both, MAIN, hat) == not IS_MIXED, `each in the other's alone: mixed {IS_MIXED}`)

	-- what the slot held on that identity stays, the old game could leave it there. on the other one it's no excuse
	assert(not getIfMisworn(masked, SECRET, mask, { mask }), `what the slot held was turned down`)
	assert(not getIfMisworn(hatted, MAIN, hat, { hat }), `what the slot held was turned down`)
	local kept: { [IdentityKey]: { [string]: true } } = { Main = { [mask] = true }, Secret = { [hat] = true } }
	assert(
		(WardrobeUtil.getMisworn(masked, kept) ~= nil) == not IS_MIXED,
		`what the hero held let the secret identity wear it: mixed {IS_MIXED}`
	)

	-- no page holds an artifact, so the mix never reaches it: it's the hero's whatever the place was built with
	local relic = newCharacter({ artifact }, { artifact })
	assert(getIfMisworn(relic, SECRET, artifact), `an artifact on the secret identity was let through`)
	assert(not getIfMisworn(relic, SECRET, artifact, { artifact }), `an artifact the slot held was turned down`)

	-- an item the game doesn't have is somebody else's to drop
	assert(WardrobeUtil.getMisworn(newCharacter({ "no_such_item" }, { "no_such_item" })) == nil, `it was asked about`)

	-- a save is let through exactly what the pages of the editor show that identity
	for _, identityKey: IdentityKey in IDENTITY_KEYS do
		for _, group: ItemGroup in GROUPS do
			for _, definition in ItemAppearanceDefinition.list(group) do
				local pathOpt = CharacterEditorDefinition.getItemPath(definition.Id)
				if pathOpt.IsNone then
					continue
				end
				assert(
					WardrobeUtil.getIfWearable(identityKey, definition.Id)
						== not PageUtil.getIfClosed(identityKey, pathOpt.Value),
					`the editor + the server don't agree on "{definition.Id}" for {identityKey}`
				)
			end
		end
	end
end
-- Class
local Tests: TestMap = {}

Tests.Misworn = SpecUtil.newScenario(function()
	if WardrobeDefinition.getOwner(COSTUME) == nil and WardrobeDefinition.getOwner(CLOTHING) == nil then
		walkUnowned()
	else
		assert(GameDefinition.ID == "shl2", `the walk of a game that holds an identity to its own isn't written`)
		walkOwned()
	end
end)

return Tests
