--!strict
-- Packages
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
-- Modules
local deploy = require("../modules/deploy")
local rollout = require("../modules/rollout")
-- Types
type Build = rollout.Build
-- Constants
local CONFIG = deploy.readConfig("deploy.yml")
-- References
-- Global Variables
local passed = 0
-- Private Functions
local function check(name: string, callback: () -> ())
	callback()
	passed += 1
	print(`pass: {name}`)
end

local function fails(callback: () -> ())
	assert(not pcall(callback), "the invalid release was accepted")
end

local function buildsOf(universeName: string, placeName: string?): { Build }
	local universe = CONFIG.universes[universeName]
	local out: { Build } = {}
	for name, place in universe.places do
		if not placeName or placeName == name then
			table.insert(out, {
				universeName = universeName,
				placeName = name,
				universe = universe,
				place = place,
				rbxlPath = `build/{universeName}/{name}.rbxl`,
			})
		end
	end
	return out
end

local function readProject(path: string): any
	return serde.decode("yaml", fs.readFile(`{path}/rollout.yml`))
end

local function withFile(path: string, contents: string, callback: () -> ())
	local original = fs.readFile(path)
	fs.writeFile(path, contents)
	local ok, problem = pcall(callback)
	fs.writeFile(path, original)
	assert(ok, tostring(problem))
end
-- Class
check("all configured places adopt their existing IDs and build paths", function()
	local all: { Build } = {}
	for name in CONFIG.universes do
		for _, build in buildsOf(name) do
			table.insert(all, build)
		end
	end
	local releases = rollout.prepare(all)
	assert(#releases == 3)
	for _, release in releases do
		local project = readProject(release.Project)
		assert(project.state == "datastore")
		assert(project.auth == "key-only")
		assert(readProject(release.BootstrapProject).auth == "key-only")
		assert(project.languages == nil and project.translations == nil)
		assert(next(project.experience) and next(project.passes) and next(project.products))
		local state = serde.decode("json", fs.readFile(release.Bootstrap))
		assert(rollout.checkState(release, state))
		for address in state.resources do
			assert(not string.match(address, "^languages%.") and not string.match(address, "^translations%."))
		end
		for name, place in CONFIG.universes[release.Name].places do
			assert(release.Bindings[`places.{name}`] == tostring(place.place_id))
			assert(string.find(project.places[name].file, `build/{release.Name}/{name}.rbxl`, 1, true))
		end
	end
end)

check("project preparation refuses cookie auth, unsupported sections, and unmanaged adoption", function()
	local path = "rollout/shl2/rollout.yml"
	for _, change in { "auth", "languages", "translations", "assets", "observe" } do
		local project = readProject("rollout/shl2")
		project[change] = if change == "auth" then "allow-cookie" else { fr = {} }
		withFile(path, serde.encode("json", project, true), function()
			fails(function()
				rollout.prepare(buildsOf("shl2"))
			end)
		end)
	end
	local bindingsPath = "rollout/shl2/bindings.json"
	local bindings = serde.decode("json", fs.readFile(bindingsPath))
	bindings["translations.fr"] = "fr"
	withFile(bindingsPath, serde.encode("json", bindings, true), function()
		fails(function()
			rollout.prepare(buildsOf("shl2"))
		end)
	end)
end)

check("a place filter preserves labels and changes only the selected place", function()
	local release = rollout.prepare(buildsOf("shl2", "modern-root"), "modern-root")[1]
	local project = readProject(release.Project)
	assert(next(project.experience) == nil)
	assert(project.places["modern-root"].file)
	assert(next(project.places.root) == nil)
	assert(next(project.passes.extraSaveSlots) == nil)
	assert(release.Bindings["places.root"])
	assert(release.Bindings["passes.extraSaveSlots"])
end)

check("saved versions cannot accidentally publish", function()
	local builds = buildsOf("shl2", "root")
	builds[1].place = { place_id = builds[1].place.place_id, version_type = "saved" }
	local release = rollout.prepare(builds, "root")[1]
	local patch = serde.decode("yaml", fs.readFile(`{release.Project}/patches/saved-version.yml`))
	assert(patch.resources.place.update.publish.params.versionType == "Saved")
	local published = rollout.prepare(buildsOf("shl2", "root"), "root")[1]
	assert(not fs.isFile(`{published.Project}/patches/saved-version.yml`))
	assert(published.Project ~= release.Project)
	table.insert(builds, buildsOf("shl2", "modern-root")[1])
	local mixed = rollout.prepare(builds)
	assert(#mixed == 2)
	for _, target in mixed do
		local project = readProject(target.Project)
		assert((project.places.root.file ~= nil) ~= (project.places["modern-root"].file ~= nil))
	end
end)

check("missing or mismatched IDs stop before adoption", function()
	local builds = buildsOf("shl2", "root")
	builds[1].place = { place_id = 1 }
	fails(function()
		rollout.prepare(builds)
	end)
	local release = rollout.prepare(buildsOf("shl2"))[1]
	assert(not rollout.checkState(release, serde.decode("json", "null")))
	fails(function()
		rollout.checkState(release, { resources = { experience = { id = "1" } } })
	end)
	fails(function()
		rollout.checkState(release, { resources = {}, pendingCreates = { ["passes.vip"] = {} } })
	end)
end)

check("one shared key serves all experiences with state checks before the first write", function()
	local builds: { Build } = {}
	for name in CONFIG.universes do
		for _, build in buildsOf(name) do
			table.insert(builds, build)
		end
	end
	local releases = rollout.prepare(builds)
	assert(#releases == 3)
	local calls = 0
	fails(function()
		rollout.release(releases, function(): string
			calls += 1
			return "null"
		end, {})
	end)
	assert(calls == 0)
	local events: { string } = {}
	local report = serde.encode("json", { resources = {}, orders = {} })
	rollout.release(releases, function(params: { string }, env: deploy.Env?): string
		assert(env and env.ROLLOUT_API_KEY == "fabricated-key")
		assert(env.ROBLOSECURITY == nil)
		local event = params[1]
		if event == "state" then
			event ..= ` {params[2]}`
		end
		table.insert(events, event)
		if event == "state show" then
			return "null"
		elseif event == "state push" then
			assert(not table.find(params, "--force") and not table.find(params, "--from"))
			local projectIndex = assert(table.find(params, "--project"))
			assert(readProject(params[projectIndex + 1]).state == "local")
			return "adopted"
		elseif event == "apply" then
			assert(table.find(params, "--yes") and table.find(params, "--publish"))
			assert(not table.find(params, "--allow-purchases") and not table.find(params, "--allow-spending"))
			return serde.encode("json", {
				plan = { resources = {}, orders = {} },
				apply = { succeeded = true, resources = {}, orders = {} },
			})
		end
		return report
	end, { PUBLISH_ROBLOX_API_KEY = "fabricated-key" })
	assert(
		table.concat(events, ",")
			== "state show,state show,state show,state push,state push,state push,plan,plan,plan,apply,apply,apply"
	)
end)

check("unmanaged state stops full and place-only releases before any plan or write", function()
	for _, address in { "languages.fr", "translations.fr", "passes.pendingRemoval", "places.root~old" } do
		for _, filtered in { false, true } do
			local place = if filtered then "root" else nil
			local releases = rollout.prepare(buildsOf("shl2", place), place)
			local state = serde.decode("json", fs.readFile(releases[1].Bootstrap))
			state.resources[address] = { id = "123" }
			local calls = 0
			local ok, problem = pcall(function()
				rollout.release(releases, function(params: { string }): string
					calls += 1
					assert(params[1] == "state" and params[2] == "show", "unmanaged state reached a plan or write")
					return serde.encode("json", state)
				end, { PUBLISH_ROBLOX_API_KEY = "fabricated-key" })
			end)
			assert(not ok and string.find(tostring(problem), address, 1, true))
			assert(calls == 1)
		end
	end
end)

check("a place-only release excludes new unbound resources", function()
	local path = "rollout/shl2/rollout.yml"
	local original = fs.readFile(path)
	local project = serde.decode("yaml", original)
	project.passes.futurePass = { name = "Future pass" }
	project.products.futureProduct = { name = "Future product" }
	fs.writeFile(path, serde.encode("json", project, true))
	local ok, problem = pcall(function()
		local release = rollout.prepare(buildsOf("shl2", "root"), "root")[1]
		local filtered = readProject(release.Project)
		assert(filtered.passes.futurePass == nil and filtered.products.futureProduct == nil)
		assert(filtered.passes.extraSaveSlots and release.Bindings["passes.extraSaveSlots"])
	end)
	fs.writeFile(path, original)
	assert(ok, tostring(problem))
end)

check("a place-only release preserves a configured resource already created remotely", function()
	local path = "rollout/shl2/rollout.yml"
	local project = readProject("rollout/shl2")
	project.passes.futurePass = { name = "Future pass" }
	withFile(path, serde.encode("json", project, true), function()
		local releases = rollout.prepare(buildsOf("shl2", "root"), "root")
		local release = releases[1]
		local state = serde.decode("json", fs.readFile(release.Bootstrap))
		state.resources["passes.futurePass"] = { id = "123" }
		rollout.release(releases, function(params: { string }): string
			if params[1] == "state" then
				assert(params[2] == "show", "existing state was overwritten")
				return serde.encode("json", state)
			end
			local filtered = readProject(release.Project)
			assert(filtered.passes.futurePass and next(filtered.passes.futurePass) == nil)
			assert(filtered.languages == nil and filtered.translations == nil)
			if params[1] == "apply" then
				return '{"plan":{"resources":[],"orders":[]},"apply":null}'
			end
			return '{"resources":[],"orders":[]}'
		end, { PUBLISH_ROBLOX_API_KEY = "fabricated-key" })
	end)
end)

check("unmanaged state in a later experience prevents every adoption and plan", function()
	local builds = buildsOf("shl1")
	for _, build in buildsOf("shl3") do
		table.insert(builds, build)
	end
	local releases = rollout.prepare(builds)
	local calls = 0
	local ok, problem = pcall(function()
		rollout.release(releases, function(params: { string }): string
			calls += 1
			assert(params[1] == "state" and params[2] == "show", "a write or plan preceded the state checks")
			if calls == 1 then
				return "null"
			end
			local state = serde.decode("json", fs.readFile(releases[2].Bootstrap))
			state.resources["translations.fr"] = { id = "fr" }
			return serde.encode("json", state)
		end, { PUBLISH_ROBLOX_API_KEY = "fabricated-key" })
	end)
	assert(not ok and string.find(tostring(problem), "translations.fr", 1, true))
	assert(calls == 2)
end)

check("a later experience failure prevents every apply", function()
	local builds = buildsOf("shl1")
	for _, build in buildsOf("shl3") do
		table.insert(builds, build)
	end
	local releases = rollout.prepare(builds)
	local plans = 0
	local applies = 0
	fails(function()
		rollout.release(releases, function(params: { string }): string
			if params[1] == "state" then
				assert(params[2] == "show", "existing bindings were overwritten")
				local projectIndex = assert(table.find(params, "--project"))
				return fs.readFile(`{params[projectIndex + 1]}/bootstrap.json`)
			elseif params[1] == "apply" then
				applies += 1
			else
				plans += 1
				if plans == 2 then
					return serde.encode("json", {
						resources = { { address = "places.root", skipped = { { name = "file", reason = "refused" } } } },
					})
				end
			end
			return serde.encode("json", { resources = {}, orders = {} })
		end, { PUBLISH_ROBLOX_API_KEY = "fabricated-key" })
	end)
	assert(plans == 2 and applies == 0)
end)

check("incomplete plans stop before apply", function()
	for _, report in
		{
			{ resources = { { address = "places.root", skipped = { { name = "file", reason = "missing scope" } } } } },
			{ resources = {}, unsettledCreates = { { address = "passes.vip" } } },
			{ resources = { { address = "places.root", unconfirmed = { { name = "file" } } } } },
			{ resources = { { address = "ads.example", unjudged = { { name = "budget" } } } } },
			{ resources = {}, orders = { { outcome = "unconfirmed" } } },
		}
	do
		fails(function()
			rollout.ensureComplete(report)
		end)
	end
end)

check("apply envelopes accept confirmed writes and no-ops but reject incomplete results", function()
	local changed = { resources = { { address = "places.root", action = "update" } }, orders = {} }
	rollout.ensureApplied({
		plan = changed,
		apply = { succeeded = true, resources = { { address = "places.root", outcome = "updated" } }, orders = {} },
	})
	rollout.ensureApplied(serde.decode("json", '{"plan":{"resources":[{"action":"none"}],"orders":[]},"apply":null}'))
	for _, envelope in
		{
			{ resources = {}, orders = {} }, -- the CLI's result is never a flat report
			{ plan = changed }, -- a successful no-op cannot contain unapplied changes
			{ plan = { resources = {}, orders = { { section = "places" } } } },
			{ plan = changed, apply = { succeeded = false, resources = {} } },
			{
				plan = changed,
				apply = {
					succeeded = true,
					resources = { { address = "places.root", unconfirmed = { { name = "file" } } } },
				},
			},
			{
				plan = { resources = { { address = "places.root", skipped = { { name = "file" } } } } },
				apply = { succeeded = true, resources = {} },
			},
		}
	do
		fails(function()
			rollout.ensureApplied(envelope)
		end)
	end
end)

check("the pinned CLI reads every local adoption snapshot", function()
	for name in CONFIG.universes do
		local release = rollout.prepare(buildsOf(name))[1]
		local read = process.exec("rollout", {
			"state",
			"show",
			"--project",
			release.BootstrapProject,
			"--env",
			"production",
			"--json",
		})
		assert(read.ok, read.stderr)
		assert(rollout.checkState(release, serde.decode("json", read.stdout)))
	end
end)

-- the installed CLI validates the real project schema without real credentials or requests
check("every rollout project passes offline doctor", function()
	for name in CONFIG.universes do
		local release = rollout.prepare(buildsOf(name))[1]
		for _, path in { `rollout/{name}`, release.Project, release.BootstrapProject } do
			-- doctor still checks whether required credential variables exist in offline mode; these are never sent
			local result = process.exec("rollout", {
				"doctor",
				"--project",
				path,
				"--env",
				"production",
				"--offline",
				"--json",
			}, { env = { ROLLOUT_API_KEY = "offline-fixture-key" } })
			assert(result.ok, `offline doctor exited {result.code}: {string.sub(result.stdout .. result.stderr, -900)}`)
			local report = serde.decode("json", result.stdout)
			assert(report.healthy == true)
			assert(#report.cookieProperties == 0 and #report.cookieWrites == 0)
		end
	end
end)

print(`{passed} release pipeline checks passed`)
