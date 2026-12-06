--!strict
-- Packages
local SimpleTest = require("@game/ReplicatedStorage/Packages/SimpleTest")
-- Modules
local CharacterConstructor = require("@game/ReplicatedStorage/Shared/Constructor/Character")
local FaceUtil = require("@game/ReplicatedStorage/Shared/Util/Appearance/Face")
local GameDefinition = require("@game/ReplicatedStorage/Shared/Definition/Game")
local ItemAppearanceDefinition = require("@game/ReplicatedStorage/Shared/Definition/Appearance/Item")
local ItemUtil = require("@game/ReplicatedStorage/Shared/Util/CharacterEditor/Item")
local RigUtil = require("@game/ReplicatedStorage/Shared/Util/Rig")
local SpecUtil = require("@game/ServerScriptService/Server/Util/Spec")
local StateUtil = require("@game/ReplicatedStorage/Shared/Util/CharacterEditor/State")
-- Types
local AppearanceType = require("@game/ReplicatedStorage/Shared/Type/Character/Identity/Appearance")
local CharacterEditorType = require("@game/ReplicatedStorage/Shared/Type/CharacterEditor")
local CharacterType = require("@game/ReplicatedStorage/Shared/Type/Character")
type EditorState = CharacterEditorType.EditorState
type FaceSlot = AppearanceType.FaceSlot
type IdentityKey = CharacterType.IdentityKey
type TestMap = SimpleTest.TestMap
-- Constants
local OPTIONAL_SLOTS: { FaceSlot } = table.freeze({ "Eyes" :: FaceSlot, "Mouth" })
local IDENTITY_KEYS: { IdentityKey } = table.freeze({ "Main" :: IdentityKey, "Secret" })
-- References
-- Global Variables
-- Private Functions
local function withRig(fn: (Model, Part) -> ())
	local rig = Instance.new("Model")
	local head = Instance.new("Part")
	head.Name = RigUtil.FAKE_HEAD_NAME
	head.Parent = rig
	local ok, problem = pcall(fn :: any, rig, head)
	rig:Destroy()
	assert(ok, tostring(problem))
end

local function optionalFaces()
	for _, identityKey: IdentityKey in IDENTITY_KEYS do
		withRig(function(rig: Model, head: Part)
			local character = CharacterConstructor.new()
			local state: EditorState = {
				Character = character,
				SavedCharacter = character,
				IdentityKey = identityKey,
				Path = "",
				Entitlements = { PowerLimit = 4, HasMultiHair = false },
			}
			for _, slot: FaceSlot in OPTIONAL_SLOTS do
				local id = ItemAppearanceDefinition.getFaceId(slot, "neutral")
				local added = ItemUtil.add(state, id)
				assert(added.IsOk, `the editor couldn't add {slot}`)
				state = added.Value
			end
			assert(FaceUtil.apply(rig, StateUtil.getIdentity(state).Appearance).IsOk, `the face wasn't drawn`)
			for _, slot: FaceSlot in OPTIONAL_SLOTS do
				assert(head:FindFirstChild(slot), `the worn {slot} wasn't drawn`)
			end
			for _, slot: FaceSlot in OPTIONAL_SLOTS do
				local id = ItemAppearanceDefinition.getFaceId(slot, "neutral")
				local removed = ItemUtil.remove(state, id)
				assert(removed.IsOk, `the editor couldn't remove {slot}`)
				state = removed.Value
				assert(FaceUtil.apply(rig, StateUtil.getIdentity(state).Appearance).IsOk, `the face wasn't redrawn`)
				assert(head:FindFirstChild(slot) == nil, `removed {slot} was drawn back as a default`)
			end
			assert(head:FindFirstChild("Eyebrows"), `removing eyes or mouth changed the eyebrows`)
			local removedAppearance = StateUtil.getIdentity(state).Appearance
			assert(FaceUtil.apply(rig, removedAppearance).IsOk, `a second apply failed`)
			assert(
				head:FindFirstChild("Eyes") == nil and head:FindFirstChild("Mouth") == nil,
				`a redraw restored the face`
			)
			for _, slot: FaceSlot in OPTIONAL_SLOTS do
				local added = ItemUtil.add(state, ItemAppearanceDefinition.getFaceId(slot, "neutral"))
				assert(added.IsOk, `the editor couldn't restore {slot}`)
				state = added.Value
			end
			assert(FaceUtil.apply(rig, StateUtil.getIdentity(state).Appearance).IsOk, `the restored face wasn't drawn`)
			assert(head:FindFirstChild("Eyes") and head:FindFirstChild("Mouth"), `a restored face item stayed hidden`)
		end)
	end
end
-- Class
return GameDefinition.pick({
	shl1 = function(): TestMap
		return {}
	end,
	shl2 = function(): TestMap
		return { OptionalFaces = SpecUtil.newScenario(optionalFaces) }
	end,
	shl3 = function(): TestMap
		return {}
	end,
})
