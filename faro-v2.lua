if not game:IsLoaded() then
	game.Loaded:Wait()
end
do
	local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared", 30)
	if not shared or not shared:WaitForChild("Services", 10) then
		return
	end
	local gui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
	gui:WaitForChild("Game", 60)
	pcall(function()
		local back = require(game:GetService("ReplicatedStorage").Shared.Services.ReconnectService)
		for _ = 1, 45 do
			if back._resumeDone then
				break
			end
			task.wait(1)
		end
	end)
	pcall(function()
		local data = require(game:GetService("ReplicatedStorage").Packages.DataService).client
		for _ = 1, 60 do
			if data:get({ "Units" }) then
				break
			end
			task.wait(1)
		end
	end)
end

local env = getgenv()
if env.CodexBoot and os.clock() - env.CodexBoot < 6 then
	return
end
env.CodexBoot = os.clock()

if env.CodexCombatWindow then
	pcall(function()
		env.CodexCombatWindow:Unload()
	end)
	env.CodexCombatWindow = nil
end
env.CodexCombatReady = false

env.CodexCombatLog = {}
local function logEvent(ev, val)
	local log = env.CodexCombatLog
	log[#log + 1] = { t = tick(), ev = ev, val = tostring(val) }
	if #log > 100 then
		table.remove(log, 1)
	end
end

local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()
if not Rayfield then
	error("Central de Combate: falha ao carregar Rayfield Gen2 (https://sirius.menu/gen2)")
end

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local player = game:GetService("Players").LocalPlayer

if env.CodexAntiAfkConn then
	pcall(function()
		env.CodexAntiAfkConn:Disconnect()
	end)
	env.CodexAntiAfkConn = nil
end
local antiAfkState = { bumps = 0, lastBump = nil, idle = 0, log = {} }
env.CodexAntiAfk = antiAfkState
local function antiAfkBump()
	pcall(function()
		local vu = game:GetService("VirtualUser")
		local cam = workspace.CurrentCamera
		vu:CaptureController()
		vu:Button2Down(Vector2.new(0, 0), cam and cam.CFrame or CFrame.new())
		task.wait(0.2)
		vu:Button2Up(Vector2.new(0, 0), cam and cam.CFrame or CFrame.new())
	end)
	pcall(function()
		local vim = game:GetService("VirtualInputManager")
		vim:SendKeyEvent(true, Enum.KeyCode.F13, false, game)
		task.wait(0.05)
		vim:SendKeyEvent(false, Enum.KeyCode.F13, false, game)
	end)
	antiAfkState.bumps = antiAfkState.bumps + 1
	antiAfkState.lastBump = os.time()
end
env.CodexAntiAfkBump = antiAfkBump
env.CodexAntiAfkConn = player.Idled:Connect(function(seconds)
	antiAfkState.idle = seconds
	antiAfkState.idleAt = os.clock()
	table.insert(antiAfkState.log, math.floor(seconds))
	if #antiAfkState.log > 20 then
		table.remove(antiAfkState.log, 1)
	end
	antiAfkBump()
end)
local antiAfkGen = (env.CodexAntiAfkGen or 0) + 1
env.CodexAntiAfkGen = antiAfkGen
task.spawn(function()
	local tracker
	pcall(function()
		tracker = require(ReplicatedStorage.Shared.Services.ReconnectService.Modules.AfkTracker)
	end)
	local tick = 0
	while env.CodexAntiAfkGen == antiAfkGen do
		local robloxIdle = antiAfkState.idleAt and os.clock() - antiAfkState.idleAt < 60 and antiAfkState.idle or 0
		if tracker and robloxIdle < 600 then
			local now = os.clock()
			tracker._lastInputAt, tracker._lastFocusedInputAt = now, now
		end
		tick = tick + 1
		if tick % 8 == 0 then
			antiAfkBump()
		end
		task.wait(30)
	end
end)

local function attackState()
	local s = env.CodexAutoAttack
	if not s then
		s = { running = false, range = 50, orders = 0 }
		env.CodexAutoAttack = s
	end
	if type(s.range) ~= "number" then
		s.range = 50
	end
	return s
end

local function startAttack()
	local state = attackState()
	if state.running then
		return
	end
	state.running = true
	state.error = nil
	state.gen = (state.gen or 0) + 1
	local gen = state.gen
	task.spawn(function()
		local ok, err = pcall(function()
			local combat = require(ReplicatedStorage.Shared.Services.CombatService)
			local tag = require(ReplicatedStorage.Shared.Configs.EnemiesConfig).Tags.Attackable
			local EnemyInfo = require(ReplicatedStorage.Shared.Information.Enemies)
			while state.running and state.gen == gen do
				local char = player.Character
				local root = char and char:FindFirstChild("HumanoidRootPart")
				local leads = env.CodexJornada and env.CodexJornada.active and not (env.CodexRaidFarm and env.CodexRaidFarm.busy)
				if root and not leads and not combat:IsAnyFighting() then
					local best, dist = nil, state.range
					local megaOn = env.CodexMegaBrain and env.CodexMegaBrain.running
					local raidOn = env.CodexRaidFarm and env.CodexRaidFarm.running and env.CodexRaidFarm.entered
					local raidBoss = nil
					if raidOn and type(env.CodexRaidBossId) == "string" then
						raidBoss = string.lower(env.CodexRaidBossId)
					end
					local boss, bossDist = nil, math.huge
					for _, enemy in ipairs(CollectionService:GetTagged(tag)) do
						if enemy:IsA("Model") and enemy.Parent and enemy.PrimaryPart then
							local d = (enemy.PrimaryPart.Position - root.Position).Magnitude
							if combat:GetFreeSlots(enemy) > 0 then
								if d < dist then
									best, dist = enemy, d
								end
								if megaOn or raidOn then
									local n = string.lower(enemy.Name)
									local isBoss = false
									local def = EnemyInfo[enemy.Name]
									if megaOn and not raidOn and def and def.Boss and not def.RaidBoss and d < 400 then
										isBoss = true
									end
									if raidBoss and (n == raidBoss or string.find(raidBoss, n, 1, true) or string.find(n, raidBoss, 1, true)) then
										isBoss = true
									end
									if isBoss and d < bossDist then
										boss, bossDist = enemy, d
									end
								end
							end
						end
									end
					if raidOn then
						local shielded = false
						pcall(function()
							shielded = require(ReplicatedStorage.Shared.Services.RaidsService):IsShielded()
						end)
						if shielded or not boss then
							local near, nd = nil, math.huge
							for _, enemy in ipairs(CollectionService:GetTagged(tag)) do
								if enemy ~= boss and enemy:IsA("Model") and enemy.PrimaryPart and combat:GetFreeSlots(enemy) > 0 then
									local d = (enemy.PrimaryPart.Position - root.Position).Magnitude
									if d < nd and d < 1500 then
										near, nd = enemy, d
									end
								end
							end
							boss, bossDist = near or boss, near and nd or bossDist
						end
						if boss and bossDist > 45 and bossDist < 1500 then
							local p = boss.PrimaryPart.Position
							char:PivotTo(CFrame.new(p + Vector3.new(0, 5, 18), p))
						end
					end
					local target = boss or best
					if target then
						combat:SendTo(target, true, false)
						state.orders = state.orders + 1
						state.lastTarget = target.Name
					end
				end
				task.wait(0.8)
			end
		end)
		if not ok and state.gen == gen then
			state.running = false
			state.error = tostring(err)
		end
	end)
end

local function stopAttack()
	local s = env.CodexAutoAttack
	if s then
		s.running = false
	end
end

local selectedStarKey = (env.CodexStarSpin and env.CodexStarSpin.star) or "GokuEgg"
env.CodexCombatSelectedStar = selectedStarKey

local function spinState()
	local s = env.CodexStarSpin
	if not s then
		s = { running = false, count = 0, star = selectedStarKey }
		env.CodexStarSpin = s
	end
	if not s.star then
		s.star = selectedStarKey
	end
	return s
end

local function startSpin()
	local s = spinState()
	if s.running then
		return
	end
	s.running = true
	s.reason = nil
	s.gen = (s.gen or 0) + 1
	local gen = s.gen
	task.spawn(function()
		local ok, err = pcall(function()
			local svc = require(ReplicatedStorage.Shared.Services.SummonService)
			local cfg = require(ReplicatedStorage.Shared.Configs.SummonConfig)
			local stars = require(ReplicatedStorage.Shared.Information.SummonStars)
			local price = require(ReplicatedStorage.Shared.Modules.StarPrice)
			local UnitsDef = require(ReplicatedStorage.Shared.Information.Units)
			while s.running and s.gen == gen do
				while s.running and s.gen == gen and env.CodexRaidFarm and env.CodexRaidFarm.busy do
					s.reason = "Pausado durante a raid"
					task.wait(3)
				end
				if s.reason == "Pausado durante a raid" then
					s.reason = nil
				end
				while s.running and s.gen == gen and env.CodexJornada and env.CodexJornada.active do
					task.wait(1)
				end
				if not (s.running and s.gen == gen) then
					break
				end
				local key = s.star or selectedStarKey
				local star = stars[key] or stars.GokuEgg
				assert(star and svc.Network, "Estrela indisponível")
				if svc:GetBalance(star.Currency) < price.ForPlayer(star, player) or svc:GetFreeSlots() <= 0 then
					s.reason = "Aguardando ienes ou espaço livre"
					task.wait(3)
				else
					s.reason = nil
					local result = svc.Network:fetch("Open", key)
					if typeof(result) ~= "table" or typeof(result.Results) ~= "table" or #result.Results == 0 then
						s.reason = "O servidor recusou o giro"
						task.wait(3)
					else
						s.count = s.count + #result.Results
						local lot = {}
						for _, r in ipairs(result.Results) do
							local id = type(r) == "table" and (r.Name or r.Id or r.Unit) or r
							local def = UnitsDef[id]
							if def then
								local shiny = type(r) == "table" and r.Shiny == true
								lot[#lot + 1] = { id = id, rarity = def.Rarity, shiny = shiny }
								local rare = def.Rarity == "Mythical" or def.Rarity == "Secret" or def.Rarity == "Special"
								if rare or (shiny and def.Rarity == "Legendary") then
									env.CodexNews = env.CodexNews or {}
									table.insert(env.CodexNews, { type = "drop", data = { id = id, name = def.DisplayName or id, rarity = def.Rarity, shiny = shiny, star = key } })
								end
							end
						end
						s.last = lot
						task.wait(math.max(1, cfg.OpenCycleSeconds / math.max(1, tonumber(svc:GetOpenSpeed(key)) or 1)))
					end
				end
			end
		end)
		if not ok and s.gen == gen then
			s.reason = "Falha ao girar: " .. tostring(err)
			s.running = false
		end
	end)
end

local function stopSpin()
	local s = env.CodexStarSpin
	if s then
		s.running = false
	end
end

local function fusionState()
	local s = env.CodexFusion
	if not s then
		s = { running = false, interval = 5, fused = 0, calls = 0, targetUid = nil, reason = nil }
		env.CodexFusion = s
	end
	if type(s.interval) ~= "number" then
		s.interval = 5
	end
	return s
end

local function getInventoryUnits()
	local okClient, ds = pcall(function()
		return require(ReplicatedStorage.Packages.DataService).client
	end)
	if not okClient or not ds then
		return {}, {}
	end
	local okU, unitsAll = pcall(function()
		return ds:get({ "Units" })
	end)
	local okE, eqList = pcall(function()
		return ds:get({ "EquippedUnits" })
	end)
	local eq = {}
	if okE and type(eqList) == "table" then
		for _, v in pairs(eqList) do
			if type(v) == "string" then
				eq[v] = true
			end
		end
	end
	return (okU and type(unitsAll) == "table" and unitsAll) or {}, eq
end

local function startFusion()
	local s = fusionState()
	if s.running then
		return
	end
	s.running = true
	s.reason = nil
	s.gen = (s.gen or 0) + 1
	local gen = s.gen
	task.spawn(function()
		local ok, err = pcall(function()
			local svc = require(ReplicatedStorage.Shared.Services.UnitsService)
			local UnitsInfo = require(ReplicatedStorage.Shared.Information.Units)
			while s.running and s.gen == gen do
				while env.CodexHold do
					task.wait(1)
				end
				local target = s.targetUid
				if not target then
					s.reason = "Escolha um personagem no dropdown"
					task.wait(1)
				else
					local unitsAll, eq = getInventoryUnits()
					if type(unitsAll[target]) ~= "table" then
						s.reason = "Personagem escolhido não está mais no inventário"
						task.wait(1)
					else
						local ids = {}
						for uid, u in pairs(unitsAll) do
							if
								uid ~= target
								and type(u) == "table"
								and u.Locked ~= true
								and not eq[uid]
								and UnitsInfo[u.Name] ~= nil
							then
								ids[#ids + 1] = uid
							end
						end
						if #ids == 0 then
							s.reason = "Nada para fundir (equipados e trancados ficam de fora)"
							task.wait(2)
						else
							local result = svc:Fuse(ids, target)
							s.calls = s.calls + 1
							if type(result) == "table" and result.Refusal then
								s.reason = "Recusado: " .. tostring(result.Refusal)
								local waitFor = math.max(1, s.interval)
								if result.Refusal == "Cooldown" and type(result.Seconds) == "number" then
									s.reason = s.reason .. " (" .. tostring(result.Seconds) .. "s)"
									waitFor = math.max(waitFor, result.Seconds)
								end
								task.wait(waitFor)
							else
								s.fused = s.fused + #ids
								s.reason = nil
								task.wait(math.max(1, s.interval))
							end
						end
					end
				end
			end
		end)
		if not ok and s.gen == gen then
			s.reason = "Falha ao fundir: " .. tostring(err)
			s.running = false
		end
	end)
end

local function stopFusion()
	local s = env.CodexFusion
	if s then
		s.running = false
	end
end

local equipBestToggle -- declarado antes: o watchdog (abaixo) lê o handle

local function equipBestState()
	local s = env.CodexAutoEquipBest
	if not s then
		s = { running = false, equips = 0, calls = 0, reason = nil, lastSignature = nil }
		env.CodexAutoEquipBest = s
	end
	return s
end

local function inventorySignature(unitsAll)
	local uids = {}
	for uid in pairs(unitsAll) do
		uids[#uids + 1] = uid
	end
	table.sort(uids)
	local parts = {}
	for _, uid in ipairs(uids) do
		local u = unitsAll[uid]
		if type(u) == "table" then
			parts[#parts + 1] = table.concat({
				tostring(u.Name),
				tostring(u.Level),
				tostring(u.FusedXP),
				tostring(u.Shiny),
				tostring(u.Locked),
			}, "|")
		end
	end
	return table.concat(parts, ";")
end

local function callEquipBest(force)
	local s = equipBestState()
	local unitsAll = getInventoryUnits()
	local signature = inventorySignature(unitsAll)
	if not force and signature == s.lastSignature then
		return 3
	end
	if not force then
		local better = true
		pcall(function()
			local Stats = require(ReplicatedStorage.Shared.Modules.UnitStats)
			local _, eq = getInventoryUnits()
			local all, now = {}, 0
			for uid, u in pairs(unitsAll) do
				local a = Stats.GetAttack(u)
				all[#all + 1] = a
				if eq[uid] then
					now = now + a
				end
			end
			table.sort(all, function(a, b) return a > b end)
			local top = 0
			for i = 1, player:GetAttribute("UnitEquipSlots") or 3 do
				top = top + (all[i] or 0)
			end
			better = top > now + 0.5
		end)
		if not better then
			s.lastSignature = signature
			s.reason = nil
			return 4
		end
	end
	local svc = require(ReplicatedStorage.Shared.Services.UnitsService)
	local result = svc:EquipBest()
	s.calls = s.calls + 1
	if type(result) == "table" and result.Refusal then
		s.reason = "Recusado: " .. tostring(result.Refusal)
		if result.Refusal == "Cooldown" and type(result.Seconds) == "number" then
			s.reason = s.reason .. " (" .. tostring(result.Seconds) .. "s)"
			return math.max(5, result.Seconds)
		end
		s.lastSignature = signature
		return 5
	end
	s.equips = s.equips + 1
	s.reason = nil
	s.lastSignature = signature
	return 3
end

local function startAutoEquipBest()
	local s = equipBestState()
	if s.running then
		return
	end
	s.running = true
	s.reason = nil
	s.lastSignature = nil
	s.gen = (s.gen or 0) + 1
	local gen = s.gen
	task.spawn(function()
		local ok, err = pcall(function()
			while s.running and s.gen == gen do
				task.wait(callEquipBest(false))
			end
		end)
		if not ok and s.gen == gen then
			s.reason = "Falha ao equipar best: " .. tostring(err)
			s.running = false
		end
	end)
end

local function stopAutoEquipBest()
	local s = env.CodexAutoEquipBest
	if s then
		s.running = false
	end
end

local dailyTicketToggle -- declarado antes: o watchdog (abaixo) lê o handle
local dailyTicketButton

local function dailyTicketState()
	local s = env.CodexDailyTicket
	if not s then
		s = { running = false, claims = 0, calls = 0, reason = nil, secondsToClaim = nil }
		env.CodexDailyTicket = s
	end
	return s
end

local function claimDailyTicketOnce(force)
	local s = dailyTicketState()
	local svc = require(ReplicatedStorage.Shared.Services.RaidsService)
	local secs = nil
	pcall(function()
		secs = svc:GetSecondsToClaim()
	end)
	if type(secs) == "number" then
		s.secondsToClaim = secs
	end
	if not force and type(secs) == "number" and secs > 0 then
		s.reason = "Ticket diário em " .. tostring(math.ceil(secs)) .. "s"
		return math.min(300, math.max(30, secs))
	end
	s.calls = s.calls + 1
	local result = svc:ClaimDailyTicket()
	if type(result) == "table" and result.Ok == false then
		s.reason = "Ticket recusado: " .. tostring(result.Message or "tente de novo")
		pcall(function()
			secs = svc:GetSecondsToClaim()
		end)
		if type(secs) == "number" then
			s.secondsToClaim = secs
			if secs > 0 then
				return math.min(300, math.max(30, secs))
			end
		end
		return 60
	end
	if type(result) ~= "table" then
		s.reason = "Ticket sem resposta do servidor"
		return 60
	end
	s.claims = s.claims + 1
	s.reason = "Ticket diário reivindicado"
	pcall(function()
		local novo = svc:GetSecondsToClaim()
		if type(novo) == "number" then
			s.secondsToClaim = novo
		end
	end)
	return 300
end

local function startDailyTicket()
	local s = dailyTicketState()
	if s.running then
		return
	end
	s.running = true
	s.reason = nil
	s.gen = (s.gen or 0) + 1
	local gen = s.gen
	task.spawn(function()
		local ok, err = pcall(function()
			while s.running and s.gen == gen do
				task.wait(claimDailyTicketOnce(false))
			end
		end)
		if not ok and s.gen == gen then
			s.reason = "Falha no ticket diário: " .. tostring(err)
			s.running = false
		end
	end)
end

local function stopDailyTicket()
	local s = env.CodexDailyTicket
	if s then
		s.running = false
	end
end

local function dailySpinState()
	env.CodexDailySpin = env.CodexDailySpin or { running = false, spins = 0 }
	return env.CodexDailySpin
end
local function dailySpinOnce()
	local s = dailySpinState()
	local cfg = require(ReplicatedStorage.Shared.Configs.DailySpinConfig)
	local client = require(ReplicatedStorage.Packages.DataService).client
	local function left()
		local d = client:get({ "DailySpin" }) or {}
		return math.max((d.LastFree or 0) + cfg.CooldownSeconds - workspace:GetServerTimeNow(), 0)
	end
	s.seconds = left()
	if s.seconds > 0 then
		s.reason = nil
		return math.clamp(s.seconds, 5, 120)
	end
	local wheel = require(ReplicatedStorage.Shared.UI.DailySpin.Wheel)
	if not wheel.Network or wheel._spinning then
		s.reason = "Esperando a roleta abrir"
		return 10
	end
	local ok, result = pcall(wheel.Network.fetch, wheel.Network, "Spin")
	if not ok or type(result) ~= "table" or result.Ok ~= true then
		s.reason = "A roleta recusou: " .. tostring(type(result) == "table" and result.Message or "sem resposta")
		return 60
	end
	local prize = require(ReplicatedStorage.Shared.Information.DailySpin)[result.Reward] or {}
	s.spins = s.spins + 1
	s.reason = nil
	s.last = { id = prize.Id or prize.Type, kind = prize.Type, amount = prize.Amount or 1, t = os.time() }
	env.CodexNews = env.CodexNews or {}
	table.insert(env.CodexNews, { type = "wheel", data = s.last })
	task.wait(1)
	s.seconds = left()
	return 30
end

local function achievementsState()
	env.CodexAchievements = env.CodexAchievements or { running = false, claimed = 0 }
	return env.CodexAchievements
end
local function achievementsOnce()
	local s = achievementsState()
	local A = require(ReplicatedStorage.Shared.Modules.AchievementProgress)
	local client = require(ReplicatedStorage.Packages.DataService).client
	local panel = require(ReplicatedStorage.Shared.UI.Stats.Panel)
	for _, a in ipairs(A.List) do
		if A.CanClaim(a, client:get({})) and panel.Network then
			pcall(panel.Network.fetch, panel.Network, "Claim", a.Id)
			task.wait(1)
			if A.IsClaimed(client:get({}), a.Id) then
				s.claimed = s.claimed + 1
				s.last = { id = a.Id, t = os.time() }
				env.CodexNews = env.CodexNews or {}
				table.insert(env.CodexNews, { type = "achievement", data = { id = a.Id, name = a.DisplayName, ladder = a.Ladder } })
			end
		end
	end
	return 45
end

local function looper(state, once, label)
	local function start()
		local s = state()
		if s.running then
			return
		end
		s.running, s.gen = true, (s.gen or 0) + 1
		local gen = s.gen
		task.spawn(function()
			while s.running and s.gen == gen do
				local ok, wait = pcall(once)
				if not ok then
					s.reason = "Falha " .. label .. ": " .. tostring(wait)
				end
				task.wait(ok and wait or 60)
			end
		end)
	end
	local function stop()
		state().running = false
	end
	return start, stop
end
local startDailySpin, stopDailySpin = looper(dailySpinState, dailySpinOnce, "na roleta")
local startAchievements, stopAchievements = looper(achievementsState, achievementsOnce, "nas conquistas")

local attackToggle -- declarado antes: o Mega Brain desliga o handle ao desligar
local spinToggle -- idem (a declaração antiga da aba Combate foi removida)
local megaToggle -- declarado antes: o watchdog (abaixo) lê o handle
local raidToggle -- idem
local fusionToggle -- idem
local fusionModeDropdown -- idem

local function megaBrainState()
	local s = env.CodexMegaBrain
	if not s then
		s = { running = false, reason = nil }
		env.CodexMegaBrain = s
	end
	return s
end

local function megaFusionState()
	local s = env.CodexMegaFusion
	if not s then
		s = { running = false, fused = 0, calls = 0, targetUid = nil, targetStartLevel = nil, reason = nil }
		env.CodexMegaFusion = s
	end
	return s
end

local MEGA_FODDER_RANK = { Common = 1, Rare = 2, Epic = 3, Legendary = 4 }

local TEAM_RANK = { Mythical = true, Special = true, Raid = true, Secret = true }
local function baseAttack(u)
	local copy = table.clone(u)
	copy.Level = 1
	return require(ReplicatedStorage.Shared.Modules.UnitStats).GetAttack(copy)
end
env.CodexBaseAttack = baseAttack
local function dreamTeam(unitsAll)
	local UnitsInfo = require(ReplicatedStorage.Shared.Information.Units)
	local list = {}
	for uid, u in pairs(unitsAll) do
		local def = type(u) == "table" and UnitsInfo[u.Name]
		if def and TEAM_RANK[def.Rarity] then
			list[#list + 1] = { uid = uid, u = u, def = def, base = baseAttack(u) }
		end
	end
	table.sort(list, function(a, b)
		if a.base ~= b.base then
			return a.base > b.base
		end
		if (a.u.Level or 0) ~= (b.u.Level or 0) then
			return (a.u.Level or 0) > (b.u.Level or 0)
		end
		if (a.u.XP or 0) ~= (b.u.XP or 0) then
			return (a.u.XP or 0) > (b.u.XP or 0)
		end
		return a.uid < b.uid
	end)
	local team, set = {}, {}
	for i = 1, math.min(#list, player:GetAttribute("UnitEquipSlots") or 5) do
		team[i], set[list[i].uid] = list[i], true
	end
	return team, set
end

env.CodexTeam = dreamTeam

local FUSION_LABEL = { split = "Split", focus = "Focus" }
local function fusionMode()
	return env.CodexMegaConfig and env.CodexMegaConfig.fusionMode == "focus" and "focus" or "split"
end
local function pickFocus(pool, mode)
	local isMax = require(ReplicatedStorage.Shared.Modules.UnitStats).IsMaxLevel
	local best
	for _, c in ipairs(pool) do
		if not isMax(c.u) then
			if mode == "focus" then
				return c -- o time ideal já vem do maior dano base para o menor
			end
			local l, x = c.u.Level or 0, c.u.XP or 0
			if not best or l < (best.u.Level or 0) or (l == (best.u.Level or 0) and x > (best.u.XP or 0)) then
				best = c
			end
		end
	end
	return best
end
env.CodexFocus = pickFocus

local function aimFusion(s, pool)
	local mode = fusionMode()
	local focus, target = pickFocus(pool, mode), nil
	if not focus then
		s.targetUid, s.targetStartLevel = nil, nil
		return nil
	end
	if mode == "focus" then
		target = focus
	else
		for _, c in ipairs(pool) do
			if c.uid == s.targetUid then
				target = c
			end
		end
		local maxed = target and require(ReplicatedStorage.Shared.Modules.UnitStats).IsMaxLevel(target.u)
		local done = target and s.targetStartLevel and (target.u.Level or 0) > s.targetStartLevel
		local newcomer = target and (focus.u.Level or 0) < (target.u.Level or 0) - 1
		if not target or maxed or done or newcomer then
			target = focus
			s.targetStartLevel = nil
		end
	end
	if s.targetUid ~= target.uid or not s.targetStartLevel then
		s.targetUid, s.targetStartLevel = target.uid, target.u.Level
	end
	if env.CodexMegaConfig and env.CodexMegaConfig.focus ~= target.uid then
		env.CodexMegaConfig.focus = target.uid
		if env.CodexSaveMega then
			env.CodexSaveMega()
		end
	end
	return target
end

local function setFusionMode(mode)
	assert(FUSION_LABEL[mode], "modo desconhecido")
	if fusionMode() == mode then
		return
	end
	env.CodexMegaConfig.fusionMode = mode
	if env.CodexSaveMega then
		env.CodexSaveMega()
	end
	local s = megaFusionState()
	s.targetUid, s.targetStartLevel = nil, nil
	if s.running then
		pcall(function()
			aimFusion(s, (dreamTeam((getInventoryUnits()))))
		end)
	end
end

local function trackFusion(s, target)
	local need = require(ReplicatedStorage.Shared.Modules.UnitStats).GetXpNeeded
	local total = target.u.XP or 0
	for l = 1, (target.u.Level or 1) - 1 do
		total = total + need(target.u, l)
	end
	local now, m = os.clock(), s.mark
	if not m or m.uid ~= target.uid or total < m.xp or now < m.t then
		s.mark = { uid = target.uid, xp = total, t = now }
	elseif now - m.t >= 60 then
		local keep = math.exp((m.t - now) / 1800)
		s.gained = (s.gained or 0) * keep + total - m.xp
		s.spent = (s.spent or 0) * keep + now - m.t
		s.mark = { uid = target.uid, xp = total, t = now }
		if s.spent >= 180 then
			s.rate = s.gained / s.spent
		end
	end
end

local function startMegaFusion()
	local s = megaFusionState()
	if s.running then
		return
	end
	s.running = true
	s.reason = nil
	s.targetUid = s.targetUid or (env.CodexMegaConfig and env.CodexMegaConfig.focus)
	s.targetStartLevel = nil
	s.gen = (s.gen or 0) + 1
	local gen = s.gen
	task.spawn(function()
		local ok, err = pcall(function()
			local svc = require(ReplicatedStorage.Shared.Services.UnitsService)
			local UnitsInfo = require(ReplicatedStorage.Shared.Information.Units)
			while s.running and s.gen == gen do
				while env.CodexHold and s.running and s.gen == gen do
					s.reason = "Pausada durante a fabricação"
					task.wait(1)
				end
				while s.running and s.gen == gen and env.CodexJornada and env.CodexJornada.ownsFusion and env.CodexJornada.ownsFusion() do
					task.wait(1)
				end
				if not (s.running and s.gen == gen) then
					break
				end
				local unitsAll, eq = getInventoryUnits()
				local pool, inTeam = dreamTeam(unitsAll)
				local candidates, fodder = pool, {}
				local UnitStats, weakest = require(ReplicatedStorage.Shared.Modules.UnitStats), nil
				for uid in pairs(eq) do
					local a = unitsAll[uid] and UnitStats.GetAttack(unitsAll[uid])
					weakest = a and math.min(weakest or a, a) or weakest
				end
				for uid, u in pairs(unitsAll) do
					local def = type(u) == "table" and UnitsInfo[u.Name]
					if def and MEGA_FODDER_RANK[def.Rarity] ~= nil and u.Locked ~= true and not eq[uid] and not inTeam[uid] and not (weakest and UnitStats.GetAttack(u) > weakest) then
						fodder[#fodder + 1] = { uid = uid, u = u, def = def }
					end
				end
				local target = aimFusion(s, pool)
				if target then
					trackFusion(s, target)
				end
				if #candidates == 0 then
					s.targetUid = nil
					s.targetStartLevel = nil
					s.reason = "Nenhum personagem forte para upar"
					task.wait(5)
				elseif not target then
					s.reason = "Time todo no level máximo"
					task.wait(5)
				elseif #fodder == 0 then
					s.reason = "Sem personagem Legendary ou abaixo para fundir"
					task.wait(5)
				else
					table.sort(fodder, function(a, b)
						local ra = MEGA_FODDER_RANK[a.def.Rarity] or 99
						local rb = MEGA_FODDER_RANK[b.def.Rarity] or 99
						if ra ~= rb then
							return ra < rb
						end
						if a.u.Level ~= b.u.Level then
							return (a.u.Level or 0) < (b.u.Level or 0)
						end
						return a.uid < b.uid
					end)
					local ids = {}
					for _, f in ipairs(fodder) do
						if f.uid ~= s.targetUid then
							ids[#ids + 1] = f.uid
						end
					end
					if #ids == 0 then
						s.reason = "Sem personagem Legendary ou abaixo para fundir"
						task.wait(5)
					else
						if env.CodexHold then
							continue
						end
						local result = svc:Fuse(ids, s.targetUid)
						s.calls = s.calls + 1
						if type(result) == "table" and result.Refusal then
							s.reason = "Recusado: " .. tostring(result.Refusal)
							local waitFor = 20
							if result.Refusal == "Cooldown" and type(result.Seconds) == "number" then
								s.reason = s.reason .. " (" .. tostring(result.Seconds) .. "s)"
								waitFor = math.max(waitFor, result.Seconds)
							end
							task.wait(waitFor)
						else
							s.fused = s.fused + #ids
							s.reason = nil
							task.wait(20)
						end
					end
				end
			end
		end)
		if not ok and s.gen == gen then
			s.reason = "Falha na fusão Mega Brain: " .. tostring(err)
			s.running = false
		end
	end)
end

local function stopMegaFusion()
	local s = env.CodexMegaFusion
	if s then
		s.running = false
	end
end

local function currentWorldId(ts)
	local ok, cur = pcall(function()
		return ts:GetWorld()
	end)
	if not ok then
		return nil
	end
	if type(cur) == "table" then
		return cur.Id
	end
	return cur
end

local MEGA_BASES = {}
pcall(function()
	local I = ReplicatedStorage.Shared.Information
	local Units, Stars = require(I.Units), require(I.SummonStars)
	for _, w in ipairs(require(I.Worlds)) do
		if not w.Hidden and not w.Lobby and w.Id ~= "Trial" then
			for egg, star in pairs(Stars) do
				local first = Units[star.Units[1]]
				if (star.World or first and first.Category or "DBZ") == w.Id then
					MEGA_BASES[#MEGA_BASES + 1] = { id = w.Id, egg = egg, name = w.DisplayName, price = w.Price or 0 }
				end
			end
		end
	end
	table.sort(MEGA_BASES, function(a, b)
		return a.price > b.price
	end)
end)
if #MEGA_BASES == 0 then
	MEGA_BASES[1] = { id = "DBZ", egg = "GokuEgg", name = "Super Island", price = 0 }
end
local function megaBase()
	local open
	pcall(function()
		open = require(ReplicatedStorage.Packages.DataService).client:get({ "DiscoveredWorlds" })
	end)
	if type(open) == "table" then
		for _, b in ipairs(MEGA_BASES) do
			if open[b.id] == true or b.price == 0 then
				return b
			end
		end
	end
	return MEGA_BASES[#MEGA_BASES]
end
env.CodexBestRaid = function()
	local base = megaBase()
	local ok, id = pcall(function()
		local Shared = ReplicatedStorage.Shared
		local Raids, Enemies, UnitStats = require(Shared.Information.Raids), require(Shared.Information.Enemies), require(Shared.Modules.UnitStats)
		local all = require(ReplicatedStorage.Packages.DataService).client:get({})
		local dps = 0
		for _, uid in pairs(all.EquippedUnits or {}) do
			local u = (all.Units or {})[uid]
			if u then
				dps = dps + UnitStats.GetAttack(u)
			end
		end
		dps = math.max(dps * 1.05, env.CodexJornada and tonumber(env.CodexJornada.dps) or 0)
		local last
		for _, b in ipairs(MEGA_BASES) do
			local raid = Raids[b.id .. "Raid"]
			if raid and ((all.DiscoveredWorlds or {})[b.id] == true or b.price == 0) then
				local need = raid.BossHealth
				for _, phase in ipairs(raid.Phases or {}) do
					for _, e in ipairs(phase.Enemies or {}) do
						need = need + e.Count * (Enemies[e.Id] and Enemies[e.Id].Health or 0)
					end
				end
				last = b.id .. "Raid"
				if dps * 480 >= need then
					return last
				end
			end
		end
		return last
	end)
	return ok and id or base.id .. "Raid"
end

local function travelToMegaBase()
	local mb = megaBrainState()
	if mb.travelling then
		return
	end
	mb.travelling = true
	task.wait(2.5)
	if env.CodexJornada and env.CodexJornada.active then
		mb.travelling = false
		return
	end
	local ok, err = pcall(function()
		local ts = require(ReplicatedStorage.Shared.Services.TravelService)
		local base = megaBase()
		if currentWorldId(ts) ~= base.id then
			mb.reason = "Viajando para " .. base.name .. "..."
			local went, message = env.CodexViaja(base.id)
			local result = { Ok = went, Message = message }
			if type(result) == "table" and not result.Ok then
				mb.reason = "Não consegui ir para " .. base.name .. ": " .. tostring(result.Message or "ilha bloqueada")
				return
			end
			for _ = 1, 20 do
				if currentWorldId(ts) == base.id then
					break
				end
				task.wait(1)
			end
			if currentWorldId(ts) ~= base.id then
				mb.reason = "A viagem para " .. base.name .. " não concluiu"
				return
			end
			pcall(function()
				require(ReplicatedStorage.Shared.Services.UnitsService):Regroup()
			end)
		end
		if not mb.running then
			return
		end
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not root then
			return
		end
		local function instPos(inst)
			if inst:IsA("BasePart") then
				return inst.Position
			elseif inst:IsA("Model") then
				return inst:GetPivot().Position
			end
			return nil
		end
		local best = nil
		for _, sel in ipairs({ "#" .. base.egg }) do
			local okSel, res = pcall(function()
				return workspace:QueryDescendants(sel)
			end)
			if okSel and #res > 0 then
				best = instPos(res[1])
				if best then
					break
				end
			end
		end
		if not best then
			local okParts, parts = pcall(function()
				return workspace:QueryDescendants("BasePart")
			end)
			if okParts then
				local bestScore = 0
				for _, inst in ipairs(parts) do
					local n = string.lower(inst.Name)
					local score = 0
					if n == string.lower(base.egg) then
						score = 100
					elseif string.find(n, string.lower(base.egg), 1, true) then
						score = 90
					elseif string.find(n, "summon", 1, true) then
						score = 50
					elseif string.find(n, "egg", 1, true) then
						score = 40
					end
					if score > bestScore then
						local pos = instPos(inst)
						if pos then
							best, bestScore = pos, score
						end
					end
					if bestScore >= 100 then
						break
					end
				end
			end
		end
		if best then
			root.CFrame = CFrame.new(best + Vector3.new(0, 6, 0))
			mb.reason = "No lugar de girar da " .. base.name
		else
			mb.reason = "Na " .. base.name .. "; ponto de giro não encontrado"
		end
	end)
	mb.travelling = false
	if not ok then
		mb.reason = "Falha ao viajar para a base: " .. tostring(err)
	end
end

local function megaHealthLoop(hgen)
	local mb = megaBrainState()
	local waitFor = 20
	while mb.running and mb.healthGen == hgen do
		task.wait(waitFor)
		waitFor = 60
		if not (mb.running and mb.healthGen == hgen) then
			break
		end
		pcall(function()
			env.CodexMegaKeep()
			if env.CodexRaidFarm and env.CodexRaidFarm.busy or env.CodexJornada and env.CodexJornada.active then
				return
			end
			local ts = require(ReplicatedStorage.Shared.Services.TravelService)
			local base = megaBase()
			if mb.base and mb.base ~= base.id then
				spinState().star = base.egg
			end
			mb.base = base.id
			if currentWorldId(ts) ~= base.id then
				if not mb.travelling then
					task.spawn(travelToMegaBase)
				end
				return
			end
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if not root then
				return
			end
			local okSel, res = pcall(function()
				return workspace:QueryDescendants("#" .. base.egg)
			end)
			if not okSel or #res == 0 then
				return
			end
			local inst = res[1]
			local pos = nil
			if inst:IsA("BasePart") then
				pos = inst.Position
			elseif inst:IsA("Model") then
				pos = inst:GetPivot().Position
			end
			if pos and (root.Position - pos).Magnitude > 20 then
				local target = CFrame.new(pos + Vector3.new(0, 6, 0))
				root.CFrame = target
				pcall(function()
					char:PivotTo(target)
				end)
				mb.reason = "De volta ao lugar de girar da " .. base.name
			end
		end)
	end
end

local function raidFarmState()
	local s = env.CodexRaidFarm
	if not s then
		s = { running = false, raidId = "NarutoRaid", entered = false, reason = nil, prevWorld = nil, prevCFrame = nil }
		env.CodexRaidFarm = s
	end
	if not s.raidId then
		s.raidId = "NarutoRaid"
	end
	return s
end

local function startRaidFarm()
	local s = raidFarmState()
	if s.running then
		return
	end
	s.running, s.entered, s.busy, s.startedAttack, s.reason = true, false, false, false, nil
	s.gen = (s.gen or 0) + 1
	local gen = s.gen
	local function alive()
		return s.running and s.gen == gen
	end
	local function rootPart()
		local char = player.Character
		return char and char:FindFirstChild("HumanoidRootPart"), char
	end
	local function goBack(ts)
		env.CodexRaidBossId = nil
		if s.startedAttack and not (env.CodexMegaBrain and env.CodexMegaBrain.running) then
			stopAttack()
		end
		s.startedAttack, s.entered = false, false
		if env.CodexMegaBrain and env.CodexMegaBrain.running then
			travelToMegaBase()
		else
			if s.prevWorld and currentWorldId(ts) ~= s.prevWorld then
				env.CodexViaja(s.prevWorld)
				for _ = 1, 20 do
					if currentWorldId(ts) == s.prevWorld then
						break
					end
					task.wait(1)
				end
			end
			local root, char = rootPart()
			if root and s.prevCFrame then
				char:PivotTo(s.prevCFrame)
			end
		end
		s.busy = false
	end
	task.spawn(function()
		local svc = require(ReplicatedStorage.Shared.Services.RaidsService)
		local ts = require(ReplicatedStorage.Shared.Services.TravelService)
		local cfg = require(ReplicatedStorage.Shared.Configs.RaidsConfig)
		local function beacon(arena)
			for _, b in ipairs(CollectionService:GetTagged(cfg.Tags.Beacon)) do
				local t = b:IsA("Model") and b:FindFirstChild("TargetRaid")
				if t and t.Value == arena then
					return b
				end
			end
		end
		while alive() do
			local ok, wait = pcall(function()
				local raid, phase, secs = svc:GetRaid(), svc:GetPhase(), svc:GetSecondsLeft()
				if not s.busy and not s.entered and env.CodexMegaConfig and not env.CodexMegaConfig.raidPicked then
					s.raidId = env.CodexBestRaid()
				end
				local name = raid and raid.DisplayName or "raid"
				if svc:IsInRaid() then
					if not s.entered then
						s.runs = (s.runs or 0) + 1
					end
					s.entered, s.busy = true, true
					env.CodexRaidBossId = svc:GetBossId()
					if not attackState().running then
						startAttack()
						s.startedAttack = true
					end
					s.reason = (phase == "Running" and "Solando a " or "Dentro, esperando começar: ") .. name
					return 1.5
				elseif s.entered then
					s.reason = "Raid terminou, voltando"
					goBack(ts)
					s.reason = "Voltou da raid"
					return 5
				elseif raid and env.CodexJornada and env.CodexJornada.active and env.CodexJornada.raidOk and not env.CodexJornada.raidOk(raid) then
					if s.busy then
						goBack(ts)
					end
					s.reason = "Ainda fraco para a " .. name .. ". Guardando o ticket"
					return 10
				elseif not raid or raid.Arena ~= s.raidId and not (env.CodexJornada and env.CodexJornada.raidAny and env.CodexJornada.raidAny(raid)) then
					if s.busy then
						goBack(ts)
					end
					s.reason = raid and ("Agora é a " .. name .. ". Esperando a escolhida") or "Esperando a próxima raid"
					return 5
				elseif phase == "Open" then
					if svc:HasPaid() then
						s.busy = true
						s.reason = "Entrada garantida, começa em " .. math.ceil(secs) .. "s"
						return 1.5
					elseif not svc:HasTicket() then
						s.reason = "Sem ticket de raid"
						return 15
					elseif secs > 70 then
						s.reason = "Aberta. Entra quando faltar 1 minuto"
						return math.clamp(secs - 68, 1, 10)
					end
					if not s.busy then
						local root = rootPart()
						s.prevCFrame = root and root.CFrame
						s.prevWorld = currentWorldId(ts)
						s.busy = true
					end
					if raid.World and currentWorldId(ts) ~= raid.World then
						s.reason = "Viajando para a ilha da raid"
						local went, message = env.CodexViaja(raid.World)
						local r = { Ok = went, Message = message }
						if type(r) == "table" and r.Ok == false then
							s.reason = "Não deu para viajar: " .. tostring(r.Message)
							goBack(ts)
							return 20
						end
						for _ = 1, 15 do
							if currentWorldId(ts) == raid.World then
								break
							end
							task.wait(1)
						end
					end
					s.reason = "Indo para o portal"
					local b, root, char = beacon(raid.Arena), rootPart()
					if not b or not root then
						return 2
					end
					svc:SetBeaconPaused(true)
					char:PivotTo((b.PrimaryPart and b.PrimaryPart.CFrame or b:GetPivot()) + Vector3.new(0, 2, 0))
					task.wait(1.2)
					s.reason = "Entrando na raid"
					local r = svc:Enter()
					svc:SetBeaconPaused(false)
					if type(r) == "table" and r.Ok == false then
						s.reason = "Entrada recusada: " .. tostring(r.Message or "tentando de novo")
						return 3
					end
					return 2
				end
				if s.busy then
					goBack(ts)
				end
				s.reason = phase == "Running" and (name .. " já começou. Fica para a próxima") or "Esperando a raid abrir"
				return 4
			end)
			if not ok then
				s.reason = "Falha na raid: " .. tostring(wait)
			end
			task.wait(ok and wait or 8)
		end
		while s.gen == gen and s.busy and svc:IsInRaid() do
			task.wait(1.5)
		end
		if s.gen == gen and s.busy then
			pcall(goBack, ts)
			if s.gen == gen then
				s.busy = false
			end
		end
	end)
end

local function stopRaidFarm()
	local s = env.CodexRaidFarm
	if s then
		s.running = false
		s.entered = false
		if s.startedAttack and not (env.CodexMegaBrain and env.CodexMegaBrain.running) then
			stopAttack()
		end
		s.startedAttack = false
	end
	env.CodexRaidBossId = nil
end

local function craftState()
	env.CodexCraft = env.CodexCraft or { running = false, made = 0 }
	return env.CodexCraft
end
local function craftPlan()
	local Rules = require(ReplicatedStorage.Shared.Modules.CraftRules)
	local UnitsInfo = require(ReplicatedStorage.Shared.Information.Units)
	local items = require(ReplicatedStorage.Packages.DataService).client:get({ "Items" }) or {}
	local unitsAll, eq = getInventoryUnits()
	local team, inTeam = dreamTeam(unitsAll)
	local weakest = team[#team]
	local need, best = Rules.GetAmounts(false), nil
	for _, model in ipairs(CollectionService:GetTagged("Crafter")) do
		local id = model:GetAttribute("TargetUnit")
		local recipe = id and Rules.GetRecipe(id)
		if recipe and model:IsDescendantOf(workspace) then
			local base = baseAttack({ Name = id })
			if not best or base > best.base then
				best = { id = id, name = UnitsInfo[id].DisplayName or id, rarity = UnitsInfo[id].Rarity, base = base, model = model, unit = recipe.Unit, unitName = UnitsInfo[recipe.Unit].DisplayName or recipe.Unit, item = recipe.Item }
			end
		end
	end
	if not best then
		return nil
	end
	best.items, best.needItems, best.needUnits = items[best.item] or 0, need.Items, need.Units
	best.teamBase, best.teamName = weakest and weakest.base or 0, weakest and (weakest.def.DisplayName or weakest.u.Name)
	best.gain = best.base > best.teamBase
	best.spares = {}
	for uid, u in pairs(unitsAll) do
		if type(u) == "table" and u.Name == best.unit and not eq[uid] and not inTeam[uid] and u.Shiny ~= true and type(u.Passive) ~= "string" and (u.Level or 1) <= (u.BaseLevel or 1) and (u.FusedXP or 0) == 0 then
			best.spares[#best.spares + 1] = uid
		end
	end
	table.sort(best.spares)
	return best
end
local function setLocks(uids, on)
	local svc = require(ReplicatedStorage.Shared.Services.UnitsService)
	for _, uid in ipairs(uids) do
		pcall(svc.SetLocked, svc, uid, on)
		task.wait(0.2)
	end
end
local function armMaterials(plan, picked)
	local Rules = require(ReplicatedStorage.Shared.Modules.CraftRules)
	local want, others = {}, {}
	for _, uid in ipairs(picked) do
		want[uid] = true
	end
	local unitsAll = getInventoryUnits()
	for uid, u in pairs(unitsAll) do
		if type(u) == "table" and u.Name == plan.unit and not want[uid] and u.Locked ~= true then
			others[#others + 1] = uid
		end
	end
	setLocks(others, true)
	setLocks(picked, false)
	task.wait(0.8)
	local now, eq = getInventoryUnits()
	local chosen = Rules.PickUnits(now, eq, plan.unit, false, plan.needUnits)
	if not chosen or #chosen ~= #picked or Rules.CountUnits(now, plan.unit, false) ~= #picked then
		return false
	end
	for _, uid in ipairs(chosen) do
		if not want[uid] then
			return false
		end
	end
	return true
end
env.CodexCraftTest = function()
	local plan = craftPlan()
	if #plan.spares < plan.needUnits then
		return "sem cópias"
	end
	local picked = { table.unpack(plan.spares, 1, plan.needUnits) }
	env.CodexHold = true
	task.wait(1.5)
	local ok = armMaterials(plan, picked)
	setLocks(picked, true)
	env.CodexHold = false
	return ok and "bate" or "não bate"
end
local function craftOnce()
	local s = craftState()
	if raidFarmState().busy then
		s.reason = "Espera a raid acabar"
		return 10
	end
	local plan = craftPlan()
	if not plan then
		s.reason = "Nenhuma máquina de fabricação nesta ilha"
		return 30
	end
	s.plan = { id = plan.id, name = plan.name, rarity = plan.rarity, base = plan.base, unit = plan.unit, unitName = plan.unitName, item = plan.item, items = plan.items, needItems = plan.needItems, units = #plan.spares, needUnits = plan.needUnits, teamBase = plan.teamBase, teamName = plan.teamName, gain = plan.gain }
	if not plan.gain then
		s.reason = "O time já tem base igual ou maior que " .. plan.name
		return 30
	end
	if plan.items < plan.needItems or #plan.spares < plan.needUnits then
		s.reason = nil
		return 8
	end
	local picked = { table.unpack(plan.spares, 1, plan.needUnits) }
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return 5
	end
	env.CodexHold = true
	local ok, err = pcall(function()
		s.reason = "Separando " .. plan.needUnits .. " " .. plan.unitName
		task.wait(1.5)
		assert(armMaterials(plan, picked), "o jogo gastaria outro personagem, então não fabriquei")
		s.reason = "Fabricando " .. plan.name
		local back = root.CFrame
		char:PivotTo(CFrame.new(plan.model:GetPivot().Position + Vector3.new(0, 4, 9)))
		task.wait(1.2)
		local result = require(ReplicatedStorage.Shared.Services.CraftingService):Craft(plan.id, false)
		task.wait(1)
		char:PivotTo(back)
		assert(result and result.Ok, "o jogo recusou (" .. tostring(result and result.Refusal or "sem motivo") .. ")")
		if type(result.Uid) == "string" and result.Uid ~= "" then
			setLocks({ result.Uid }, true)
		end
		s.made = s.made + 1
		s.last = { id = plan.id, name = plan.name, t = os.time() }
		env.CodexNews = env.CodexNews or {}
		table.insert(env.CodexNews, { type = "craft", data = { id = plan.id, name = plan.name, rarity = plan.rarity, base = plan.base, uid = result.Uid } })
		s.reason = plan.name .. " fabricado"
	end)
	if not ok then
		local left = getInventoryUnits()
		local again = {}
		for _, uid in ipairs(picked) do
			if left[uid] then
				again[#again + 1] = uid
			end
		end
		setLocks(again, true)
		s.reason = "Não fabricou: " .. tostring(err):gsub("^.-:%d+: ", "")
	end
	env.CodexHold = false
	return ok and 10 or 60
end
local startCraft, stopCraft = looper(craftState, craftOnce, "na fabricação")

local MEGA_FILE = "faro-mega-" .. player.Name .. ".json"
local MEGA_PARTS = {
	attack = { function() attackState().range = env.CodexMegaConfig.range or 40 startAttack() end, stopAttack },
	spin = { function()
		local sp = spinState()
		local egg = megaBase().egg
		sp.star, selectedStarKey, env.CodexCombatSelectedStar = egg, egg, egg
		startSpin()
	end, stopSpin },
	fusion = { startMegaFusion, stopMegaFusion },
	autoEquip = { startAutoEquipBest, stopAutoEquipBest },
	dailyTicket = { startDailyTicket, stopDailyTicket },
	dailySpin = { startDailySpin, stopDailySpin },
	achievements = { startAchievements, stopAchievements },
	raid = { startRaidFarm, stopRaidFarm },
	craft = { startCraft, stopCraft },
}
env.CodexHold = false
if type(env.CodexMegaConfig) ~= "table" then
	local cfg = {}
	pcall(function()
		local file = isfile(MEGA_FILE) and MEGA_FILE or isfile("faro-mega.json") and "faro-mega.json"
		if file then
			cfg = game:GetService("HttpService"):JSONDecode(readfile(file))
		end
	end)
	env.CodexMegaConfig = type(cfg) == "table" and cfg or {}
	if next(env.CodexMegaConfig) and not env.CodexMegaConfig.at then
		env.CodexMegaConfig.at = 1
	end
end
for k in pairs(MEGA_PARTS) do
	if env.CodexMegaConfig[k] == nil then
		env.CodexMegaConfig[k] = true
	end
end
raidFarmState().raidId = env.CodexMegaConfig.raidPicked and env.CodexMegaConfig.raidId or env.CodexBestRaid()
local CLOUD = { "attack", "spin", "fusion", "autoEquip", "dailyTicket", "dailySpin", "achievements", "raid", "craft", "click", "coins", "journey", "boosts", "quests", "trial", "light", "ligado", "fusionMode", "raidId", "raidPicked", "range" }
local function cloudConfig()
	local out, sig = {}, {}
	for _, k in ipairs(CLOUD) do
		out[k] = env.CodexMegaConfig[k]
		sig[#sig + 1] = k .. "=" .. tostring(out[k])
	end
	return out, table.concat(sig, ";")
end
env.CodexCloudConfig = cloudConfig
local cloudSig
env.CodexMegaKeep = function()
	if not megaBrainState().running then
		return
	end
	local st = { attack = attackState, spin = spinState, fusion = megaFusionState, autoEquip = equipBestState, dailyTicket = dailyTicketState, dailySpin = dailySpinState, achievements = achievementsState, raid = raidFarmState, craft = craftState }
	for k, f in pairs(st) do
		if env.CodexMegaConfig[k] and not f().running then
			MEGA_PARTS[k][1]()
		end
	end
end
local function saveMegaConfig()
	env.CodexMegaConfig.raidId = raidFarmState().raidId
	local _, sig = cloudConfig()
	if sig ~= cloudSig then
		if cloudSig then
			env.CodexMegaConfig.at = math.floor(workspace:GetServerTimeNow() * 1000)
		end
		cloudSig = sig
	end
	pcall(function()
		writefile(MEGA_FILE, game:GetService("HttpService"):JSONEncode(env.CodexMegaConfig))
	end)
end
env.CodexSaveMega = saveMegaConfig
saveMegaConfig()
env.CodexCloudReset = function()
	cloudSig = nil
end
local function clearToggles()
	for _, handle in ipairs({ attackToggle, spinToggle, equipBestToggle, fusionToggle, raidToggle, dailyTicketToggle }) do
		pcall(function()
			handle:Set(false, true)
		end)
	end
end

local function startMegaBrain()
	local mb = megaBrainState()
	local reload = mb.running and not raidFarmState().busy
	mb.running, mb.reason = true, nil
	mb.healthGen = (mb.healthGen or 0) + 1
	local hgen = mb.healthGen
	stopFusion()
	for k, part in pairs(MEGA_PARTS) do
		if reload or not env.CodexMegaConfig[k] then
			part[2]()
		end
	end
	for k, part in pairs(MEGA_PARTS) do
		if env.CodexMegaConfig[k] then
			part[1]()
		end
	end
	if not raidFarmState().busy then
		task.spawn(travelToMegaBase)
	end
	task.spawn(function()
		megaHealthLoop(hgen)
	end)
	clearToggles()
end

local function rememberMega(on)
	env.CodexMegaConfig.ligado = on
	saveMegaConfig()
end

local function stopMegaBrain()
	local mb = env.CodexMegaBrain
	if mb then
		mb.running = false
	end
	clearToggles()
	stopFusion()
	for _, part in pairs(MEGA_PARTS) do
		part[2]()
	end
end

local starOptions, starLabelByKey, starKeyByLabel = {}, {}, {}
local starsOk, starsData = pcall(function()
	return require(ReplicatedStorage.Shared.Information.SummonStars)
end)
if starsOk and type(starsData) == "table" then
	local keys = {}
	for k in pairs(starsData) do
		keys[#keys + 1] = k
	end
	table.sort(keys, function(a, b)
		return (starsData[a].Price or 0) < (starsData[b].Price or 0)
	end)
	for _, key in ipairs(keys) do
		local star = starsData[key]
		local label = string.format("%s (%s) · %s ienes", star.DisplayName or key, key, tostring(star.Price or "?"))
		starOptions[#starOptions + 1] = label
		starLabelByKey[key] = label
		starKeyByLabel[label] = key
	end
end
if #starOptions == 0 then
	local label = "Estrela Z (GokuEgg) · 80 ienes"
	starOptions = { label }
	starLabelByKey.GokuEgg = label
	starKeyByLabel[label] = "GokuEgg"
end
local defaultStarLabel = starLabelByKey[selectedStarKey] or starLabelByKey.GokuEgg or starOptions[1]

local window = Rayfield:CreateWindow({
	name = "Faro",
	subtitle = "Lendas de Anime",
})

local creationErrors = {}
local function safe(name, fn)
	local ok, result = pcall(fn)
	if not ok then
		creationErrors[#creationErrors + 1] = name .. ": " .. tostring(result)
		return nil
	end
	return result
end

local megaTab = safe("Aba Mega Brain", function()
	return window:CreateTab({ name = "Mega Brain" })
end)

if megaTab then
	megaToggle = safe("Mega Brain", function()
		return megaTab:CreateToggle({
			name = "Mega Brain",
			description = "Joga sozinho. Conta nova vai da primeira à última ilha; conta pronta gira, funde e faz raid. A fusão gasta só Legendary para baixo, fora do time e sem cadeado.",
			flag = "CodexMegaBrain",
			forgetState = true,
			value = (megaBrainState().running == true),
			callback = function(value)
				logEvent("megaBrain", value)
				rememberMega(value == true)
				if value then
					startMegaBrain()
				else
					stopMegaBrain()
				end
			end,
		})
	end)
end

if megaTab then
	fusionModeDropdown = safe("Modo da fusão", function()
		return megaTab:CreateDropdown({
			name = "Modo da fusão",
			description = "Split: reparte entre o time, sempre no de menor level. Focus: tudo no de maior dano base até o level máximo, depois o próximo.",
			flag = "CodexFusionMode",
			forgetState = true,
			options = { FUSION_LABEL.split, FUSION_LABEL.focus },
			value = FUSION_LABEL[fusionMode()],
			multiSelect = false,
			callback = function(selected)
				if type(selected) == "table" then
					selected = selected[1]
				end
				for mode, label in pairs(FUSION_LABEL) do
					if label == selected then
						logEvent("fusionMode", mode)
						setFusionMode(mode)
					end
				end
			end,
		})
	end)
	env.CodexJourneyText = safe("Agora", function()
		return megaTab:CreateText({ name = "Agora", text = "Começando..." })
	end)
	env.CodexPartToggles = {}
	for _, o in ipairs({
		{ "journey", "Jornada", "Leva a conta da primeira à última ilha, girando só quando compensa." },
		{ "click", "Clique automático", "8 cliques por segundo no alvo do time. Quase dobra o dano." },
		{ "coins", "Moedas na hora", "Recolhe os ienes do chão sem andar até eles." },
		{ "boosts", "Poções", "Usa as de iene e de dano na reta final da espera mais longa." },
		{ "quests", "Missões e montarias", "Na última ilha, faz as missões de cada ilha quando o dano já dá conta." },
		{ "trial", "Time Trial", "Entra quando o dano alcança a próxima recompensa (sala 25: +1 estrela por giro)." },
	}) do
		env.CodexPartToggles[o[1]] = safe(o[2], function()
			return megaTab:CreateToggle({
				name = o[2],
				description = o[3],
				flag = "FaroPart" .. o[1],
				forgetState = true,
				value = env.CodexMegaConfig[o[1]] ~= false,
				callback = function(value)
					env.CodexMegaConfig[o[1]] = value == true
					env.CodexSaveMega()
				end,
			})
		end)
	end
end

local tab = safe("Aba Combate", function()
	return window:CreateTab({ name = "Combate" })
end)
if not tab then
	error("Central de Combate: não foi possível criar a aba — " .. table.concat(creationErrors, " | "))
end

attackToggle = safe("Ataque automático", function()
	return tab:CreateToggle({
		name = "Ataque automático",
		description = "Ataca o inimigo mais próximo dentro do alcance.",
		flag = "CodexAttack",
		forgetState = true,
		value = (attackState().running == true and not megaBrainState().running),
		callback = function(value)
			logEvent("attack", value)
			if value then
				startAttack()
			else
				stopAttack()
			end
		end,
	})
end)

local rangeSlider = safe("Alcance", function()
	return tab:CreateSlider({
		name = "Alcance",
		description = "Distância máxima do alvo, em passos.",
		flag = "CodexRange",
		forgetState = true,
		range = { 5, 100 },
		increment = 1,
		value = math.clamp(math.floor(attackState().range or 50), 5, 100),
		suffix = " passos",
		callback = function(value)
			logEvent("range", value)
			attackState().range = value
		end,
	})
end)

local starDropdown = safe("Estrela", function()
	return tab:CreateDropdown({
		name = "Estrela",
		description = "Qual estrela girar no giro automático.",
		flag = "CodexStar",
		forgetState = true,
		options = starOptions,
		value = defaultStarLabel,
		multiSelect = false,
		placeholder = "Escolher estrela",
		callback = function(selected)
			logEvent("star", selected)
			if type(selected) == "table" then
				selected = selected[1]
			end
			local key = starKeyByLabel[selected] or selectedStarKey
			selectedStarKey = key
			env.CodexCombatSelectedStar = key
			spinState().star = key
			if spinToggle then
				pcall(function()
					spinToggle:SetDescription("Girar: " .. tostring(selected) .. ". Para se faltar saldo, espaço ou se o servidor recusar.")
				end)
			end
		end,
	})
end)

spinToggle = safe("Giro automático", function()
	return tab:CreateToggle({
		name = "Giro automático",
		description = "Girar: " .. defaultStarLabel .. ". Para se faltar saldo, espaço ou se o servidor recusar.",
		flag = "CodexSpin",
		forgetState = true,
		value = (spinState().running == true and not megaBrainState().running),
		callback = function(value)
			logEvent("spin", value)
			if value then
				startSpin()
			else
				stopSpin()
			end
		end,
	})
end)

local fusionDropdown
local fusionIntervalSlider
local fusionRefreshButton
local fusionLabels, fusionKeyByLabel = {}, {}

local function buildFusionOptions()
	local UnitsInfo = {}
	pcall(function()
		UnitsInfo = require(ReplicatedStorage.Shared.Information.Units)
	end)
	if type(UnitsInfo) ~= "table" then
		UnitsInfo = {}
	end
	local unitsAll = getInventoryUnits()
	local entries = {}
	for uid, u in pairs(unitsAll) do
		if type(u) == "table" then
			entries[#entries + 1] = { uid = uid, u = u }
		end
	end
	table.sort(entries, function(a, b)
		local la, lb = a.u.Level or 0, b.u.Level or 0
		if la ~= lb then
			return la > lb
		end
		return (a.u.Name or "") < (b.u.Name or "")
	end)
	local labels, byLabel = {}, {}
	for _, e in ipairs(entries) do
		local u = e.u
		local def = UnitsInfo[u.Name]
		local display = nil
		if type(u.CustomName) == "string" and u.CustomName ~= "" then
			display = u.CustomName
		elseif def and def.DisplayName then
			display = def.DisplayName
		else
			display = u.Name or e.uid
		end
		local label = string.format(
			"%s · Lv %s%s [%s]",
			display,
			tostring(u.Level or "?"),
			u.Shiny and " ✨" or "",
			string.sub(e.uid, 1, 8)
		)
		labels[#labels + 1] = label
		byLabel[label] = e.uid
	end
	if #labels == 0 then
		labels = { "Nenhum personagem no inventário" }
	end
	return labels, byLabel
end

local function refreshFusionOptions()
	fusionLabels, fusionKeyByLabel = buildFusionOptions()
	if fusionDropdown then
		pcall(function()
			fusionDropdown:Refresh(fusionLabels)
		end)
		local cur = fusionDropdown.value and fusionDropdown.value[1]
		if not fusionKeyByLabel[cur] and fusionLabels[1] then
			pcall(function()
				fusionDropdown:Set(fusionLabels[1])
			end)
		end
	end
end

local fusionTab = safe("Aba Fusão", function()
	return window:CreateTab({ name = "Fusão" })
end)

if fusionTab then
	fusionLabels, fusionKeyByLabel = buildFusionOptions()
	local defaultFusionLabel = nil
	for label, uid in pairs(fusionKeyByLabel) do
		if uid == fusionState().targetUid then
			defaultFusionLabel = label
			break
		end
	end
	defaultFusionLabel = defaultFusionLabel or fusionLabels[1]
	if not fusionState().targetUid and defaultFusionLabel then
		fusionState().targetUid = fusionKeyByLabel[defaultFusionLabel]
		env.CodexCombatFusionTarget = fusionState().targetUid
	end

	fusionDropdown = safe("Personagem (fusão)", function()
		return fusionTab:CreateDropdown({
			name = "Personagem",
			description = "Personagem que recebe a fusão. Equipados e trancados ficam de fora.",
			flag = "CodexFusionTarget",
			forgetState = true,
			options = fusionLabels,
			value = defaultFusionLabel,
			multiSelect = false,
			placeholder = "Escolher personagem",
			callback = function(selected)
				logEvent("fusionTarget", selected)
				if type(selected) == "table" then
					selected = selected[1]
				end
				local uid = fusionKeyByLabel[selected]
				if uid then
					fusionState().targetUid = uid
					env.CodexCombatFusionTarget = uid
				end
			end,
		})
	end)

	fusionIntervalSlider = safe("Intervalo da fusão", function()
		return fusionTab:CreateSlider({
			name = "Intervalo",
			description = "Segundos entre cada fusão em lote.",
			flag = "CodexFusionInterval",
			forgetState = true,
			range = { 1, 60 },
			increment = 1,
			value = math.clamp(math.floor(fusionState().interval or 5), 1, 60),
			suffix = "s",
			callback = function(value)
				logEvent("fusionInterval", value)
				fusionState().interval = value
			end,
		})
	end)

	fusionToggle = safe("Fusão automática", function()
		return fusionTab:CreateToggle({
			name = "Fusão automática",
			description = "Funde todos os outros personagens no escolhido, a cada intervalo. Equipados e trancados ficam de fora.",
			flag = "CodexFusion",
			forgetState = true,
			value = (fusionState().running == true and not megaBrainState().running),
			callback = function(value)
				logEvent("fusion", value)
				if value then
					startFusion()
				else
					stopFusion()
				end
			end,
		})
	end)

	fusionRefreshButton = safe("Atualizar inventário (fusão)", function()
		return fusionTab:CreateButton({
			name = "Atualizar inventário",
			callback = function()
				logEvent("fusionRefresh", "click")
				refreshFusionOptions()
			end,
		})
	end)
end

local utilTab = safe("Aba Utilidades", function()
	return window:CreateTab({ name = "Utilidades" })
end)

local equipBestButton
if utilTab then
	equipBestToggle = safe("Auto-equipar best", function()
		return utilTab:CreateToggle({
			name = "Auto-equipar best",
			description = "Equipa o melhor time do inventário ao ligar, e de novo quando o inventário muda (personagem novo, nível ou fusão).",
			flag = "CodexAutoEquipBest",
			forgetState = true,
			value = (equipBestState().running == true and not megaBrainState().running),
			callback = function(value)
				logEvent("autoEquipBest", value)
				if value then
					startAutoEquipBest()
				else
					stopAutoEquipBest()
				end
			end,
		})
	end)

	equipBestButton = safe("Equipar best agora", function()
		return utilTab:CreateButton({
			name = "Equipar best agora",
			callback = function()
				logEvent("equipBestNow", "click")
				task.spawn(function()
					local ok, err = pcall(function()
						callEquipBest(true)
					end)
					local s = equipBestState()
					if not ok then
						s.reason = "Falha ao equipar best: " .. tostring(err)
					end
				end)
			end,
		})
	end)

	dailyTicketToggle = safe("Ticket diário automático", function()
		return utilTab:CreateToggle({
			name = "Ticket diário automático",
			description = "Reivindica o Raid Ticket diário assim que o jogo libera (1 por dia). No Mega Brain já vem ligado por padrão.",
			flag = "CodexDailyTicket",
			forgetState = true,
			value = (dailyTicketState().running == true and not megaBrainState().running),
			callback = function(value)
				logEvent("dailyTicket", value)
				if value then
					startDailyTicket()
				elseif not megaBrainState().running then
					stopDailyTicket()
				end
			end,
		})
	end)

	dailyTicketButton = safe("Reivindicar ticket agora", function()
		return utilTab:CreateButton({
			name = "Reivindicar ticket agora",
			callback = function()
				logEvent("dailyTicketNow", "click")
				task.spawn(function()
					local ok, err = pcall(function()
						claimDailyTicketOnce(true)
					end)
					local s = dailyTicketState()
					if not ok then
						s.reason = "Falha ao reivindicar ticket: " .. tostring(err)
					end
				end)
			end,
		})
	end)
end

local raidLabels, raidIdByLabel, raidLabelById = {}, {}, {}
pcall(function()
	local Worlds = require(ReplicatedStorage.Shared.Information.Worlds)
	local Raids = require(ReplicatedStorage.Shared.Information.Raids)
	for _, w in ipairs(Worlds) do
		if type(w) == "table" and w.Hidden and Raids[w.Id] then
			local label = tostring(w.DisplayName or w.Id) .. " (" .. tostring(w.Id) .. ")"
			raidLabels[#raidLabels + 1] = label
			raidIdByLabel[label] = w.Id
			raidLabelById[w.Id] = label
		end
	end
end)
if #raidLabels == 0 then
	raidLabels = { "Super Island Raid (DBZRaid)", "Ninja Village Raid (NarutoRaid)", "Fruits Island Raid (OnePieceRaid)", "Hero City Raid (MHARaid)", "Walled City Raid (AOTRaid)" }
	for _, label in ipairs(raidLabels) do
		raidIdByLabel[label] = string.match(label, "%(([%w]+)%)")
		raidLabelById[raidIdByLabel[label]] = label
	end
end
local defaultRaidLabel = raidLabelById[raidFarmState().raidId] or raidLabelById["NarutoRaid"] or raidLabels[1]

local raidTab = safe("Aba Raid", function()
	return window:CreateTab({ name = "Raid" })
end)

local raidDropdown
if raidTab then
	raidDropdown = safe("Raid escolhida", function()
		return raidTab:CreateDropdown({
			name = "Raid",
			description = "Qual raid farmar. Teste fora do Mega Brain primeiro.",
			flag = "CodexRaidChoice",
			forgetState = true,
			options = raidLabels,
			value = defaultRaidLabel,
			multiSelect = false,
			placeholder = "Escolher raid",
			callback = function(selected)
				logEvent("raidChoice", selected)
				if type(selected) == "table" then
					selected = selected[1]
				end
				local raidId = raidIdByLabel[selected]
				if raidId then
					raidFarmState().raidId = raidId
					env.CodexRaidChoice = raidId
					env.CodexMegaConfig.raidPicked = true
					env.CodexSaveMega()
				end
			end,
		})
	end)

	raidToggle = safe("Farm raid", function()
		return raidTab:CreateToggle({
			name = "Farm raid",
			description = "Faltando 1 minuto para começar, vai ao beacon da raid escolhida, entra, sola e volta para o mundo e a posição anterior. Testar com o Mega Brain desligado.",
			flag = "CodexRaidFarm",
			forgetState = true,
			value = (raidFarmState().running == true),
			callback = function(value)
				logEvent("raidFarm", value)
				if value then
					startRaidFarm()
				else
					stopRaidFarm()
				end
			end,
		})
	end)
end

env.CodexCombatWindow = window
env.CodexCombatControls = {
	megaTab = megaTab,
	megaToggle = megaToggle,
	attackToggle = attackToggle,
	rangeSlider = rangeSlider,
	starDropdown = starDropdown,
	spinToggle = spinToggle,
	fusionTab = fusionTab,
	fusionDropdown = fusionDropdown,
	fusionIntervalSlider = fusionIntervalSlider,
	fusionToggle = fusionToggle,
	fusionRefreshButton = fusionRefreshButton,
	utilTab = utilTab,
	equipBestToggle = equipBestToggle,
	equipBestButton = equipBestButton,
	fusionModeDropdown = fusionModeDropdown,
	dailyTicketToggle = dailyTicketToggle,
	dailyTicketButton = dailyTicketButton,
	raidTab = raidTab,
	raidDropdown = raidDropdown,
	raidToggle = raidToggle,
}
env.CodexCombatErrors = creationErrors
env.CodexCombatReady = true

;(function()
	local S, I, M, C = ReplicatedStorage.Shared.Services, ReplicatedStorage.Shared.Information, ReplicatedStorage.Shared.Modules, ReplicatedStorage.Shared.Configs
	local data = require(ReplicatedStorage.Packages.DataService).client
	local svcUnits, svcCombat, svcEnemies = require(S.UnitsService), require(S.CombatService), require(S.EnemiesService)
	local svcSummon, svcTravel, svcSettings = require(S.SummonService), require(S.TravelService), require(S.SettingsService)
	local Units, Enemies, Stars = require(I.Units), require(I.Enemies), require(I.SummonStars)
	local UnitStats, Bonuses, Odds, StarPrice = require(M.UnitStats), require(M.PlayerBonuses), require(M.SummonOdds), require(M.StarPrice)
	local WorldTravel = require(M.WorldTravel)
	local SummonCfg, Drops, UidAttr = require(C.SummonConfig), require(C.EnemiesConfig).Drops, require(C.UnitsConfig).World.Attributes.Uid

	local J = env.CodexJornada
	if type(J) ~= "table" then
		J = { spins = 0, clicks = 0, coins = 0, log = {} }
		env.CodexJornada = J
	end
	J.gen, J.active, J.error = (J.gen or 0) + 1, false, nil
	local gen = J.gen
	local function alive()
		return J.gen == gen
	end
	local function note(text)
		if J.last ~= text then
			J.last = text
			table.insert(J.log, { t = os.time(), text = text })
			if #J.log > 80 then
				table.remove(J.log, 1)
			end
		end
	end
	J.note = note

	local ROUTE = {}
	for _, w in ipairs(WorldTravel.GetWorlds()) do
		if not w.Lobby then
			ROUTE[#ROUTE + 1] = { id = w.Id, name = w.DisplayName, price = WorldTravel.GetPrice(w.Id) }
		end
	end
	for key, star in pairs(Stars) do
		local first = Units[star.Units[1]]
		local world = first and first.Category or "DBZ"
		for _, r in ipairs(ROUTE) do
			if r.id == world then
				r.star = key
			end
		end
	end
	J.route = ROUTE

	local function root()
		local char = player.Character
		return char and char:FindFirstChild("HumanoidRootPart"), char
	end
	J.moves = {}
	local function place(pos, why)
		local r, char = root()
		if r then
			table.insert(J.moves, string.format("%.1f %s %d,%d,%d", os.clock(), why or "?", pos.X, pos.Y, pos.Z))
			if #J.moves > 30 then
				table.remove(J.moves, 1)
			end
			char:PivotTo(CFrame.new(pos) * r.CFrame.Rotation)
			r.AssemblyLinearVelocity = Vector3.zero
		end
		return r ~= nil
	end
	local function posOf(o)
		return o:IsA("Model") and o:GetPivot().Position or o:IsA("BasePart") and o.Position or nil
	end
	local function raidBusy()
		local r = env.CodexRaidFarm
		return r ~= nil and r.busy == true
	end
	local function megaOn()
		return env.CodexMegaBrain ~= nil and env.CodexMegaBrain.running == true
	end
	local function part(name)
		return env.CodexMegaConfig[name] ~= false
	end

	task.spawn(function()
		local due = os.clock()
		while alive() do
			local on = part("click") and (megaOn() or env.CodexAutoAttack and env.CodexAutoAttack.running)
			if on then
				local ok, fighting = pcall(function()
					return svcCombat:IsAnyFighting()
				end)
				if ok and fighting then
					pcall(function()
						svcCombat.Network:fire("Click")
					end)
					J.clicks = J.clicks + 1
				end
			end
			due = math.max(due + 0.125, os.clock())
			repeat
				task.wait()
			until os.clock() >= due or not alive()
		end
	end)

	local claims, far = J.claims or {}, {}
	J.claims = claims
	local dropOriginal = env.CodexDropOriginal or svcEnemies.DropYen
	env.CodexDropOriginal = dropOriginal
	local function reach()
		if svcSettings:IsActive("MagnetPass") then
			return Drops.MagnetPassClaimDistance - 20
		elseif svcSettings:IsActive("FreeMagnet") then
			return Drops.FreeMagnetClaimDistance - 10
		end
		return Drops.MaxClaimDistance - 6
	end
	svcEnemies.DropYen = function(self, pos, list)
		if not (part("coins") and (megaOn() or env.CodexAutoAttack and env.CodexAutoAttack.running)) or typeof(pos) ~= "Vector3" or type(list) ~= "table" then
			return dropOriginal(self, pos, list)
		end
		for _, d in pairs(list) do
			claims[#claims + 1] = { id = d.Id, pos = pos, amount = d.Amount or 0, t = os.clock(), world = svcTravel:GetWorld() }
		end
	end
	task.spawn(function()
		while alive() do
			local r = root()
			if r and #claims > 0 then
				local keep, sent, max = {}, 0, reach()
				for _, c in ipairs(claims) do
					if os.clock() - c.t < 55 and c.world == svcTravel:GetWorld() then
						if sent < 4 and (c.pos - r.Position).Magnitude <= max then
							pcall(function()
								svcEnemies.Network:fire("Pickup", c.id)
							end)
							sent = sent + 1
							J.coins = J.coins + c.amount
						else
							keep[#keep + 1] = c
						end
					end
				end
				claims, far = keep, {}
				J.claims = claims
				for _, c in ipairs(keep) do
					if (c.pos - r.Position).Magnitude > max then
						far[#far + 1] = c
					end
				end
			end
			task.wait(0.2)
		end
	end)

	local function damageMult(all)
		local ok, v = pcall(Bonuses.GetMultiplier, all, "Damage")
		return ok and type(v) == "number" and v or 1
	end
	local function unitDps(attack, mult)
		return 8 * (math.ceil(attack * mult * 0.08) + 1) + attack * mult / 1.5 * 1.3
	end
	local function at(u, level)
		local copy = table.clone(u)
		copy.Level = level
		return UnitStats.GetAttack(copy)
	end
	local function slots()
		return player:GetAttribute("UnitEquipSlots") or 3
	end
	local function team(all, mult)
		local list = {}
		for uid, u in pairs(all.Units or {}) do
			if type(u) == "table" and Units[u.Name] then
				list[#list + 1] = { uid = uid, u = u, attack = UnitStats.GetAttack(u), rarity = Units[u.Name].Rarity }
			end
		end
		table.sort(list, function(a, b)
			if a.attack ~= b.attack then
				return a.attack > b.attack
			end
			return a.uid < b.uid
		end)
		local best, set, total = {}, {}, 0
		for i = 1, math.min(slots(), #list) do
			best[i], set[list[i].uid] = list[i], true
			total = total + unitDps(list[i].attack, mult)
		end
		return best, set, total, list
	end
	local function valueAt(u, level, xp, mult)
		local now = unitDps(at(u, level), mult)
		if level >= UnitStats.GetMaxLevel(u) then
			return now
		end
		local need = UnitStats.GetXpNeeded(u, level)
		return now + (unitDps(at(u, level + 1), mult) - now) * math.clamp(xp / math.max(need, 1), 0, 1)
	end
	local function bestFeed(best, xp, mult)
		local pick, gain = nil, -1
		for _, c in ipairs(best) do
			if not UnitStats.IsMaxLevel(c.u) then
				local level, left = UnitStats.ApplyXp(c.u, xp)
				local g = valueAt(c.u, level, left, mult) - valueAt(c.u, UnitStats.GetLevel(c.u), UnitStats.GetXp(c.u), mult)
				if g > gain then
					pick, gain = c, g
				end
			end
		end
		return pick, math.max(gain, 0)
	end
	local function xpMult()
		return UnitStats.GetPublishedXpMultiplier(player)
	end
	local function spinGain(star, best, mult)
		local weakest = best[#best]
		local sum = 0
		for _, o in ipairs(Odds.Compute(star, (svcSummon:GetLuck() or 0) + (star.BonusLuck or 0))) do
			local u = { Name = o.Id, Level = star.BaseLevel, BaseLevel = star.BaseLevel, XP = 0, FusedXP = 0 }
			local attack, g = UnitStats.GetAttack(u), 0
			if #best < slots() then
				g = unitDps(attack, mult)
			elseif attack > weakest.attack then
				g = unitDps(attack, mult) - unitDps(weakest.attack, mult)
				local _, extra = bestFeed(best, UnitStats.GetFuseXp(weakest.u, xpMult()), mult)
				g = g + extra
			else
				local _, extra = bestFeed(best, UnitStats.GetFuseXp(u, xpMult()), mult)
				g = extra
			end
			sum = sum + g * o.Chance
		end
		return sum
	end

	local function spawners(worldId)
		local worlds = workspace:FindFirstChild("Worlds")
		local here, list = worlds and worlds:FindFirstChild(worldId), {}
		for _, s in ipairs(CollectionService:GetTagged("EnemySpawner")) do
			local def = Enemies[s.Name]
			if def and (def.Value or 0) > 0 and (not here or s:IsDescendantOf(here)) then
				local p = posOf(s)
				if p then
					list[#list + 1] = { pos = p, hp = def.Health, value = def.Value, boss = def.Boss == true }
				end
			end
		end
		return list
	end
	local function discount(seconds)
		if J.want and not J.final then
			return 1 / (1 + seconds / 40)
		end
		local span = math.max(J.final and 600 or J.eta or 240, 60) * 0.5
		return seconds < span and 1 or span / seconds
	end
	local YenSteps = {}
	for _, a in ipairs(require(I.Achievements)) do
		if a.Stat == "EnemiesDefeated" and a.Reward.Type == "Yen" then
			for _, t in ipairs(a.Tiers) do
				YenSteps[#YenSteps + 1] = { goal = t.Goal, gain = a.Reward.Amount }
			end
		end
	end
	local function killBonus()
		if J.bonusAt and os.clock() - J.bonusAt < 3 then
			return J.bonus
		end
		J.bonusAt, J.bonus = os.clock(), 0
		local all = data:get({})
		local kills, ahead = (all.Stats or {}).EnemiesDefeated or 0, 0
		for i, route in ipairs(ROUTE) do
			if i > (J.index or 1) then
				ahead = ahead + (route.price or 0)
			end
		end
		ahead = ahead + 1800 * (J.rate or 0)
		for _, s in ipairs(YenSteps) do
			if kills < s.goal then
				J.killsLeft = s.goal - kills
				J.bonus = ahead * s.gain / Bonuses.GetMultiplier(all, "Yen") / J.killsLeft
				break
			end
		end
		return J.bonus
	end
	local function income(pos, list, dps)
		local near, extra = {}, killBonus()
		for _, s in ipairs(list) do
			if (s.pos - pos).Magnitude <= 72 then
				near[#near + 1] = s
				s.rate = (s.value + extra) / (s.hp / dps + (s.boss and 0.25 or 0.7)) * discount(s.hp / dps)
			end
		end
		table.sort(near, function(a, b)
			return a.rate > b.rate
		end)
		local t, v, w, score, real = 0, 0, 0, 0, 0
		for _, s in ipairs(near) do
			if t >= 5 and s.rate < w / t then
				break
			end
			local took = s.hp / dps + (s.boss and 0.25 or 0.7)
			t, v, w = t + took, v + s.value, w + s.rate * took
			if w / math.max(t, 5) > score then
				score, real = w / math.max(t, 5), v / math.max(t, 5)
			end
		end
		return score, real
	end
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	local function ground(pos)
		local skip = { workspace:FindFirstChild("Units"), workspace:FindFirstChild("Effects") }
		for _, pl in ipairs(game:GetService("Players"):GetPlayers()) do
			skip[#skip + 1] = pl.Character
		end
		for _, e in ipairs(CollectionService:GetTagged("Attackable")) do
			skip[#skip + 1] = e
		end
		ray.FilterDescendantsInstances = skip
		local hit = workspace:Raycast(pos + Vector3.new(0, 8, 0), Vector3.new(0, -40, 0), ray)
		if hit and not CollectionService:HasTag(hit.Instance, "DeathWater") and not CollectionService:HasTag(hit.Instance.Parent, "DeathWater") then
			return hit.Position + Vector3.new(0, 3.5, 0)
		end
		return nil
	end
	local function starModel(key)
		for _, s in ipairs(CollectionService:GetTagged(SummonCfg.StarTag)) do
			if s.Name == key and s:IsDescendantOf(workspace) then
				return s
			end
		end
		return nil
	end
	local spot = { at = -1e9 }
	local function chooseSpot(route, dps, spinning)
		if spot.world == route.id and os.clock() - spot.at < 12 and dps < spot.dps * 1.25 and spot.spinning == spinning and spot.parked == J.parked then
			return spot.pos
		end
		local list, model = spawners(route.id), route.star and starModel(route.star)
		local starPos = model and model:GetPivot().Position
		if #list == 0 then
			return nil
		end
		local best, value, earns = nil, -1, 0
		local rivals = {}
		for _, pl in ipairs(game:GetService("Players"):GetPlayers()) do
			local c = pl ~= player and pl.Character
			if c and c.PrimaryPart then
				rivals[#rivals + 1] = c:GetPivot().Position
			end
		end
		local function try(pos)
			local v, real = income(pos, list, dps)
			local crowd = 0
			for _, x in ipairs(rivals) do
				crowd = crowd + math.clamp(1 - ((x - pos).Magnitude - 40) / 70, 0, 1)
			end
			v = v / (1 + 0.55 * crowd)
			if J.parked then
				for _, s in ipairs(list) do
					if s.boss and (s.pos - pos).Magnitude <= 72 then
						v = v + 1e6
					end
				end
			end
			if spinning and starPos and (pos - starPos).Magnitude > 30 then
				v = v * ((pos - starPos).Magnitude < 130 and 0.9 or 0.7)
			end
			if spot.pos and spot.world == route.id and (pos - spot.pos).Magnitude < 4 then
				v = v * 1.12
			end
			if v > value then
				local g = ground(pos)
				if g then
					best, value, earns = g, v, real
				end
			end
		end
		for i, a in ipairs(J.parked and starPos and {} or list) do
			try(a.pos)
			for j = i + 1, #list do
				if (a.pos - list[j].pos).Magnitude < 130 then
					try((a.pos + list[j].pos) / 2)
				end
			end
			if i % 8 == 0 then
				task.wait()
			end
		end
		if starPos then
			for r = 10, 26, 8 do
				for k = 0, 7 do
					local a = k * math.pi / 4
					try(starPos + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
				end
			end
		end
		spot = { at = os.clock(), world = route.id, pos = best or spot.pos, dps = dps, spinning = spinning, parked = J.parked, income = earns }
		J.localIncome, J.localWorld = earns, route.id
		J.income = spot.income
		return spot.pos
	end

	local CREAM = 0.45
	local patrol = { stops = {}, at = 1 }
	local function patrolStops(worldId)
		if patrol.world == worldId and #patrol.stops > 0 then
			return patrol.stops
		end
		local left, stops = {}, {}
		for _, s in ipairs(spawners(worldId)) do
			if s.value / s.hp >= CREAM then
				left[#left + 1] = s
			end
		end
		while #left > 0 and #stops < 8 do
			local best, count, spread
			local function try(pos)
				local n, far = 0, 0
				for _, s in ipairs(left) do
					local d = (s.pos - pos).Magnitude
					if d <= 68 then
						n, far = n + s.value, far + d
					end
				end
				if not count or n > count or n == count and far < spread then
					best, count, spread = pos, n, far
				end
			end
			for i, a in ipairs(left) do
				try(a.pos)
				for j = i + 1, #left do
					try((a.pos + left[j].pos) / 2)
				end
			end
			local g = ground(best) or best + Vector3.new(0, 4, 0)
			stops[#stops + 1] = { pos = g }
			local rest = {}
			for _, s in ipairs(left) do
				if (s.pos - best).Magnitude > 68 then
					rest[#rest + 1] = s
				end
			end
			left = rest
		end
		patrol.world, patrol.stops = worldId, stops
		return stops
	end
	local function patrolIncome(best, mult)
		local click, hp, value, count = 0, 0, 0, 0
		for _, c in ipairs(best) do
			click = click + 8 * (math.ceil(c.attack * mult * 0.08) + 1)
		end
		for _, s in pairs({ { "Recoome", 8 }, { "Jeice", 4 } }) do
			local e = Enemies[s[1]]
			if e then
				hp, value, count = hp + e.Health * s[2], value + e.Value * s[2], count + s[2]
			end
		end
		local t = math.max(5.6, hp / math.max(click * 1.1, 1) + 4 * 0.4)
		return value / t, count / t
	end
	local function patrolStep()
		local stops = patrolStops("DBZ")
		local r = root()
		if #stops == 0 or not r then
			return false
		end
		local value, life, here = {}, {}, nil
		for i, st in ipairs(stops) do
			value[i], life[i] = 0, 0
			if (st.pos - r.Position).Magnitude < 12 then
				here = i
			end
		end
		local any = false
		for _, e in ipairs(CollectionService:GetTagged("Attackable")) do
			local def, hp = Enemies[e.Name], e:FindFirstChild("Health")
			if def and hp and hp.Value > 0 and e.PrimaryPart and def.Value / def.Health >= CREAM then
				for i, st in ipairs(stops) do
					if (e.PrimaryPart.Position - st.pos).Magnitude <= 74 then
						value[i], life[i], any = value[i] + def.Value, life[i] + hp.Value, true
					end
				end
			end
		end
		J.cream = any
		local click = math.max((J.dps or 100) * 0.5, 20)
		local function rate(i)
			return value[i] / (life[i] / click + (i == here and 0 or 0.45))
		end
		local best = nil
		for i in ipairs(stops) do
			if value[i] > 0 and (not best or rate(i) > rate(best)) then
				best = i
			end
		end
		if here and value[here] > 0 and (not best or rate(best) < rate(here) * 1.6) then
			return true
		end
		best = best or not here and 1 or nil
		if best and best ~= here then
			place(stops[best].pos, "patrulha")
			J.hopAt = os.clock()
			J.hops = (J.hops or 0) + 1
		end
		return true
	end

	local orders = {}
	local function fightTick()
		local r = root()
		if not r or os.clock() - (J.hopAt or 0) < 0.14 then
			return
		end
		local all = data:get({})
		local mult = damageMult(all)
		local mine, on = {}, {}
		for _, model in pairs(svcUnits:GetWorldUnits()) do
			local uid = model:GetAttribute(UidAttr)
			local u = uid and all.Units and all.Units[uid]
			if u and model.PrimaryPart then
				local attack = UnitStats.GetAttack(u) * mult
				local c = { model = model, click = 8 * (math.ceil(attack * 0.08) + 1), hit = attack / 1.5 * 1.3, pos = model.PrimaryPart.Position, enemy = svcCombat:GetEnemy(model) }
				mine[#mine + 1] = c
				if c.enemy then
					on[c.enemy] = (on[c.enemy] or 0) + c.click + c.hit
				end
			end
		end
		if #mine == 0 then
			return
		end
		local foes = {}
		for _, e in ipairs(CollectionService:GetTagged("Attackable")) do
			local hp, p = e:FindFirstChild("Health"), e.PrimaryPart
			local def = Enemies[e.Name]
			if hp and hp.Value > 0 and p and def and (p.Position - r.Position).Magnitude <= 92 and not (J.hunt and not J.hunt[e.Name]) and not (J.patrolling and J.cream and def.Value / def.Health < CREAM) then
				local top = e:FindFirstChild("MaxHealth")
				local max = math.max(top and top.Value or def.Health or 1, 1)
				foes[#foes + 1] = { e = e, hp = hp.Value, clickOnly = J.patrolling, full = (math.max((def.Value or 0) * max / math.max(def.Health or 1, 1), 1) + killBonus()) * (J.parked and def.Boss and 6 or 1), share = math.min(hp.Value / max, 1), pos = p.Position, free = svcCombat:GetFreeSlots(e) }
			end
		end
		if #foes == 0 then
			return
		end
		table.sort(mine, function(a, b)
			return a.click + a.hit > b.click + b.hit
		end)
		local now, total = os.clock(), 0
		for _, c in ipairs(mine) do
			total = total + c.click + c.hit
		end
		for _, c in ipairs(mine) do
			local own = c.click + c.hit
			local pick, top, current = nil, 0, 0
			for _, f in ipairs(foes) do
				local others = (on[f.e] or 0) - (c.enemy == f.e and own or 0)
				f.value = (f.hp / (others + own) < 2.5 and f.full or f.full * f.share) * discount(f.hp / total)
				local walk = c.enemy == f.e and 0 or f.clickOnly and 1 or math.min((c.pos - f.pos).Magnitude / 26, 4)
				local full = (f.hp + c.hit * walk) / (others + own)
				local after = f.value / (math.max(full, f.hp / (others + c.click)* 0.5) + 0.2)
				local before = others > 0 and f.value / (f.hp / others + 0.2) or 0
				local score = after - before
				if c.enemy == f.e then
					current = score
				elseif f.free > 0 and score > top then
					pick, top = f, score
				end
			end
			if pick and (not c.enemy or (top > current * 1.3 and now - (orders[c.model] or 0) > 0.8)) then
				if c.enemy then
					on[c.enemy] = (on[c.enemy] or own) - own
				end
				svcCombat:_order(c.model, pick.e)
				orders[c.model] = now
				on[pick.e] = (on[pick.e] or 0) + own
				pick.free = pick.free - 1
				local a = attackState()
				a.orders, a.lastTarget = a.orders + 1, pick.e.Name
			end
		end
	end

	local nextSpin, blocked = 0, nil
	local function spin(route, anchor)
		local key = route.star
		local star, model = Stars[key], starModel(key)
		local r = root()
		if not (star and model and r) then
			return false
		end
		local starPos = model:GetPivot().Position
		local hop = (r.Position - starPos).Magnitude > 30
		if hop then
			local near = ground(starPos + Vector3.new(14, 0, 0)) or ground(starPos + Vector3.new(-14, 0, 0)) or starPos + Vector3.new(0, 6, 0)
			place(near, "estrela")
			task.wait(0.35)
		end
		while os.clock() < nextSpin do
			task.wait()
		end
		local sent = os.clock()
		local result = svcSummon.Network:fetch("Open", key)
		if hop and anchor then
			place(anchor, "volta")
		end
		nextSpin = sent + SummonCfg.OpenCycleSeconds / math.max(1, tonumber(svcSummon:GetOpenSpeed(key)) or 1) + 0.05
		local s = spinState()
		s.star = key
		if type(result) ~= "table" or type(result.Results) ~= "table" or #result.Results == 0 then
			s.reason = "O servidor recusou o giro"
			J.refused = (J.refused or 0) + 1
			nextSpin = os.clock() + 1.5
			return false
		end
		s.reason = nil
		local lot = {}
		for _, x in ipairs(result.Results) do
			local id = type(x) == "table" and (x.Name or x.Id or x.Unit) or x
			local def = Units[id]
			if def then
				local shiny = type(x) == "table" and x.Shiny == true
				lot[#lot + 1] = { id = id, rarity = def.Rarity, shiny = shiny }
				if def.Rarity == "Mythical" or def.Rarity == "Secret" or def.Rarity == "Special" or (shiny and def.Rarity == "Legendary") then
					env.CodexNews = env.CodexNews or {}
					table.insert(env.CodexNews, { type = "drop", data = { id = id, name = def.DisplayName or id, rarity = def.Rarity, shiny = shiny, star = key } })
				end
			end
		end
		s.count, s.last = s.count + #lot, lot
		J.spins = J.spins + #lot
		J.worldSpins = (J.worldSpins or 0) + #lot
		return true
	end

	local FODDER = { Common = true, Rare = true, Epic = true, Legendary = true }
	local STRONG = { Mythical = true, Special = true, Raid = true, Secret = true }
	local nextFuse = 0
	local function inherit(p)
		if os.clock() < nextFuse or not part("fusion") or #p.best < slots() then
			return false
		end
		local new, old, gain = nil, nil, p.dps * 0.005
		for _, c in ipairs(p.list) do
			if not p.set[c.uid] and c.attack * 8 > p.best[#p.best].attack and not (J.keepOff and J.keepOff[c.uid]) then
				local lost = 0
				if FODDER[c.rarity] then
					local _, x = bestFeed(p.best, UnitStats.GetFuseXp(c.u, xpMult()), p.mult)
					lost = x
				end
				for _, m in ipairs(p.best) do
					if FODDER[m.rarity] and m.u.Locked ~= true and not UnitStats.IsPermanent(m.u) then
						local level, left = UnitStats.ApplyXp(c.u, UnitStats.GetFuseXp(m.u, xpMult()))
						local g = valueAt(c.u, level, left, p.mult) - valueAt(m.u, UnitStats.GetLevel(m.u), UnitStats.GetXp(m.u), p.mult) - lost
						if g > gain then
							new, old, gain = c, m, g
						end
					end
				end
			end
		end
		if not new then
			return false
		end
		local held = env.CodexHold
		env.CodexHold = true
		local ok, result = pcall(function()
			svcUnits:Unequip(old.uid)
			task.wait(0.3)
			svcUnits:Equip(new.uid)
			task.wait(0.3)
			return svcUnits:Fuse({ old.uid }, new.uid)
		end)
		env.CodexHold = held
		J.equipAt = os.clock()
		if ok and type(result) == "table" and not result.Refusal then
			nextFuse = os.clock() + 12
			note(string.format("%s herdou o XP de %s level %d", Units[new.u.Name].DisplayName or new.u.Name, Units[old.u.Name].DisplayName or old.u.Name, UnitStats.GetLevel(old.u)))
		else
			J.inheritFail = tostring(ok and type(result) == "table" and result.Refusal or result)
			nextFuse = os.clock() + math.max(3, ok and type(result) == "table" and tonumber(result.Seconds) or 3)
			J.tries = J.tries or {}
			J.tries[new.uid] = (J.tries[new.uid] or 0) + 1
			if J.tries[new.uid] >= 5 then
				J.keepOff = J.keepOff or {}
				J.keepOff[new.uid] = true
			end
			svcUnits:EquipBest()
		end
		return true
	end
	local function fuse(all, best, set, list, mult)
		if os.clock() < nextFuse or not part("fusion") then
			return
		end
		local equipped = {}
		for _, uid in pairs(all.EquippedUnits or {}) do
			equipped[tostring(uid)] = true
		end
		local ids, xp = {}, 0
		for _, c in ipairs(list) do
			if not set[c.uid] and not equipped[c.uid] and c.u.Locked ~= true and FODDER[c.rarity] then
				ids[#ids + 1] = c.uid
				xp = xp + UnitStats.GetFuseXp(c.u, xpMult())
			end
		end
		if #ids == 0 then
			return
		end
		local target = bestFeed(best, xp, mult)
		if not target then
			return
		end
		local result = svcUnits:Fuse(ids, target.uid)
		local mf = megaFusionState()
		mf.calls = mf.calls + 1
		if type(result) == "table" and result.Refusal then
			nextFuse = os.clock() + math.max(3, tonumber(result.Seconds) or 3)
		else
			mf.fused, mf.targetUid, mf.reason = mf.fused + #ids, target.uid, nil
			nextFuse = os.clock() + 12
		end
	end

	local function waitWorld(id, seconds)
		local limit = os.clock() + seconds
		while os.clock() < limit do
			if svcTravel:GetWorld() == id then
				return true
			end
			task.wait(0.2)
		end
		return svcTravel:GetWorld() == id
	end
	local function nearestPad()
		local r, best, dist = root(), nil, math.huge
		for _, p in ipairs(CollectionService:GetTagged("Teleport")) do
			if r and p:IsA("BasePart") and p:IsDescendantOf(workspace) then
				local d = (p.Position - r.Position).Magnitude
				if d < dist then
					best, dist = p, d
				end
			end
		end
		return best
	end
	local function travel(id)
		if svcTravel:GetWorld() == id then
			return true
		end
		local message
		for _ = 1, 4 do
			pcall(function()
				svcTravel:SetPadsPaused(true)
			end)
			if not svcTravel:OwnsPass() then
				local gate
				for _, g in ipairs(CollectionService:GetTagged("WorldGate")) do
					local r = root()
					if WorldTravel.GetGateTarget(g) == id and r and (g:GetPivot().Position - r.Position).Magnitude < 900 then
						gate = g
					end
				end
				local pad = nearestPad() or gate and gate:FindFirstChild("TPDetect", true)
				if pad then
					place(pad.Position)
					task.wait(0.6)
				end
			end
			local result = svcTravel:Travel(id)
			message = result.Message
			if result.Ok and waitWorld(id, 12) then
				break
			end
			task.wait(2)
		end
		pcall(function()
			svcTravel:SetPadsPaused(false)
		end)
		local ok = svcTravel:GetWorld() == id
		if ok then
			task.wait(1.2)
			pcall(function()
				svcUnits:Regroup()
			end)
		end
		return ok, message
	end
	env.CodexViaja = travel
	local function unlock(route)
		local gate
		for _, g in ipairs(CollectionService:GetTagged("WorldGate")) do
			if WorldTravel.GetGateTarget(g) == route.id then
				gate = g
			end
		end
		local box = gate and (gate:FindFirstChild("Detect", true) or gate:FindFirstChild("TPDetect", true))
		if not box then
			return false, "portão não encontrado"
		end
		pcall(function()
			svcTravel:SetPadsPaused(true)
		end)
		place(box.Position)
		task.wait(0.7)
		local result = svcTravel:PurchaseWorld(route.id)
		pcall(function()
			svcTravel:SetPadsPaused(false)
		end)
		return result.Ok or svcTravel:IsUnlocked(route.id), result.Message
	end

	local function starter(all)
		if all.StarterChosen ~= false then
			return
		end
		note("Escolhendo o primeiro personagem")
		local panel = require(ReplicatedStorage.Shared.UI.Starter.Panel)
		local choices = panel.Network:fetch("GetChoices")
		if type(choices) ~= "table" or #choices == 0 then
			return
		end
		local best, top = choices[1], -1
		for _, id in ipairs(choices) do
			local a = Units[id] and UnitStats.GetAttack({ Name = id, Level = 1 }) or 0
			if a > top then
				best, top = id, a
			end
		end
		panel.Network:fetch("Choose", best)
		pcall(function()
			panel:Hide()
		end)
		task.wait(1)
	end
	local function codes(all)
		if J.codesAt and os.clock() - J.codesAt < 1800 then
			return
		end
		J.codesAt = os.clock()
		local svc = require(S.CodesService)
		for _, c in ipairs(svc:GetUpdateCodes() or {}) do
			if type(c) == "table" and c.State == "Available" and type(c.Code) == "string" and not (all.RedeemedCodes or {})[c.Code] then
				local result = svc.Network:fetch("Redeem", c.Code)
				if type(result) == "table" and result.Ok then
					note("Código resgatado: " .. c.Code)
				end
				task.wait(2.5)
			end
		end
	end
	local itemsNet
	local function useItem(id)
		itemsNet = itemsNet or require(ReplicatedStorage.Shared.UI.Items.Inventory).Network
		local ok, result = pcall(itemsNet.fetch, itemsNet, "Use", id)
		return ok and type(result) == "table" and result.Ok ~= false
	end
	local boostAt = 0
	local function boosts(all, seconds)
		if os.clock() < boostAt or not part("boosts") then
			return
		end
		boostAt = os.clock() + 20
		local have, active = all.Items or {}, all.Boosts or {}
		for _, p in ipairs({ { "YenBoost", "Yen" }, { "DamageBoost", "Damage" } }) do
			local n = have[p[1]] or 0
			if n > 0 and (type(active[p[2]]) ~= "number" or active[p[2]] < 30) and seconds > 60 and seconds <= n * 660 then
				if useItem(p[1]) then
					note("Usando " .. p[1])
				end
				task.wait(0.6)
			end
		end
	end

	local function spinBoosts(all)
		if os.clock() < boostAt or not part("boosts") then
			return
		end
		boostAt = os.clock() + 20
		local have, active = all.Items or {}, all.Boosts or {}
		for _, p in ipairs({ { "LuckBoost", "Luck" }, { "ShinyPotion", "Shiny" }, { "XPBoost", "Xp" } }) do
			if (have[p[1]] or 0) > 0 and (type(active[p[2]]) ~= "number" or active[p[2]] < 5) then
				if useItem(p[1]) then
					note("Usando " .. p[1])
				end
				task.wait(0.6)
			end
		end
	end

	local function fetchFar(anchor)
		local r = root()
		if #far == 0 or not r then
			return
		end
		local back = anchor or r.Position
		place(ground(far[1].pos) or far[1].pos + Vector3.new(0, 4, 0), "moeda")
		task.wait(0.5)
		place(back, "volta")
		far = {}
	end

	local function formed(p)
		return p.final and p.strong >= slots()
	end
	local QuestLines, QuestState = require(I.QuestLines), require(M.QuestState)
	local function starsFirst(p)
		if not (p.final and p.route.star and part("spin")) then
			J.starry = nil
			return false
		end
		local price = StarPrice.ForPlayer(Stars[p.route.star], player)
		J.starry = p.yen >= price * (J.starry and 1 or 60) or nil
		return J.starry == true
	end
	local function questTargets(all, line)
		local quest = QuestState.GetCurrentQuest(all, line)
		local active, left = QuestState.GetActive(all, line), {}
		for id, n in pairs(quest and quest.Targets or {}) do
			local rest = n - QuestState.GetKills(active, id, n)
			if rest > 0 then
				left[id] = rest
			end
		end
		return left, quest
	end
	local function questCost(all, line, dps)
		local def, from, time, yen = QuestLines[line], QuestState.GetTurnedIn(all, line), 0, 0
		for i = from + 1, #def.Quests do
			local left = i == from + 1 and questTargets(all, line) or def.Quests[i].Targets
			for id, n in pairs(left) do
				local e = Enemies[id]
				if e then
					local kill = e.Health / dps
					time = time + n * math.max(kill + 0.4, (5 + kill) / (e.Boss and 1 or 4))
					yen = yen + n * (e.Value or 0)
				end
			end
			time = time + 3
		end
		return time, yen
	end
	local function stayIncome(p)
		return math.max(J.localWorld == p.route.id and J.localIncome or 0, p.dps * 0.22)
	end
	local function pickMission(p)
		if not p.final or not part("quests") then
			return nil
		end
		local best, time, top = nil, math.huge, 0
		local mult = Bonuses.GetMultiplier(p.all, "Yen")
		local stay = stayIncome(p)
		local ahead = p.final and 4 * 3600 * stay or 0
		for i = p.index + 1, #ROUTE do
			ahead = ahead + (ROUTE[i].price or 0)
		end
		for i, route in ipairs(ROUTE) do
			if i <= p.index and QuestLines[route.id] and QuestState.GetStage(p.all, route.id) ~= "Done" then
				local t, yen = questCost(p.all, route.id, p.dps)
				local score
				if formed(p) then
					score = t <= (i == #ROUTE and 1500 or 600) * (J.line == route.id and 2 or 1) and 1e6 / t or 0
				else
					score = (yen * 0.9 + ahead * 0.1 / mult) / t - stay
					score = score > stay * 0.05 and score or 0
				end
				if J.line == route.id then
					score = score * 1.5
				end
				if score > top then
					best, time, top = route, t, score
				end
			end
		end
		return best, time, top
	end
	local function giver(line)
		for _, g in ipairs(CollectionService:GetTagged("QuestGiver")) do
			if g:GetAttribute("QuestLine") == line and g:IsDescendantOf(workspace) then
				return g
			end
		end
		return nil
	end
	local function questByTheWay(all, line)
		if not part("quests") or os.clock() - (J.askAt or 0) < 2.5 or os.clock() - (J.hopAt or 0) < 0.45 then
			return
		end
		local stage, npc, r = QuestState.GetStage(all, line), giver(line), root()
		if npc and r and (stage == "Available" or stage == "ReadyToTurnIn") and (npc:GetPivot().Position - r.Position).Magnitude < 27 then
			J.askAt = os.clock()
			task.spawn(function()
				local svc = require(S.QuestsService)
				if stage == "Available" then
					svc:Start(line)
				else
					svc:TurnIn(line, false)
				end
			end)
		end
	end
	local function missionStep(p, route, time)
		local svc = require(S.QuestsService)
		local line, all = route.id, p.all
		if J.line ~= line then
			note("Missões da " .. route.name)
		end
		J.line, J.stage, J.want, J.eta, J.missionEta = line, "mission", false, p.next and math.floor(math.max(p.next.price - p.yen, 0) / math.max(J.rate or 0, stayIncome(p) * 0.6)) or nil, math.floor(time)
		if p.index == #ROUTE - 1 and J.eta then
			boosts(all, J.eta)
		end
		J.quest = { done = QuestState.GetTurnedIn(all, line), total = #QuestLines[line].Quests, world = route.name }
		if svcTravel:GetWorld() ~= route.id then
			J.hunt = nil
			local ok, why = travel(route.id)
			J.reason = not ok and "Não consegui viajar: " .. tostring(why) or nil
			return ok and 0.5 or 5
		end
		local stage = QuestState.GetStage(all, line)
		if stage ~= "InProgress" then
			J.hunt = nil
			local npc = giver(line)
			if not npc then
				J.reason = "Procurando quem dá a missão"
				return 2
			end
			local pos = npc:GetPivot().Position
			place(ground(pos + Vector3.new(5, 0, 5)) or pos + Vector3.new(0, 5, 5), "missão")
			task.wait(0.6)
			local result
			if stage == "Available" then
				result = svc:Start(line)
			elseif stage == "ReadyToTurnIn" then
				result = svc:TurnIn(line, false)
			else
				result = svc:Collect(line)
				if result.Ok then
					note("Montaria da " .. route.name .. " liberada")
					env.CodexNews = env.CodexNews or {}
					table.insert(env.CodexNews, { type = "achievement", data = { id = line .. "Quest", name = "Montaria da " .. route.name } })
					J.line = nil
				end
			end
			J.reason = not result.Ok and "A missão recusou: " .. tostring(result.Message) or nil
			return result.Ok and 0.4 or 2.5
		end
		local left, quest = questTargets(all, line)
		J.hunt, J.reason = left, nil
		J.quest.name = quest and quest.DisplayName
		local r = root()
		local near, dist, close = nil, math.huge, 0
		for _, e in ipairs(CollectionService:GetTagged("Attackable")) do
			local hp = e:FindFirstChild("Health")
			if left[e.Name] and hp and hp.Value > 0 and e.PrimaryPart and r then
				local d = (e.PrimaryPart.Position - r.Position).Magnitude
				if d <= 70 then
					close = close + 1
				end
				if d < dist then
					near, dist = e.PrimaryPart.Position, d
				end
			end
		end
		if not near then
			for _, s in ipairs(CollectionService:GetTagged("EnemySpawner")) do
				local pos = left[s.Name] and posOf(s)
				if pos and r and (pos - r.Position).Magnitude < dist then
					near, dist = pos, (pos - r.Position).Magnitude
				end
			end
		end
		if near and close == 0 and dist > 70 then
			place(ground(near + Vector3.new(6, 0, 6)) or near + Vector3.new(0, 5, 0), "alvo da missão")
		else
			fetchFar()
		end
		return 0.3
	end
	J.raidOk = function(raid)
		if J.formed then
			return true
		end
		local need = raid.BossHealth or math.huge
		for _, phase in ipairs(raid.Phases or {}) do
			for _, e in ipairs(phase.Enemies or {}) do
				need = need + e.Count * (Enemies[e.Id] and Enemies[e.Id].Health or 0)
			end
		end
		return (J.dps or 0) * 480 >= need
	end

	J.raidAny = function(raid)
		if not (J.active and J.final) or J.formed or env.CodexMegaConfig.raidPicked then
			return false
		end
		local all = data:get({})
		return ((all.Items or {}).DailyRaidTicket or 0) > 0 and ((all.Stats or {}).RaidWins or 0) < 15 and J.raidOk(raid)
	end

	local svcTrial, TrialInfo = require(S.TrialService), require(I.Trials)
	local trial = { id = "Lesser" }
	J.trialLog = J.trialLog or {}
	local function trialNote(text)
		table.insert(J.trialLog, string.format("%.1f %s", os.clock(), text))
		if #J.trialLog > 400 then
			table.remove(J.trialLog, 1)
		end
	end
	local function trialDoor()
		local hub = workspace:FindFirstChild("Worlds") and workspace.Worlds:FindFirstChild("Trial")
		local s = hub and hub:FindFirstChild("Schedule") and hub.Schedule:FindFirstChild(trial.id)
		if not s then
			return math.huge, 0
		end
		local left = (s:GetAttribute("ChangesAt") or 0) - workspace:GetServerTimeNow()
		if s:GetAttribute("Open") == true then
			return 0, left
		end
		return math.max(left, 0), 0
	end
	local function trialReach(dps)
		local h, room = TrialInfo[trial.id].Health, 0
		for first = 1, TrialInfo[trial.id].Rooms, 5 do
			local life = 0
			for i = first, first + 3 do
				life = life + h.Boss * 1.4 * h.Growth ^ (i - 1)
			end
			if life / dps + 12 > TrialInfo[trial.id].SectionSeconds then
				break
			end
			room = first + 4
		end
		return room
	end
	J.trialReach = trialReach
	local function rich(p)
		return p.final and not formed(p) and p.route.star ~= nil and p.yen >= StarPrice.ForPlayer(Stars[p.route.star], player) * 240
	end
	local function trialWorth(p)
		if not formed(p) and p.index > 1 and not rich(p) then
			return not (p.next and (p.next.price - p.yen) / math.max(stayIncome(p), J.rate or 0, 1) < 600)
		end
		local best = (p.all.Stats or {}).TrialBestRoom or 0
		for _, a in ipairs(require(I.Achievements)) do
			if a.Stat == "TrialBestRoom" and best < a.Tiers[1].Goal then
				return trialReach(p.dps) >= a.Tiers[1].Goal
			end
		end
		return false
	end
	local function trialStep(p)
		J.stage, J.want, J.hunt = "trial", false, nil
		if not svcTrial:IsInRun() then
			if trial.inside then
				trial.inside, trial.done = false, os.clock()
				trialNote("fim na sala " .. tostring(J.room))
				note("Time Trial: chegou na sala " .. tostring(J.room or 0))
				J.trialTest = nil
				return 1
			end
			if svcTravel:GetWorld() ~= "Trial" then
				travel("Trial")
				return 0.5
			end
			local pad
			for _, x in ipairs(CollectionService:GetTagged("TrialDoorPad")) do
				if x:IsA("BasePart") and x:IsDescendantOf(workspace.Worlds.Trial:FindFirstChild(TrialInfo[trial.id].Door) or x) then
					pad = x
				end
			end
			local r = root()
			if pad and r and (pad.Position - r.Position).Magnitude > 4 then
				place(pad.Position + Vector3.new(0, 1, 0), "porta do trial")
				return 0.5
			end
			if trialDoor() == 0 then
				local result = svcTrial:Join()
				trialNote("entrar: " .. tostring(result.Ok) .. " " .. tostring(result.Message))
				return result.Ok and 1.5 or 2
			end
			J.reason = "Esperando a porta do Time Trial"
			return 0.5
		end
		trial.inside, J.reason = true, nil
		local phase, room = svcTrial:GetPhase(), svcTrial:GetRoom()
		if room ~= J.room or phase ~= trial.phase then
			trialNote(string.format("sala %s fase %s faltam %.0fs", tostring(room), tostring(phase), svcTrial:GetSecondsLeft()))
		end
		J.room, trial.phase = room, phase
		local r = root()
		if not r then
			return 0.3
		end
		if phase == "Rest" then
			for _, a in ipairs(CollectionService:GetTagged("TrialAltar")) do
				if a:IsA("BasePart") and svcTrial._run and a:IsDescendantOf(svcTrial._run) then
					if (a.Position - r.Position).Magnitude > 10 then
						place(a.Position + Vector3.new(0, 4, 6), "altar")
						task.wait(0.5)
					end
					local result = svcTrial:UseAltar()
					trialNote("altar: " .. tostring(result.Ok) .. " " .. tostring(result.Message))
					return 1.2
				end
			end
			return 0.5
		end
		local near, dist, count, life = nil, math.huge, 0, 0
		for _, e in ipairs(CollectionService:GetTagged("Attackable")) do
			local hp = e:FindFirstChild("Health")
			if hp and hp.Value > 0 and e.PrimaryPart then
				local d = (e.PrimaryPart.Position - r.Position).Magnitude
				if d < 700 then
					count, life = count + 1, life + hp.Value
					if d < dist then
						near, dist = e.PrimaryPart.Position, d
					end
				end
			end
		end
		if trial.count ~= count then
			trial.count = count
			trialNote(string.format("  sala %s: %d vivos, vida %d, perto %d, faltam %.0fs", tostring(room), count, life, near and dist or -1, svcTrial:GetSecondsLeft()))
		end
		if near and dist > 40 then
			place(ground(near + Vector3.new(8, 0, 8)) or near + Vector3.new(0, 4, 0), "trial")
			J.hopAt = os.clock()
		end
		return 0.25
	end

	local CARRY = { 0.5, 0.3 } -- quanto o dano de agora ainda serve na ilha seguinte
	local function plan()
		local all = data:get({})
		local index, last = 1, #ROUTE
		for i, r in ipairs(ROUTE) do
			if svcTravel:IsUnlocked(r.id) then
				index = i
			end
		end
		local mult = damageMult(all)
		local best, set, dps, list = team(all, mult)
		local strong = 0
		for _, c in ipairs(list) do
			if STRONG[c.rarity] then
				strong = strong + 1
			end
		end
		return { all = all, index = index, route = ROUTE[index], next = ROUTE[index + 1], final = index == last, mult = mult, best = best, set = set, dps = math.max(dps, 1), list = list, strong = strong, yen = all.Yen or 0 }
	end
	J.plan = plan
	local function wantsSpin(p)
		if not p.route.star then
			return false
		end
		if p.final or #p.best < slots() then
			return true
		end
		local star = Stars[p.route.star]
		local price = StarPrice.ForPlayer(star, player)
		local gain = spinGain(star, p.best, p.mult)
		J.gain = gain / p.dps
		local missing = math.max(p.next.price - p.yen, 0)
		if not J.linger and missing / math.max(J.rate or 0, spot.income or 0, 1) < 30 then
			return false -- na porta da ilha nova, girar só atrasa
		end
		local left = missing + (CARRY[p.index] or 0) * p.next.price
		return gain / p.dps * left > price
	end

	local function step()
		local p = plan()
		J.index, J.total, J.world, J.final, J.dps, J.strong, J.slots = p.index, #ROUTE, p.route.name, p.final, math.floor(p.dps), p.strong, slots()
		J.next, J.price, J.yen = p.next and p.next.name or nil, p.next and p.next.price or nil, p.yen
		J.formed = formed(p)
		if inherit(p) then
			return 0.4
		end
		local mission, missionTime, missionTop = pickMission(p)
		if p.strong == 0 or not p.final then
			fuse(p.all, p.best, p.set, p.list, p.mult)
		end
		if svcTrial:IsInRun() or trial.inside or part("trial") and (trialDoor()) < 40 and trialWorth(p) then
			return trialStep(p)
		end
		if J.formed and mission and not starsFirst(p) then
			return missionStep(p, mission, missionTime)
		end
		J.hunt, J.quest = nil, nil
		if not mission then
			J.line = nil
		end
		if J.formed then
			J.active, J.stage, J.line = false, nil, nil
			note("Time formado: segue o Mega Brain de sempre")
			task.spawn(travelToMegaBase)
			return 5
		end
		if p.all.StarterChosen == false then
			starter(p.all)
			return 0.5
		end
		local away = false
		if p.index > 1 and not J.formed then
			local price = StarPrice.ForPlayer(Stars[p.route.star], player)
			local there = svcTravel:GetWorld() == p.route.id
			local spins = part("spin") and wantsSpin(p)
			local batch = math.min(price * (p.final and 8 or 12), p.next and p.next.price or math.huge)
			local leave = p.next and p.yen >= p.next.price or #p.best < slots() or spins and (p.yen >= batch or there and p.yen >= price)
			J.leave = leave
			if not leave then
				local stay = stayIncome(p)
				local yen, kills = patrolIncome(p.best, p.mult)
				local gain = part("patrol") and yen + kills * killBonus() - stay or 0
				J.patrolIncome = yen * Bonuses.GetMultiplier(p.all, "Yen")
				if gain > math.max(missionTop or 0, stay * (J.patrolling and 0 or 0.1)) then
					away = true
				elseif mission then
					J.patrolling = false
					return missionStep(p, mission, missionTime)
				end
			end
		end
		J.patrolling = away
		local goal = away and ROUTE[1] or p.route
		if svcTravel:GetWorld() ~= goal.id then
			J.stage = "travel"
			note("Indo para " .. goal.name)
			local ok, why = travel(goal.id)
			if not ok then
				J.reason = "Não consegui viajar: " .. tostring(why)
				return 5
			end
			spot = { at = -1e9 }
			patrol.world = nil
			return 0.3
		end
		if away then
			J.stage, J.want, J.reason = "patrol", false, nil
			J.eta = p.next and math.floor(math.max(p.next.price - p.yen, 0) / math.max(J.rate or 0, (J.patrolIncome or 1) * 0.6)) or nil
			patrolStep()
			questByTheWay(p.all, ROUTE[1].id)
			if p.index == #ROUTE - 1 then
				boosts(p.all, J.eta)
			end
			return 0.08
		end
		local linger = p.index == 1 and (J.killsLeft or 0) > 0 and J.killsLeft < 260 and 0.9 * math.max(spot.income or 1, 1) < (J.bonus or 0)
		J.linger = linger or nil
		if p.next and p.yen >= p.next.price and not linger then
			J.stage = "unlock"
			local ok, why = unlock(p.next)
			if ok then
				note("Abriu " .. p.next.name)
				if not env.CodexMegaConfig.raidPicked then
					raidFarmState().raidId = env.CodexBestRaid()
				end
				env.CodexNews = env.CodexNews or {}
				table.insert(env.CodexNews, { type = "island", data = { id = p.next.id, name = p.next.name } })
				J.unlocked = J.unlocked or {}
				J.unlocked[p.next.id] = os.time()
				local went, message = travel(p.next.id)
				J.worldSpins = 0
				spot = { at = -1e9 }
				J.reason = went and nil or "Não consegui atravessar: " .. tostring(message)
				return 0.3
			end
			J.reason = "O portão recusou: " .. tostring(why)
			return 3
		end
		local want = part("spin") and wantsSpin(p)
		J.want, J.stage = want, p.final and "grow" or want and "team" or "save"
		local star = p.route.star and Stars[p.route.star]
		local price = star and StarPrice.ForPlayer(star, player) or math.huge
		J.parked = want and p.final and (rich(p) or J.parked and p.yen >= price * 60) or nil
		local anchor = chooseSpot(p.route, p.dps, want)
		local r = root()
		if anchor and r and (r.Position - anchor).Magnitude > 9 then
			place(anchor, "ponto")
		end
		J.reason = not anchor and "Procurando inimigos" or nil
		if want and p.yen >= price and os.clock() >= nextSpin - 0.45 then -- a ida até a estrela cabe na espera
			if svcSummon:GetFreeSlots() > 0 then
				if spin(p.route, anchor) and #p.best < slots() then
					task.wait(0.3)
					svcUnits:EquipBest()
				end
			else
				nextFuse = 0
			end
		end
		local wearing = 0
		for _, uid in pairs(p.all.EquippedUnits or {}) do
			if p.set[tostring(uid)] then
				wearing = wearing + 1
			end
		end
		if wearing < #p.best and os.clock() - (J.equipAt or 0) > 2.5 then
			J.equipAt = os.clock()
			svcUnits:EquipBest()
		elseif p.strong == 0 or not p.final then
			fuse(p.all, p.best, p.set, p.list, p.mult)
		end
		if p.next then
			local rate = math.max(J.rate or 0, (spot.income or 0) * 0.6, 0.1)
			J.eta = math.floor(math.max(p.next.price - p.yen, 0) / rate)
			if p.index == #ROUTE - 1 and not want then
				boosts(p.all, J.eta)
			end
		else
			J.eta = nil
			if want and rich(p) then
				spinBoosts(p.all)
			end
		end
		fetchFar(anchor)
		return want and p.yen >= price and math.clamp(nextSpin - 0.45 - os.clock(), 0.03, 0.2) or 0.2
	end

	J.report = function()
		local names = {}
		for i, r in ipairs(ROUTE) do
			names[i] = { id = r.id, name = r.name, price = r.price or 0 }
		end
		return {
			on = J.active, stage = J.stage, index = J.index, route = names, next = J.next, price = J.price, eta = J.eta, rate = J.rate and math.floor(J.rate) or nil,
			dps = J.dps, strong = J.strong, slots = J.slots, formed = J.formed, final = J.final, spins = J.worldSpins, clicks = J.clicks, coins = J.coins, quest = J.quest, reason = J.reason,
		}
	end
	J.ownsFusion = function()
		return J.active and (not J.final or (J.strong or 0) == 0)
	end

	local function short(n)
		n = n or 0
		for _, s in ipairs({ { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
			if n >= s[1] then
				return (string.gsub(string.format("%.1f", n / s[1]), "%.0$", "")) .. s[2]
			end
		end
		return tostring(math.floor(n))
	end
	task.spawn(function()
		local shownText
		while alive() do
			local line
			if not megaOn() then
				line = "Mega Brain desligado."
			elseif raidBusy() then
				line = env.CodexRaidFarm.reason or "Na raid"
			elseif not J.active then
				line = J.formed and "Time formado. Girando, fundindo e esperando a raid." or "Olhando a conta..."
			elseif J.stage == "mission" and J.quest then
				line = string.format("%s: missão %d de %d%s", J.quest.world, J.quest.done + 1, J.quest.total, J.quest.name and " (" .. J.quest.name .. ")" or "")
			elseif J.stage == "trial" then
				line = "Time Trial, sala " .. tostring(J.room or 0)
			elseif J.final then
				line = string.format("%s: ficando forte. %d de %d no time com Mythical ou melhor.", J.world or "", J.strong or 0, J.slots or 3)
			else
				line = string.format("%s. %s: %s de %s para a %s", J.world or "", J.want and "Reforçando o time" or "Juntando", short(J.yen), short(J.price), J.next or "próxima ilha")
			end
			line = line .. "\nDano do time: " .. short(J.dps) .. " por segundo" .. ((J.rate or 0) > 0 and ". Ienes: " .. short(J.rate) .. " por segundo" or "")
			if line ~= shownText and env.CodexJourneyText then
				shownText = line
				pcall(function()
					env.CodexJourneyText:Set(line)
				end)
			end
			task.wait(2)
		end
	end)

	task.spawn(function()
		local lastYen, lastT, sum, time = nil, nil, 0, 0
		while alive() do
			task.wait(5)
			if J.active then
				local earned = ((data:get({ "Stats" }) or {}).YenEarned) or 0
				local now = os.clock()
				if lastYen and earned >= lastYen then
					local k = 0.5 ^ ((now - lastT) / 150)
					sum, time = sum * k + (earned - lastYen), time * k + (now - lastT)
					J.rate = time > 20 and sum / time or nil
				end
				lastYen, lastT = earned, now
			else
				lastYen = nil
			end
		end
	end)
	task.spawn(function()
		while alive() do
			if J.active and not raidBusy() and part("attack") then
				local ok, err = pcall(fightTick)
				if not ok then
					J.error = "combate: " .. tostring(err)
				end
			end
			task.wait(0.1)
		end
	end)
	task.spawn(function()
		while alive() do
			local pause = 1
			local on = megaOn() and part("journey")
			if on and not J.active then
				local ok, p = pcall(plan)
				if ok then
					task.spawn(function()
						pcall(codes, p.all)
					end)
					J.formed, J.dps, J.strong, J.final = formed(p), math.floor(p.dps), p.strong, p.final
					J.active = not J.formed or pickMission(p) ~= nil and not starsFirst(p) or svcTrial:IsInRun() or part("trial") and (trialDoor()) < 40 and trialWorth(p)
				end
				if J.active then
					note("Jornada ligada")
				else
					pause = 6
				end
			elseif not on and J.active then
				J.active, J.stage, J.hunt, J.line = false, nil, nil, nil
			end
			if J.active and not raidBusy() then
				local ok, v = pcall(step)
				if ok then
					pause = v or 0.2
				else
					J.error = "plano: " .. tostring(v)
					pause = 2
				end
			end
			task.wait(pause)
		end
	end)
end)()

local megaAuto = env.CodexMegaConfig.sempre == true or env.CodexMegaConfig.ligado == true or megaBrainState().running
if megaAuto then
	if megaToggle then
		pcall(function()
			megaToggle:Set(true, true)
		end)
	end
	startMegaBrain()
elseif env.CodexMegaConfig.ligado == nil then
	task.spawn(function()
		for _ = 1, 40 do
			if env.CodexPainel and (env.CodexPainel.hello or env.CodexPainel.noHttp) then
				break
			end
			task.wait(0.5)
		end
		local J = env.CodexJornada
		local ok, p = pcall(J.plan)
		if env.CodexMegaConfig.ligado == nil and not megaBrainState().running and ok and not p.final then
			pcall(function()
				megaToggle:Set(true, true)
			end)
			startMegaBrain()
		end
	end)
end

local watchdogGen = (env.CodexCombatWatchdogGen or 0) + 1
env.CodexCombatWatchdogGen = watchdogGen
task.spawn(function()
	while env.CodexCombatWatchdogGen == watchdogGen do
		task.wait(2)
		if env.CodexCombatWatchdogGen ~= watchdogGen then
			break
		end
		pcall(function()
			local a = env.CodexAutoAttack
			if attackToggle and attackToggle.value == true and a and not a.running then
				if a.error then
					attackToggle:Set(false, true)
				else
					startAttack()
				end
			end
			local s = env.CodexStarSpin
			if spinToggle and spinToggle.value == true and s and not s.running then
				if s.reason and string.sub(s.reason, 1, 5) == "Falha" then
					spinToggle:Set(false, true)
				else
					startSpin()
				end
			end
			local f = env.CodexFusion
			if fusionToggle and fusionToggle.value == true and f and not f.running then
				if f.reason and string.sub(f.reason, 1, 5) == "Falha" then
					fusionToggle:Set(false, true)
				else
					startFusion()
				end
			end
			local eb = env.CodexAutoEquipBest
			if equipBestToggle and equipBestToggle.value == true and eb and not eb.running then
				if eb.reason and string.sub(eb.reason, 1, 5) == "Falha" then
					equipBestToggle:Set(false, true)
				else
					startAutoEquipBest()
				end
			end
			local dt = env.CodexDailyTicket
			if dailyTicketToggle and dailyTicketToggle.value == true and dt and not dt.running then
				if dt.reason and string.sub(dt.reason, 1, 5) == "Falha" then
					dailyTicketToggle:Set(false, true)
				else
					startDailyTicket()
				end
			end
			local mb = env.CodexMegaBrain
			local mf = env.CodexMegaFusion
			if megaToggle and megaToggle.value == true and mb and not mb.running then
				if mf and mf.reason and string.sub(mf.reason, 1, 5) == "Falha" then
					stopMegaBrain()
				else
					startMegaBrain()
				end
			end
			local rf = env.CodexRaidFarm
			if rf and rf.busy and not rf.running and not require(ReplicatedStorage.Shared.Services.RaidsService):IsInRaid() then
				rf.stuck = (rf.stuck or 0) + 1
				if rf.stuck >= 10 then
					rf.busy, rf.stuck = false, 0
				end
			elseif rf then
				rf.stuck = 0
			end
			if raidToggle and raidToggle.value == true and rf and not rf.running then
				if rf.reason and string.sub(rf.reason, 1, 5) == "Falha" then
					raidToggle:Set(false, true)
				else
					startRaidFarm()
				end
			end
		end)
	end
end)

pcall(function()
	if #creationErrors > 0 then
		window:Notify({
			title = "Faro",
			content = "Controles que falharam: " .. table.concat(creationErrors, " | "),
		})
	else
		window:Notify({
			title = "Faro",
			content = megaAuto and "Carregado. Mega Brain ligado." or env.CodexMegaConfig.ligado == nil and "Carregado. Vendo em que ponto esta conta está." or "Carregado. O Mega Brain está desligado: ligue na primeira aba.",
		})
	end
end)

pcall(function()
	local queue = queue_on_teleport or queueonteleport or (syn and syn.queue_on_teleport)
	if queue and not env.CodexFila and env.CodexMegaConfig.sempre ~= true then
		env.CodexFila = true
		queue([[for _ = 1, 40 do
	local ok, src = pcall(function() return game:HttpGet("https://raw.githubusercontent.com/cosmicbloxofc-sketch/faro/main/faro-v2.lua", true) end)
	if ok and type(src) == "string" and #src > 1000 then loadstring(src)() break end
	task.wait(5)
end]])
	end
end)

;(function()
	local PANEL_URL = env.CodexPainelUrl or "https://central.cosmicbloxofc.workers.dev"
	local http = (syn and syn.request) or (http and http.request) or http_request or request
	env.CodexPainelGen = (env.CodexPainelGen or 0) + 1
	local gen = env.CodexPainelGen
	local status = { ok = false, error = nil, sent = 0 }
	env.CodexPainel = status
	local HttpService = game:GetService("HttpService")
	local acks, applied = {}, {}

	local nick = player.Name
	local ID_FILE = "faro-painel-" .. nick .. ".json"
	local id = env.CodexPainelId
	if type(id) ~= "table" or id.nick ~= nick then
		id = nil
		pcall(function()
			if isfile(ID_FILE) then
				id = HttpService:JSONDecode(readfile(ID_FILE))
			end
		end)
	end
	local function saveId()
		env.CodexPainelId = id
		pcall(function()
			writefile(ID_FILE, HttpService:JSONEncode(id))
		end)
	end
	local function hex()
		return (string.lower(string.gsub(HttpService:GenerateGUID(false), "%-", "")))
	end
	local function newCode()
		local abc, h, out = "ABCDEFGHJKMNPQRSTUVWXYZ23456789", hex(), ""
		h = string.sub(h, 1, 8) .. string.sub(h, 21, 32)
		for i = 1, 8 do
			local n = tonumber(string.sub(h, i * 2 - 1, i * 2), 16) % #abc + 1
			out = out .. string.sub(abc, n, n) .. (i == 4 and "-" or "")
		end
		return out
	end
	if type(id) ~= "table" or type(id.key) ~= "string" or #id.key ~= 64 then
		id = { nick = nick, key = hex() .. hex(), code = newCode(), on = true }
		saveId()
	end
	env.CodexPainelId = id

	local site = string.gsub(PANEL_URL, "^https?://", "")
	local function link()
		return PANEL_URL .. (id.code and ("/#/entrar/" .. nick .. "/" .. id.code) or "")
	end
	local function copy(text)
		return (pcall(function()
			(setclipboard or toclipboard or (syn and syn.write_clipboard))(text)
		end))
	end
	local function copyLink()
		return copy(link())
	end
	local function say(title, content, seconds)
		pcall(function()
			window:Notify({ title = title, content = content, duration = seconds })
		end)
	end
	local panelText, shown
	local function show(line)
		local now = line .. (id.code or "") .. tostring(id.joined)
		if panelText and shown ~= now then
			shown = now
			pcall(function()
				panelText:Set(line .. "\n\nSite: " .. site .. "\nNick: " .. nick .. "\nSenha: " .. (not id.joined and "aparece aqui quando conectar" or id.code or "a que você já usa"))
			end)
		end
	end
	local panelTab = safe("Aba Painel", function()
		return window:CreateTab({ name = "Painel" })
	end)
	if panelTab then
		panelText = safe("Dados do painel", function()
			return panelTab:CreateText({ name = "Seu painel na internet", text = "Conectando..." })
		end)
		safe("Copiar senha", function()
			return panelTab:CreateButton({
				name = "Copiar senha",
				description = "Só a senha, para colar na tela de login do site.",
				callback = function()
					if not id.joined then
						say("Ainda conectando", "Espere o painel conectar para copiar a senha.", 6)
					elseif not id.code then
						say("Senha não guardada aqui", "Este PC não tem a senha. Use a que você já tem ou crie uma nova.", 8)
					elseif copy(id.code) then
						say("Senha copiada", "Cole no site, junto com o nick " .. nick .. ".", 6)
					else
						say("Não deu para copiar", "Sua senha é " .. id.code .. ".", 12)
					end
				end,
			})
		end)
		safe("Copiar link", function()
			return panelTab:CreateButton({
				name = "Copiar link do painel",
				description = "Cole no navegador, no PC ou no celular. Ele já entra na sua conta: não mande para ninguém.",
				callback = function()
					if not id.joined then
						say("Ainda conectando", "Espere o painel conectar para copiar o link.", 6)
					elseif copyLink() then
						say("Link copiado", "Cole no navegador para abrir o painel.", 6)
					else
						say("Não deu para copiar", "Abra " .. site .. " e entre com o nick e a senha desta aba.", 12)
					end
				end,
			})
		end)
		safe("Senha nova", function()
			return panelTab:CreateButton({
				name = "Criar senha nova",
				description = "A senha antiga para de funcionar e quem estava no painel sai.",
				callback = function()
					task.spawn(function()
						local code = newCode()
						local ok, res = pcall(http, { Url = PANEL_URL .. "/api/agent/senha", Method = "POST", Headers = { ["Content-Type"] = "application/json", ["Authorization"] = "Bearer " .. id.key }, Body = HttpService:JSONEncode({ code = code }) })
						if ok and res and res.StatusCode == 200 then
							id.code = code
							saveId()
							show(status.ok and "Ligado, enviando os dados desta conta." or "Conectando...")
							say("Senha trocada", "A nova é " .. code .. ".", 12)
						else
							say("A senha não mudou", "O site não respondeu. Tente de novo daqui a pouco.", 8)
						end
					end)
				end,
			})
		end)
		safe("Senha de outro PC", function()
			return panelTab:CreateInput({
				name = "Já uso o Faro em outro PC",
				description = "Digite a senha que você já tem, para este PC usar o mesmo painel.",
				placeholder = "Sua senha",
				forgetState = true,
				callback = function(text)
					text = string.gsub(tostring(text or ""), "%s", "")
					if #text >= 8 then
						id.code, id.joined, status.taken, status.wake = text, nil, nil, true
						saveId()
					end
				end,
			})
		end)
		safe("Enviar para o painel", function()
			return panelTab:CreateToggle({
				name = "Enviar para o painel",
				description = "Manda time, itens e progresso desta conta do jogo para o seu painel. Desligado, nada sai daqui.",
				flag = "FaroEnviar",
				forgetState = true,
				value = id.on ~= false,
				callback = function(value)
					id.on, status.wake = value == true, true
					saveId()
				end,
			})
		end)
	end
	if not http then
		status.error, status.noHttp = "Executor sem request()", true
		show("Este executor não consegue falar com o site. O resto do script funciona normal.")
		return
	end

	local function try(fn, fallback)
		local ok, v = pcall(fn)
		if ok and v ~= nil then
			return v
		end
		return fallback
	end
	local function info(path)
		return try(function()
			local x = ReplicatedStorage.Shared
			for part in string.gmatch(path, "[^%.]+") do
				x = x[part]
			end
			return require(x)
		end, {})
	end
	local client = require(ReplicatedStorage.Packages.DataService).client
	local Units, Items, Worlds = info("Information.Units"), info("Information.Items"), info("Information.Worlds")
	local UnitStats, Raids, Passives = info("Modules.UnitStats"), info("Information.Raids"), info("Information.Passives")
	local Stars, SummonOdds, SummonConfig = info("Information.SummonStars"), info("Modules.SummonOdds"), info("Configs.SummonConfig")
	local ActiveBoosts, Boosts, EnemiesInfo = info("Modules.ActiveBoosts"), info("Information.Boosts"), info("Information.Enemies")
	local Ach = info("Modules.AchievementProgress")
	local svcRaids = require(ReplicatedStorage.Shared.Services.RaidsService)
	local svcTravel = require(ReplicatedStorage.Shared.Services.TravelService)
	local svcSummon = require(ReplicatedStorage.Shared.Services.SummonService)
	local svcUnits = require(ReplicatedStorage.Shared.Services.UnitsService)
	local svcCombat = require(ReplicatedStorage.Shared.Services.CombatService)
	local RANK = { Common = 1, Rare = 2, Epic = 3, Legendary = 4, Mythical = 5, Special = 6, Raid = 7, Secret = 8 }

	local frames, fps, fpsAt = 0, 60, os.clock()
	if env.CodexFpsConn then
		env.CodexFpsConn:Disconnect()
	end
	env.CodexFpsConn = game:GetService("RunService").Heartbeat:Connect(function()
		frames = frames + 1
	end)

	local function parseShort(text)
		local n, suffix = string.match(tostring(text or ""):gsub(",", ""), "([%d%.]+)%s*([KMBT]?)")
		return (tonumber(n) or 0) * (({ K = 1e3, M = 1e6, B = 1e9, T = 1e12 })[suffix or ""] or 1)
	end
	local function curveKey(u)
		return tostring(u.Name) .. (u.Shiny and "+" or "") .. (type(u.Passive) == "string" and ":" .. u.Passive or "")
	end

	local enemyDef = {}
	local function currentEnemy()
		if svcRaids:IsInRaid() then
			local id, hp, max = svcRaids:GetBossId(), svcRaids:GetBossHealth()
			local def = EnemiesInfo[id or ""] or {}
			if (hp or 0) > 0 then
				return { id = def.Model or id, name = def.DisplayName or id, hp = hp, maxHp = max or hp, boss = true, raid = true, shield = svcRaids:IsShielded() }
			end
		end
		local best
		for _, m in pairs(svcUnits:GetWorldUnits(player) or {}) do
			local e = svcCombat:GetEnemy(m)
			if typeof(e) == "Instance" then
				best = e
				break
			end
		end
		if not best then
			return false
		end
		local function val(name)
			local v = best:FindFirstChild(name)
			return v and v.Value
		end
		local def = enemyDef[best.Name]
		if def == nil then
			def = false
			for _, d in pairs(EnemiesInfo) do
				if d.Model == best.Name then
					def = d
					break
				end
			end
			enemyDef[best.Name] = def
		end
		return { id = def and def.Model or best.Name, name = val("DisplayName") or best.Name, hp = val("Health") or 0, maxHp = val("MaxHealth") or 0, boss = def and def.Boss == true or false }
	end

	local worldNames = {}
	for _, w in pairs(Worlds) do
		if type(w) == "table" and w.Id then
			worldNames[w.Id] = w.DisplayName or w.Id
		end
	end
	local dpsLabel
	local function pulse()
		local all = client:get({})
		local a, sp, f, mf = attackState(), spinState(), fusionState(), megaFusionState()
		local eq, dt, rf, mb = equipBestState(), dailyTicketState(), raidFarmState(), megaBrainState()
		local ds, ac, st, cr = dailySpinState(), achievementsState(), all.Stats or {}, craftState()
		local worldId = currentWorldId(svcTravel)
		if not (dpsLabel and dpsLabel.Parent) then
			dpsLabel = try(function() return player.PlayerGui.Game.ButtonsFrame.Menu.DPS.Amount end)
		end
		local raid = svcRaids:GetRaid()
		local pity = (all.SummonPity or {})[sp.star or ""]
		local boosts = {}
		for id, left in pairs(try(function() return ActiveBoosts.Read(all.Boosts) end, {})) do
			boosts[#boosts + 1] = { id = id, name = (Boosts[id] or {}).DisplayName or id, value = left }
		end
		local now = os.clock()
		if now - fpsAt > 1 then
			fps, frames, fpsAt = frames / (now - fpsAt), 0, now
		end
		local cfg = env.CodexMegaConfig
		return {
			v = 3, script = 2,
			account = { name = player.Name, displayName = player.DisplayName, id = player.UserId },
			world = { id = worldId, name = worldNames[worldId] or worldId },
			yen = all.Yen or 0, dps = parseShort(dpsLabel and dpsLabel.Text), fps = math.floor(fps + 0.5),
			fighting = try(function() return svcCombat:IsAnyFighting() == true end, false),
			enemy = try(currentEnemy, false),
			raidNow = {
				name = raid and raid.DisplayName, arena = raid and raid.Arena, phase = svcRaids:GetPhase(),
				seconds = math.floor(svcRaids:GetSecondsLeft()), inside = svcRaids:IsInRaid() == true,
				next = math.floor(1800 - (workspace:GetServerTimeNow() % 1800)),
			},
			storage = { used = svcSummon:GetUnitCount(), max = svcSummon:GetInventorySlots() },
			pity = pity and { star = sp.star, rarity = pity.Rarity, count = pity.Count } or false,
			boosts = boosts,
			stats = { kills = st.EnemiesDefeated, peakDps = st.PeakDps, yenEarned = st.YenEarned, raidWins = st.RaidWins, playTime = st.PlayTime, bestRoom = st.TrialBestRoom },
			light = cfg.light == true,
			features = {
				megaBrain = { on = mb.running == true, reason = mb.reason, parts = { attack = cfg.attack, spin = cfg.spin, fusion = cfg.fusion, autoEquip = cfg.autoEquip, dailyTicket = cfg.dailyTicket, dailySpin = cfg.dailySpin, achievements = cfg.achievements, raid = cfg.raid, craft = cfg.craft, click = cfg.click ~= false, coins = cfg.coins ~= false, journey = cfg.journey ~= false, boosts = cfg.boosts ~= false, quests = cfg.quests ~= false, trial = cfg.trial ~= false } },
				attack = { on = a.running == true, orders = a.orders, range = a.range, target = a.lastTarget, reason = a.error },
				spin = { on = sp.running == true, count = sp.count, star = sp.star, reason = sp.reason, last = sp.last },
				fusion = { on = f.running == true, target = f.targetUid, fused = f.fused, calls = f.calls, interval = f.interval, reason = f.reason },
				megaFusion = { on = mf.running == true, target = mf.targetUid, fused = mf.fused, calls = mf.calls, reason = mf.reason, mode = fusionMode(), rate = mf.rate, slots = player:GetAttribute("UnitEquipSlots") or 5 },
				autoEquip = { on = eq.running == true, equips = eq.equips, reason = eq.reason },
				dailyTicket = { on = dt.running == true, claims = dt.claims, secondsToClaim = try(function() return math.floor(svcRaids:GetSecondsToClaim()) end), reason = dt.reason },
				dailySpin = { on = ds.running == true, spins = ds.spins, seconds = math.floor(math.max(((all.DailySpin or {}).LastFree or 0) + 43200 - workspace:GetServerTimeNow(), 0)), total = (all.DailySpin or {}).Total, last = ds.last, reason = ds.reason },
				achievements = { on = ac.running == true, claimed = ac.claimed, last = ac.last, reason = ac.reason },
				raid = { on = rf.running == true, raidId = rf.raidId, busy = rf.busy == true, runs = rf.runs, reason = rf.reason },
				craft = { on = cr.running == true, made = cr.made, reason = cr.reason, last = cr.last, plan = cr.plan },
				antiAfk = { on = env.CodexAntiAfkConn ~= nil },
				journey = env.CodexJornada and env.CodexJornada.report(),
			},
		}
	end

	local unitCache, curves, curvesNew = {}, {}, false
	local function units()
		local all, equipped, list, seen, sig = client:get({}), {}, {}, {}, 0
		for _, uid in pairs(all.EquippedUnits or {}) do
			equipped[tostring(uid)] = true
		end
		local n = 0
		for uid, u in pairs(all.Units or {}) do
			if type(u) == "table" then
				local def, eq = Units[u.Name] or {}, equipped[tostring(uid)] == true
				local key = table.concat({ u.Level or 1, u.XP or 0, eq and 1 or 0, u.Locked and 1 or 0, u.CustomName or "" }, "|")
				local c = unitCache[uid]
				if not c or c.key ~= key then
					local level = UnitStats.GetLevel(u)
					local copy = table.clone(u)
					copy.Level = level + 1
					local need = UnitStats.GetXpNeeded(u)
					c = { key = key, data = {
						uid = tostring(uid), id = u.Name, name = (type(u.CustomName) == "string" and u.CustomName ~= "" and u.CustomName) or def.DisplayName or u.Name,
						rarity = def.Rarity or "Common", level = level, maxLevel = UnitStats.GetMaxLevel(u), xp = UnitStats.GetXp(u), xpNeeded = need < math.huge and need or 0,
						damage = UnitStats.GetAttack(u), base = baseAttack(u), nextDamage = UnitStats.GetAttack(copy), equipped = eq, shiny = u.Shiny == true, locked = u.Locked == true,
						passive = type(u.Passive) == "string" and ((Passives[u.Passive] or {}).DisplayName or u.Passive) or nil, obtained = u.Obtained, curve = curveKey(u),
					} }
					sig = sig + 1
					n = n + 1
					if n % 20 == 0 then
						task.wait()
					end
				end
				seen[uid] = c
				list[#list + 1] = c.data
				local ck = c.data.curve
				if (RANK[def.Rarity] or 1) >= 4 and not curves[ck] then
					local copy, dmg, xp = table.clone(u), {}, {}
					for l = 1, UnitStats.GetMaxLevel(u) do
						copy.Level = l
						dmg[l] = UnitStats.GetAttack(copy)
						local x = UnitStats.GetXpNeeded(u, l)
						xp[l] = x < math.huge and x or 0
					end
					curves[ck], curvesNew = { dmg = dmg, xp = xp }, true
					task.wait()
				end
			end
		end
		for uid in pairs(unitCache) do
			if not seen[uid] then
				sig = sig + 1
			end
		end
		unitCache = seen
		return list, sig > 0
	end
	local itemSig
	local function items()
		local have, list, sig = client:get({ "Items" }) or {}, {}, {}
		for id, def in pairs(Items) do
			list[#list + 1] = { id = id, name = def.DisplayName or id, description = def.Description or "", rarity = def.Rarity or "Common", order = def.LayoutOrder or 0, count = have[id] or 0, limit = def.ItemLimit }
		end
		for id, c in pairs(have) do
			sig[#sig + 1] = id .. "=" .. tostring(c)
		end
		table.sort(sig)
		sig = table.concat(sig, ",")
		local changed = sig ~= itemSig
		itemSig = sig
		return list, changed
	end
	local achSig
	local function achievements()
		local all, list, sig = client:get({}), {}, {}
		for _, a in ipairs(Ach.List or {}) do
			local now, goal = Ach.GetProgress(a, all)
			local claimed = Ach.IsClaimed(all, a.Id)
			list[#list + 1] = { id = a.Id, ladder = a.Ladder, tier = a.Tier, name = a.DisplayName, stat = a.Stat, world = a.World, now = now, goal = goal, claimed = claimed, hard = a.Difficulty, reward = a.Reward }
			sig[#sig + 1] = claimed and "1" or tostring(math.floor(now / goal * 50))
		end
		sig = table.concat(sig, ",")
		local changed = sig ~= achSig
		achSig = sig
		return list, changed
	end
	local function static()
		local stars, options, worlds, pityLimits = {}, { stars = {}, raids = {} }, {}, {}
		local all = client:get({})
		for key, star in pairs(Stars) do
			local chances = {}
			try(function()
				for _, o in pairs(SummonOdds.Compute(star, svcSummon:GetLuck(key) or 0)) do
					chances[#chances + 1] = { id = o.Id, name = (Units[o.Id] or {}).DisplayName, rarity = o.Rarity, chance = o.Chance }
				end
			end)
			local pity = (all.SummonPity or {})[key]
			stars[#stars + 1] = { id = key, name = star.DisplayName or key, price = star.Price or 0, chances = chances, pity = pity and { rarity = pity.Rarity, count = pity.Count } or nil }
			options.stars[#options.stars + 1] = { id = key, label = starLabelByKey[key] or key }
		end
		for id, label in pairs(raidLabelById) do
			local r = {}
			for _, x in pairs(Raids) do
				if x.Arena == id then
					r = x
				end
			end
			local boss = r.Boss and EnemiesInfo[r.Boss] or {}
			options.raids[#options.raids + 1] = { id = id, label = label, name = r.DisplayName, world = r.World, boss = boss.Model, bossName = boss.DisplayName, bossHealth = r.BossHealth, shard = r.Shard, shardsMin = r.ShardsMin, shardsMax = r.ShardsMax }
		end
		for _, w in pairs(Worlds) do
			if type(w) == "table" and w.Id and not w.Hidden and not w.Lobby then
				worlds[#worlds + 1] = { id = w.Id, name = w.DisplayName, price = w.Price or 0, order = w.Scale or 0, open = w.Starter == true or (all.DiscoveredWorlds or {})[w.Id] == true }
			end
		end
		for _, step in ipairs(SummonConfig.PityLadder or {}) do
			pityLimits[step.Rarity] = step.Limit
		end
		local wheel = {}
		for i, r in ipairs(info("Information.DailySpin")) do
			wheel[i] = { id = r.Id or r.Type, kind = r.Type, amount = r.Amount or 1, weight = r.Weight }
		end
		return { stars = stars, options = options, worlds = worlds, pityLimits = pityLimits, wheel = wheel }
	end

	local LIGHT = { Performance = true, HDEffects = false, OtherFX = false, OwnFX = false, HideOtherFighters = true }
	local function setLight(on)
		local cfg = env.CodexMegaConfig
		local settings = client:get({ "Settings" }) or {}
		local svc = require(ReplicatedStorage.Shared.Services.SettingsService)
		if on and not cfg.lightPrev then
			cfg.lightPrev = {}
			for k in pairs(LIGHT) do
				cfg.lightPrev[k] = settings[k]
			end
		end
		for k, v in pairs(on and LIGHT or cfg.lightPrev or {}) do
			if settings[k] ~= v then
				svc:Change({ "Settings", k }, v)
				task.wait(0.6)
			end
		end
		if not on then
			cfg.lightPrev = nil
		end
		cfg.light = on
		saveMegaConfig()
	end

	local function apply(cmd)
		local toggles = {
			attack = attackToggle, spin = spinToggle, fusion = fusionToggle,
			autoEquip = equipBestToggle, dailyTicket = dailyTicketToggle, raid = raidToggle,
		}
		local single = { fusion = { startFusion, stopFusion } }
		local t, v = cmd.type, cmd.value
		if t == "raidGo" then
			assert(raidLabelById[v], "raid desconhecida")
			if raidFarmState().busy then
				error("Espere a raid de agora terminar", 0)
			end
			raidFarmState().raidId = v
			pcall(function() raidDropdown:Set(raidLabelById[v]) end)
			env.CodexMegaConfig.raid, env.CodexMegaConfig.raidPicked = true, true
			saveMegaConfig()
			t, v = "raid", true
		end
		if t == "megaBrain" then
			assert(type(v) == "boolean", "valor inválido")
			pcall(function() megaToggle:Set(v, true) end)
			rememberMega(v)
			if v then startMegaBrain() else stopMegaBrain() end
		elseif MEGA_PARTS[t] then
			assert(type(v) == "boolean", "valor inválido")
			if megaBrainState().running then
				env.CodexMegaConfig[t] = v
				saveMegaConfig()
				MEGA_PARTS[t][v and 1 or 2]()
			else
				pcall(function() toggles[t]:Set(v, true) end)
				local part = single[t] or MEGA_PARTS[t]
				if t == "spin" and v then
					startSpin()
				else
					part[v and 1 or 2]()
				end
			end
		elseif t == "click" or t == "coins" or t == "journey" or t == "boosts" or t == "quests" or t == "trial" then
			assert(type(v) == "boolean", "valor inválido")
			env.CodexMegaConfig[t] = v
			saveMegaConfig()
			pcall(function() env.CodexPartToggles[t]:Set(v, true) end)
		elseif t == "light" then
			setLight(v == true)
		elseif t == "star" then
			assert(starLabelByKey[v], "estrela desconhecida")
			pcall(function() starDropdown:Set(starLabelByKey[v]) end)
			selectedStarKey = v
			env.CodexCombatSelectedStar = v
			spinState().star = v
		elseif t == "raidChoice" then
			assert(raidLabelById[v], "raid desconhecida")
			pcall(function() raidDropdown:Set(raidLabelById[v]) end)
			raidFarmState().raidId = v
			env.CodexMegaConfig.raidPicked = true
			saveMegaConfig()
		elseif t == "range" then
			local n = math.clamp(math.floor(tonumber(v) or 40), 5, 100)
			attackState().range = n
			env.CodexMegaConfig.range = n
			saveMegaConfig()
			pcall(function() rangeSlider:Set(n, true) end)
		elseif t == "fusionInterval" then
			local n = math.clamp(math.floor(tonumber(v) or 5), 1, 60)
			fusionState().interval = n
			pcall(function() fusionIntervalSlider:Set(n, true) end)
		elseif t == "fusionMode" then
			setFusionMode(v)
			pcall(function() fusionModeDropdown:Set(FUSION_LABEL[v]) end)
		elseif t == "equipBest" then
			callEquipBest(true)
		elseif t == "claimTicket" then
			claimDailyTicketOnce(true)
		else
			error("comando desconhecido", 0)
		end
	end

	local function proof()
		local list, out = {}, {}
		for uid, u in pairs(client:get({ "Units" }) or {}) do
			if type(u) == "table" and type(u.Obtained) == "number" then
				list[#list + 1] = { uid = tostring(uid), t = u.Obtained, rank = (u.Locked and 100 or 0) + (RANK[(Units[u.Name] or {}).Rarity] or 0) }
			end
		end
		table.sort(list, function(a, b)
			if a.rank ~= b.rank then
				return a.rank > b.rank
			end
			return a.t < b.t
		end)
		for i = 1, math.min(12, #list) do
			out[i] = { list[i].uid, list[i].t }
		end
		return out
	end
	local function useConfig(c)
		if type(c) ~= "table" or type(c.data) ~= "table" or (tonumber(c.at) or 0) <= (env.CodexMegaConfig.at or 0) then
			return
		end
		local cfg = env.CodexMegaConfig
		local wasLight = cfg.light == true
		for _, k in ipairs(CLOUD) do
			if c.data[k] ~= nil then
				cfg[k] = c.data[k]
			end
		end
		if cfg.raidPicked and raidLabelById[cfg.raidId] then
			raidFarmState().raidId = cfg.raidId
			pcall(function() raidDropdown:Set(raidLabelById[cfg.raidId]) end)
		end
		attackState().range = cfg.range or attackState().range
		pcall(function() fusionModeDropdown:Set(FUSION_LABEL[fusionMode()]) end)
		for k, handle in pairs(env.CodexPartToggles or {}) do
			pcall(function() handle:Set(cfg[k] ~= false, true) end)
		end
		env.CodexCloudReset()
		saveMegaConfig()
		cfg.at = c.at
		saveMegaConfig()
		if (cfg.light == true) ~= wasLight then
			task.spawn(pcall, setLight, cfg.light == true)
		end
		local running = megaBrainState().running
		if cfg.ligado == false and running and cfg.sempre ~= true then
			pcall(function() megaToggle:Set(false, true) end)
			stopMegaBrain()
		elseif cfg.ligado == true or running then
			pcall(function() megaToggle:Set(true, true) end)
			startMegaBrain()
		end
		say("Ajustes da conta carregados", "Está tudo como você deixou no outro aparelho.", 8)
	end

	local sentCfg, refused = 0, 0
	local sentAt, need, watching = {}, { units = true, items = true, achievements = true, static = true }, false
	local dirty = { units = false, items = false, achievements = false }
	local function due(k, seconds)
		return need[k] or os.clock() - (sentAt[k] or -1e9) >= seconds
	end
	local function send(url, body)
		return http({ Url = url .. "/api/agent/sync", Method = "POST", Headers = { ["Content-Type"] = "application/json", ["Authorization"] = "Bearer " .. id.key }, Body = body })
	end
	task.spawn(function()
		while env.CodexPainelGen == gen do
			if id.on == false or status.taken then
				if id.on == false then
					status.ok = false
					show("Desligado. Nada está sendo enviado.")
				elseif os.clock() > (status.retryAt or math.huge) then
					status.taken, status.retryAt = nil, nil
				end
				task.wait(1)
				continue
			end
			status.wake = nil
			local ok, err = pcall(function()
				local t0 = os.clock()
				local body = { pulse = pulse(), parts = {}, acks = acks, news = env.CodexNews or {}, join = not (id.joined and status.vault) and id.code or nil }
				if not (id.joined and status.vault) then
					body.proof = proof()
				end
				local cfgAt = env.CodexMegaConfig.at or 0
				body.cfgAt = cfgAt
				if not status.hello then
					body.hello = true
				end
				if cfgAt > 0 and cfgAt ~= sentCfg then
					body.cfg = cloudConfig()
				end
				local sentNews, took = #body.news, {}
				status.pulseMs = (os.clock() - t0) * 1000
				for _, part in ipairs({ { "units", units, watching and 8 or 60 }, { "items", items, watching and 6 or 60 }, { "achievements", achievements, watching and 30 or 180 } }) do
					local k = part[1]
					if due(k, part[3]) then
						task.wait()
						local list, changed = part[2]()
						sentAt[k] = os.clock()
						if changed or need[k] or dirty[k] then
							body.parts[k] = list
							took[#took + 1] = k
						end
					end
				end
				if curvesNew then
					body.parts.curves = curves
				end
				if due("static", 900) then
					task.wait()
					for k, v in pairs(static()) do
						body.parts[k] = v
					end
					body.parts.curves = curves
					took[#took + 1], sentAt.static = "static", os.clock()
				end
				task.wait()
				local text = HttpService:JSONEncode(body)
				status.bytes, status.parts = #text, table.concat(took, ",")
				task.wait()
				local res = send(PANEL_URL, text)
				if env.CodexPainelEspelho then
					pcall(send, env.CodexPainelEspelho, text)
				end
				if not (res and res.StatusCode == 200) then
					for _, k in ipairs(took) do
						dirty[k] = true
					end
					local code = res and res.StatusCode
					if code == 401 and id.joined and id.code then
						id.joined = nil
						saveId()
					elseif code == 409 then
						refused = refused + 1
						status.taken, status.retryAt = true, os.clock() + (refused <= 3 and 60 or 1800)
						show("Este nick já tem painel e ele ainda não reconheceu esta conta. Tento de novo sozinho; se preferir, digite a senha no campo abaixo.")
						if refused == 1 then
							say("Conferindo sua conta", "Este nick já tem painel. Se não conectar sozinho, digite a senha na aba Painel.", 12)
						end
					elseif code == 429 then
						status.wait = 300
					end
					error("HTTP " .. tostring(res and res.StatusCode), 0)
				end
				local reply = HttpService:JSONDecode(res.Body)
				status.fails, status.vault, refused = 0, true, 0
				local back = type(reply.password) == "string" and reply.password or nil
				if back then
					id.code, id.joined = back, true
					saveId()
					say("Aparelho reconhecido", "Esta conta já tinha painel. Senha e ajustes vieram junto.", 10)
				end
				if body.cfg then
					sentCfg = cfgAt
				end
				if not status.hello then
					status.hello = true
					task.spawn(pcall, useConfig, reply.config)
				end
				if not id.joined then
					id.joined = true
					saveId()
					if id.code then
						local copied = copyLink()
						say("Seu painel está pronto", "Nick " .. nick .. ", senha " .. id.code .. ". " .. (copied and "O link já foi copiado: é só colar no navegador." or "Entre em " .. site .. "."), 25)
					end
				end
				acks, need, curvesNew = {}, {}, false
				for _, k in ipairs(took) do
					dirty[k] = false
				end
				for _ = 1, sentNews do
					table.remove(env.CodexNews, 1)
				end
				status.ok, status.error, status.sent = true, nil, status.sent + 1
				status.interval = math.clamp(tonumber(reply.interval) or 5, 2, 60)
				watching = reply.watched == true
				for _, k in ipairs(reply.need or {}) do
					need[k] = true
				end
				for _, cmd in ipairs(reply.commands or {}) do
					if env.CodexPainelGen == gen and not applied[cmd.id] then
						applied[cmd.id] = true
						local done, why = pcall(apply, cmd)
						logEvent("painel:" .. tostring(cmd.type), cmd.value)
						acks[#acks + 1] = { id = cmd.id, ok = done, message = done and "" or tostring(why) }
					end
				end
			end)
			if ok then
				show("Ligado, enviando os dados desta conta.")
			else
				status.ok, status.error, status.fails = false, tostring(err), (status.fails or 0) + 1
				if not status.taken then
					show("Sem conexão com o site. Tentando de novo.")
				end
			end
			local pause = #acks > 0 and 0.4 or next(need) and 1 or status.interval or 5
			if not ok then
				pause = status.wait or math.min(60, 4 * 2 ^ math.min(status.fails, 4))
				status.wait = nil
			end
			local untilT = os.clock() + pause
			repeat
				task.wait(math.min(1, math.max(0, untilT - os.clock())))
			until os.clock() >= untilT or status.wake or env.CodexPainelGen ~= gen
		end
	end)
end)()

return true
