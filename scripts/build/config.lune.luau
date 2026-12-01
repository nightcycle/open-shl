--!strict
-- in my experience, it is better to generate the project.json dynamically
-- this way you can swap out maps, remove unnecessary bloat / features, etc
-- better to just write your stuff that way from the start
-- I prefer to use lune rather than shell as this kind of thing benefits from flexibility
-- Services
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
-- Packages
-- Modules
local game = require("../modules/game")
local rojo = require("../modules/rojo")
-- Types
-- Constants
local DEFAULT_PROJECT_PATH = "default.project.json"
local DEFAULT_PROJECT_NAME = "superhero-life"
local DEFAULT_MAP = "roblox-city"
-- the code is the same in every game, where its data, its items + its scenes come from isn't
local GAME: game.GameId = game.getId(process.env["GAME"])
local CONTENT = game.getContent(GAME)
-- what a story, a storybook + a spec are named, wherever in the code they sit. what wally installs is left as it came
local STORY_GLOBS = { "src/**/*.story.luau", "src/**/*.storybook.luau" }
-- a spec that has a walk per game is a folder of that name
local SPEC_GLOBS = { "src/**/*.spec.luau", "src/**/*.spec", "src/**/*.spec/**" }
-- what an agent drives a running game through is a folder of that name on each side, with all that's its own
local HARNESS_GLOBS = { "src/**/Harness", "src/**/Harness/**" }
-- Variables
-- References
-- Private Functions
-- a .env file leaves a variable unset by giving it no value, so an empty string counts as unset
local function getEnv(name: string): string?
	local value = process.env[name]
	if value == nil or value == "" then
		return nil
	end
	return value
end
local function getFlag(name: string, default: boolean): boolean
	local value = getEnv(name)
	if value == nil then
		return default
	end
	assert(value == "true" or value == "false", `{name} must be "true" or "false", received "{value}"`)
	return value == "true"
end
-- Class
do -- write in a do block now to make it easier to copy to other things later / turn into function / keep header more separate
	local projectPath = getEnv("PROJECT") or DEFAULT_PROJECT_PATH
	local map = getEnv("MAP") or DEFAULT_MAP
	local project: rojo.ProjectJSON = {
		name = getEnv("PROJECT_NAME") or DEFAULT_PROJECT_NAME,
		tree = {
			["$className"] = "DataModel",
		},
	}
	local function appendService(serviceName: string, fn: (rojo.ProjectNode) -> ()?)
		local service: rojo.ProjectNode = {
			["$className"] = serviceName,
		}
		if fn then
			fn(service)
		end
		-- what a game sets on a service has the say over what all of them set on it
		local gameProperties = CONTENT.Properties[serviceName]
		if gameProperties then
			local properties: rojo.NodeProperties = service["$properties"] or {}
			for key, value in gameProperties do
				properties[key] = value
			end
			service["$properties"] = properties
		end
		assert(project.tree[serviceName] == nil, `duplicate service`)
		project.tree[serviceName] = service
	end
	appendService("ServerScriptService", function(node: rojo.ProjectNode)
		node["Server"] = {
			["$path"] = "src/server",
		}
		-- legacy save data stays server-side, each json file becomes a module
		node["Data"] = {
			["$path"] = CONTENT.DataPath,
		}
	end)

	appendService("ReplicatedStorage", function(node: rojo.ProjectNode)
		node["Shared"] = {
			["$path"] = "src/shared",
		}
		node["Generated"] = {
			["$path"] = "Generated",
		}
		node["Packages"] = {
			["$path"] = "Packages",
		}
		node["DevPackages"] = {
			["$path"] = "DevPackages",
		}
		local lib: rojo.ProjectNode = {
			["$className"] = "Folder",
			["character"] = game.newCharacterNode(CONTENT),
			["scene"] = {
				["$path"] = CONTENT.ScenePath,
			} :: rojo.ProjectNode,
		}
		-- a library only some of the games use is only in the places of those: what waits on it there is never
		-- required anywhere else
		if CONTENT.BasePath then
			lib["base"] = {
				["$path"] = CONTENT.BasePath,
			}
		end
		-- props are worn like character items, but are not part of the item library
		if CONTENT.PropPath then
			lib["prop"] = {
				["$path"] = CONTENT.PropPath,
			}
		end
		-- a room only exists on the client of whoever is in it, so the rooms are where a client finds them
		if CONTENT.ApartmentPath then
			lib["apartment"] = {
				["$path"] = CONTENT.ApartmentPath,
			}
		end
		node["lib"] = lib
	end)

	-- what only the server clones is kept where no client is sent it. a game with nothing of the kind has no word on
	-- the service
	local npcPath = CONTENT.NpcPath
	if npcPath then
		appendService("ServerStorage", function(node: rojo.ProjectNode)
			node["lib"] = {
				["$className"] = "Folder",
				["npc"] = {
					["$path"] = npcPath,
				} :: rojo.ProjectNode,
			}
		end)
	end

	appendService("StarterPlayer", function(node: rojo.ProjectNode)
		-- every avatar is dressed by the game, the look a player joins with would only load in late + cover it
		node["$properties"] = {
			LoadCharacterAppearance = false,
		} :: rojo.NodeProperties
		node["StarterPlayerScripts"] = {
			["$className"] = "StarterPlayerScripts",
			["Client"] = {
				["$path"] = "src/client",
			} :: rojo.ProjectNode,
		}
	end)

	appendService("Workspace", function(node: rojo.ProjectNode)
		-- a client is only sent what's around its avatar, closest first. what it can't do without wherever it stands
		-- is marked as persistent in the map
		node["$properties"] = {
			StreamingEnabled = true,
			-- an avatar that outruns the map is held where it is, not dropped through a floor that's on its way
			StreamingIntegrityMode = "PauseOutsideLoadedArea",
			-- what did get there stays for as long as the device has the memory, the skyline is part of the game
			StreamOutBehavior = "LowMemory",
		} :: rojo.NodeProperties
		node["Map"] = {
			["$path"] = `lib/map/{map}`,
		}
		-- nothing is sculpted, it's only there to hold the clouds of the map
		node["Terrain"] = {
			["$path"] = `lib/terrain/{map}`,
		}
	end)

	-- a place file that doesn't say which chat it runs falls back to the one the engine dropped, and the commands of a
	-- custom server only exist in the current one
	appendService("TextChatService", function(node: rojo.ProjectNode)
		node["$properties"] = {
			ChatVersion = "TextChatService",
		} :: rojo.NodeProperties
	end)

	-- a service none of the above has a word on is only there for the game that does
	for serviceName in CONTENT.Properties do
		if project.tree[serviceName] == nil then
			appendService(serviceName)
		end
	end

	-- the sky + the look of the light are tuned for a map, so they're swapped out along with it
	project.tree["Lighting"] = {
		["$path"] = `lib/lighting/{map}`,
	}

	-- ui labs reads the stories + a server that's told to runs the specs, neither is there for a player. a build has
	-- both unless it says otherwise, which the pipeline does for what it publishes. a server that runs its specs
	-- keeps them either way
	local isStoried = getFlag("STORIES_ENABLED", true)
	local globs: { string } = {}
	if not isStoried then
		table.move(STORY_GLOBS, 1, #STORY_GLOBS, #globs + 1, globs)
		if not getFlag("TESTS_ENABLED", false) then
			table.move(SPEC_GLOBS, 1, #SPEC_GLOBS, #globs + 1, globs)
		end
	end
	-- the harness is no more there for a player than a story is, so it goes where the stories go: the checker + a
	-- terminal see it, nothing requires it. a build that asks for it by name keeps + starts it, one that turns it
	-- down by name is rid of it whatever else it keeps, which is what the pipeline does to all it publishes
	if not getFlag("HARNESS_ENABLED", isStoried) then
		table.move(HARNESS_GLOBS, 1, #HARNESS_GLOBS, #globs + 1, globs)
	end
	if #globs > 0 then
		project.globIgnorePaths = globs
	end

	fs.writeFile(projectPath, serde.encode("json", project, true))
end
