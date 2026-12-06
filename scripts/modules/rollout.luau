--!strict
-- Packages
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
-- Modules
local deploy = require("./deploy")
-- Types
export type Build = {
	universeName: string,
	placeName: string,
	universe: deploy.UniverseConfig,
	place: deploy.PlaceConfig,
	rbxlPath: string,
}
export type Release = {
	Name: string,
	UniverseId: number,
	ApiKeyEnv: string,
	Project: string,
	Bootstrap: string,
	BootstrapProject: string,
	Bindings: { [string]: string },
	Managed: { [string]: boolean },
	PlaceFilter: string?,
}
type Run = (params: { string }, env: deploy.Env?) -> string
-- Constants
local ENVIRONMENT = "production"
local PROJECT_SECTIONS = { "state", "auth", "environments", "experience", "places", "passes", "products", "badges" }
-- References
-- Global Variables
-- Private Functions
local function absolute(path: string): string
	return `{process.cwd}/{path}`
end

local function run(params: { string }, env: deploy.Env?): string
	local result = process.exec("rollout", params, { env = env })
	local projectIndex = table.find(params, "--project")
	if projectIndex and table.find(params, "--json") then
		local report = if params[1] == "state" then "state-before" else params[1]
		local path = `{params[projectIndex + 1]}/{report}`
		-- keep partial apply evidence even when the CLI exits unsuccessfully
		fs.writeFile(`{path}.json`, result.stdout)
		fs.writeFile(`{path}.log`, result.stderr)
	end
	if result.stderr ~= "" then
		print(result.stderr)
	end
	assert(result.ok, `rollout {params[1]} failed with code {result.code}: {result.stdout}`)
	return result.stdout
end

local function arguments(command: string, release: Release): { string }
	return { command, "--project", release.Project, "--env", ENVIRONMENT }
end

local function preserveUnselected(release: Release, state: any)
	if not release.PlaceFilter or state == nil then
		return
	end
	local path = `{release.Project}/rollout.yml`
	local project = serde.decode("json", fs.readFile(path))
	for address in state.resources do
		if address == "experience" or address == `places.{release.PlaceFilter}` then
			continue
		end
		assert(not string.find(address, "~", 1, true), "settle rollout replacement records before a PLACE release")
		local section, label = string.match(address, "^([^%.]+)%.(.+)$")
		assert(section and label, `unrecognized rollout state address {address}`)
		project[section] = project[section] or {}
		project[section][label] = {}
	end
	fs.writeFile(path, serde.encode("json", project, true))
end

local function ensureComplete(report: any)
	assert(type(report) == "table", "rollout returned no report")
	assert(report.succeeded ~= false, "rollout did not complete the apply; see the saved report")
	assert(type(report.resources) == "table", "rollout returned no resource report")
	for _, resource in report.resources do
		assert(#(resource.skipped or {}) == 0, `rollout skipped properties of {resource.address}; see the saved report`)
		assert(#(resource.unconfirmed or {}) == 0, `rollout could not confirm {resource.address}; see the saved report`)
		assert(#(resource.held or {}) == 0, `rollout held changes to {resource.address}; see the saved report`)
		assert(#(resource.unjudged or {}) == 0, `rollout could not judge {resource.address}; see the saved report`)
		assert(resource.outcome ~= "failed", `rollout failed {resource.address}; see the saved report`)
	end
	assert(#(report.unsettledCreates or {}) == 0, "rollout has unsettled creates; see the saved report")
	for _, order in report.orders or {} do
		assert(not order.skipped, "rollout skipped an ordering change; see the saved report")
		assert(
			order.outcome ~= "failed" and order.outcome ~= "skipped" and order.outcome ~= "unconfirmed",
			"rollout did not finish ordering; see the saved report"
		)
	end
end

local function ensureApplied(envelope: any)
	assert(type(envelope) == "table", "rollout returned no apply envelope")
	ensureComplete(envelope.plan)
	if envelope.apply ~= nil then
		assert(envelope.apply.succeeded == true, "rollout did not confirm a successful apply")
		ensureComplete(envelope.apply)
	else
		-- the pinned CLI returns apply: null only when its successful plan has nothing to apply
		for _, resource in envelope.plan.resources do
			assert(resource.action == "none", `rollout returned no apply result for {resource.address}`)
		end
		assert(#(envelope.plan.orders or {}) == 0, "rollout returned no result for ordering changes")
	end
end
-- Class
local Module = {}

-- generated projects retain every managed label; a filtered run empties unselected properties, never removes labels
Module.prepare = function(builds: { Build }, placeFilter: string?): { Release }
	local releases: { Release } = {}
	local byUniverse: { [string]: { Build } } = {}
	for _, build in builds do
		if build.universe.universe_id > 0 and build.place.place_id > 0 then
			local groupName = `{build.universeName}/{build.place.version_type or "published"}`
			local group = byUniverse[groupName] or {}
			table.insert(group, build)
			byUniverse[groupName] = group
		end
	end
	local names = {}
	for name in byUniverse do
		table.insert(names, name)
	end
	table.sort(names)
	for _, groupName in names do
		local group = byUniverse[groupName]
		local name = group[1].universeName
		local universe = group[1].universe
		local source = `rollout/{name}`
		local project = serde.decode("yaml", fs.readFile(`{source}/rollout.yml`))
		local bindings = serde.decode("json", fs.readFile(`{source}/bindings.json`)) :: { [string]: string }
		assert(project.state == "datastore", `{source} must keep CI state in the experience`)
		assert(project.auth == "key-only", `{source} must use auth: key-only`)
		assert(project.languages == nil and project.translations == nil, `{source} must leave localization unmanaged`)
		for section in project do
			assert(table.find(PROJECT_SECTIONS, section), `{source} contains unsupported release section {section}`)
		end
		assert(project.environments.production.universe == universe.universe_id, `{source} names another universe`)
		assert(bindings.experience == tostring(universe.universe_id), `{source} adopts another universe`)
		local managed: { [string]: boolean } = { experience = true }
		for _, section in { "places", "passes", "products", "badges" } do
			for label in project[section] or {} do
				managed[`{section}.{label}`] = true
			end
		end
		for address in bindings do
			assert(managed[address], `{source} binds unmanaged resource {address}; reconcile its configuration first`)
		end
		local selected: { [string]: Build } = {}
		for _, build in group do
			assert(
				type(project.places) == "table" and type(project.places[build.placeName]) == "table",
				`{source} must configure places.{build.placeName} before publishing it`
			)
			assert(
				bindings[`places.{build.placeName}`] == tostring(build.place.place_id),
				`{source} must bind places.{build.placeName} to {build.place.place_id}`
			)
			selected[build.placeName] = build
		end
		local versionType: string? = nil
		for section, values in project do
			if section == "state" or section == "auth" or section == "environments" then
				continue
			end
			if section == "experience" then
				if placeFilter then
					project[section] = {}
				end
				continue
			end
			for label, properties in values do
				local build = if section == "places" then selected[label] else nil
				if build then
					local requestedVersion = build.place.version_type or "published"
					assert(
						not versionType or versionType == requestedVersion,
						"mixed saved/published builds need separate PLACE runs"
					)
					versionType = requestedVersion
					properties.file = absolute(build.rbxlPath)
				elseif placeFilter then
					-- unbound labels describe future creates, not existing resources to preserve. labels already
					-- present in remote state are also restored by preserveUnselected before the live plan
					values[label] = if bindings[`{section}.{label}`] then {} else nil
				elseif section == "places" then
					-- a place without a configured build still keeps its existing settings
					properties.file = nil
				end
			end
		end
		local destination = `build/rollout/{groupName}`
		fs.writeDir(destination)
		-- JSON is valid YAML and preserves apostrophes and multiline descriptions through Lune's encoder
		fs.writeFile(`{destination}/rollout.yml`, serde.encode("json", project, true))
		local patchPath = `{destination}/patches/saved-version.yml`
		if versionType == "saved" then
			fs.writeDir(`{destination}/patches`)
			fs.writeFile(
				patchPath,
				serde.encode("yaml", {
					["rollout-patch"] = { reason = "deploy.yml requests a saved version without putting it live" },
					resources = { place = { update = { publish = { params = { versionType = "Saved" } } } } },
				})
			)
		elseif fs.isFile(patchPath) then
			fs.removeFile(patchPath)
		end
		local resources: { [string]: { id: string } } = {}
		for address, id in bindings do
			resources[address] = { id = id }
		end
		local bootstrap = `{destination}/bootstrap.json`
		local snapshot = serde.encode("json", { format = 2, serial = 0, resources = resources }, true)
		fs.writeFile(bootstrap, snapshot)
		local bootstrapProject = `{destination}/bootstrap`
		fs.writeDir(`{bootstrapProject}/.rollout/state/{ENVIRONMENT}`)
		fs.writeFile(`{bootstrapProject}/.rollout/state/{ENVIRONMENT}/state.json`, snapshot)
		fs.writeFile(
			`{bootstrapProject}/rollout.yml`,
			serde.encode("json", {
				state = "local",
				auth = "key-only",
				environments = { [ENVIRONMENT] = { universe = universe.universe_id } },
			}, true)
		)
		table.insert(releases, {
			Name = name,
			UniverseId = universe.universe_id,
			ApiKeyEnv = universe.api_key_env,
			Project = destination,
			Bootstrap = bootstrap,
			BootstrapProject = bootstrapProject,
			Bindings = bindings,
			Managed = managed,
			PlaceFilter = placeFilter,
		})
	end
	return releases
end

Module.checkState = function(release: Release, state: any): boolean
	if state == nil then
		return false
	end
	assert(type(state.resources) == "table", "rollout returned no state resources")
	assert(
		next(state.pendingCreates or {}) == nil,
		"rollout state has unsettled creates; reconcile them before deploying"
	)
	assert(
		next(state.resources) ~= nil,
		"rollout state already exists but has no bindings; reconcile it before deploying"
	)
	for address in state.resources do
		assert(
			release.Managed[address],
			`{release.Name}: remote state binds unmanaged resource {address}; reconcile state manually before deploying; no resource will be removed automatically`
		)
	end
	for address, id in release.Bindings do
		local held = state.resources[address]
		assert(held and held.id == id, `{release.Name}: state binding {address} differs; reconcile it before deploying`)
	end
	return true
end

Module.ensureComplete = ensureComplete
Module.ensureApplied = ensureApplied

-- only called after every selected place builds; dry runs never enter this function
Module.release = function(releases: { Release }, execute: Run?, environment: deploy.Env?)
	local command = execute or run
	local inherited = environment or process.env
	local states: { [string]: boolean } = {}
	local environments: { [string]: deploy.Env } = {}
	for _, release in releases do
		local key = inherited[release.ApiKeyEnv]
		assert(key and key ~= "", `the key of {release.Name} is read from {release.ApiKeyEnv}, which isn't set`)
		environments[release.Name] = { ROLLOUT_API_KEY = key }
	end
	-- read every state before initializing any of them or publishing a place
	for _, release in releases do
		local params = { "state", "show", "--project", release.Project, "--env", ENVIRONMENT, "--json" }
		local raw = command(params, environments[release.Name])
		fs.writeFile(`{release.Project}/state-before.json`, raw)
		local state = serde.decode("json", raw)
		states[release.Name] = Module.checkState(release, state)
		preserveUnselected(release, state)
	end
	for _, release in releases do
		if not states[release.Name] then
			-- ordinary local-to-datastore push refuses an occupied destination under its lock, including a race after
			-- the read above. --from restores an arbitrary snapshot and must never be used for automatic adoption
			command({
				"state",
				"push",
				"--project",
				release.BootstrapProject,
				"--env",
				ENVIRONMENT,
			}, environments[release.Name])
			states[release.Name] = true
		end
	end
	-- all plans must succeed before any resource update is attempted
	for _, release in releases do
		local params = arguments("plan", release)
		table.insert(params, "--json")
		local raw = command(params, environments[release.Name])
		fs.writeFile(`{release.Project}/plan.json`, raw)
		ensureComplete(serde.decode("json", raw))
	end
	for _, release in releases do
		local params = arguments("apply", release)
		for _, flag in { "--yes", "--publish", "--json", "--universe", tostring(release.UniverseId) } do
			table.insert(params, flag)
		end
		local raw = command(params, environments[release.Name])
		fs.writeFile(`{release.Project}/apply.json`, raw)
		ensureApplied(serde.decode("json", raw))
		print(`rollout applied {release.Name}; report: {release.Project}/apply.json`)
	end
end

return Module
