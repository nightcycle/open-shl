--!strict
-- Services
-- Packages
local SimpleTest = require("@game/ReplicatedStorage/Packages/SimpleTest")
-- Modules
local BUILD_CONFIG = require("@game/ReplicatedStorage/Generated/BUILD_CONFIG")
local GameDefinition = require("@game/ReplicatedStorage/Shared/Definition/Game")
local SpecUtil = require("@game/ServerScriptService/Server/Util/Spec")
local WardrobeDefinition = require("@game/ReplicatedStorage/Shared/Definition/Appearance/Wardrobe")
-- Types
local AppearanceType = require("@game/ReplicatedStorage/Shared/Type/Character/Identity/Appearance")
local CharacterType = require("@game/ReplicatedStorage/Shared/Type/Character")
type IdentityKey = CharacterType.IdentityKey
type ItemGroup = AppearanceType.ItemGroup
type TestMap = SimpleTest.TestMap
-- Constants
local MAIN: IdentityKey = "Main"
local SECRET: IdentityKey = "Secret"
local CLOTHING: ItemGroup = "clothing"
local COSTUME: ItemGroup = "costume"
local COSMETICS: ItemGroup = "cosmetics"
local BODY: ItemGroup = "body"
local IDENTITY_KEYS: { IdentityKey } = table.freeze({ MAIN, SECRET })
local GROUPS: { ItemGroup } = table.freeze({ CLOTHING, COSTUME, COSMETICS, BODY })
-- only one game holds an identity to its own so far, in the others every group is anybody's
local HAS_OWNERS = GameDefinition.ID == "shl2"
-- Variables
-- References
-- Private Functions
-- Class
local Tests: TestMap = {}

-- a costume is the hero's + clothing the secret identity's, the face + the body under them are both's
Tests.Owners = SpecUtil.newScenario(function()
	if not HAS_OWNERS then
		for _, group: ItemGroup in GROUPS do
			assert(WardrobeDefinition.getOwner(group) == nil, `the "{group}" of a game without owners has one`)
		end
		return
	end
	assert(WardrobeDefinition.getOwner(COSTUME) == MAIN, `the costume isn't the hero's`)
	assert(WardrobeDefinition.getOwner(CLOTHING) == SECRET, `the clothing isn't the secret identity's`)
	assert(WardrobeDefinition.getOwner(COSMETICS) == nil, `the cosmetics are one identity's`)
	assert(WardrobeDefinition.getOwner(BODY) == nil, `the body is one identity's`)
end)

-- with the glitch off an identity keeps to what's its own + what's anybody's
Tests.Off = SpecUtil.newScenario(function()
	assert(WardrobeDefinition.getIfWearable(MAIN, COSTUME, false), `the hero can't wear a costume`)
	assert(WardrobeDefinition.getIfWearable(SECRET, CLOTHING, false), `the secret identity can't wear clothing`)
	for _, identityKey: IdentityKey in IDENTITY_KEYS do
		assert(WardrobeDefinition.getIfWearable(identityKey, COSMETICS, false), `{identityKey} can't wear cosmetics`)
		assert(WardrobeDefinition.getIfWearable(identityKey, BODY, false), `{identityKey} can't wear a body`)
	end
	assert(
		WardrobeDefinition.getIfWearable(SECRET, COSTUME, false) == not HAS_OWNERS,
		`a costume on the secret identity wasn't answered by who owns it`
	)
	assert(
		WardrobeDefinition.getIfWearable(MAIN, CLOTHING, false) == not HAS_OWNERS,
		`clothing on the hero wasn't answered by who owns it`
	)
end)

-- with it on either wears everything, whoever it was made for
Tests.On = SpecUtil.newScenario(function()
	for _, identityKey: IdentityKey in IDENTITY_KEYS do
		for _, group: ItemGroup in GROUPS do
			assert(
				WardrobeDefinition.getIfWearable(identityKey, group, true),
				`{identityKey} can't wear "{group}" with the glitch on`
			)
		end
	end
end)

-- asked without a word about the glitch, the answer is the one of what the place was built with
Tests.Place = SpecUtil.newScenario(function()
	local isMixed = WardrobeDefinition.getIfMixed()
	assert(isMixed == BUILD_CONFIG.SUIT_GLITCH_ENABLED, `the switch isn't the one the place was built with`)
	for _, identityKey: IdentityKey in IDENTITY_KEYS do
		for _, group: ItemGroup in GROUPS do
			assert(
				WardrobeDefinition.getIfWearable(identityKey, group)
					== WardrobeDefinition.getIfWearable(identityKey, group, isMixed),
				`{identityKey} in "{group}" isn't answered by the switch of the place`
			)
		end
	end
end)

return Tests
