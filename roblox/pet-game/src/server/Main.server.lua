local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local HttpService = game:GetService("HttpService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config)
local DataService = require(script.Parent.DataService)
local CoinService = require(script.Parent.CoinService)
local PetService = require(script.Parent.PetService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local HatchResult = Remotes.HatchResult
local Buy = Remotes.Buy
local Notify = Remotes.Notify

local doubleCache = {}
local hatching = {}

local function hasDouble(player)
	if Config.DoubleCoinsPassId == 0 then
		return false
	end
	local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, Config.DoubleCoinsPassId)
	return ok and owns
end

local function syncCoins(player, data)
	local stats = player:FindFirstChild("leaderstats")
	if stats then
		stats.Coins.Value = data.Coins
	end
end

local function addCoins(player, amount)
	local data = DataService.Get(player)
	if not data then
		return
	end
	if doubleCache[player] then
		amount *= 2
	end
	data.Coins += amount
	data.TotalCoins += amount
	syncCoins(player, data)
end

local function applySpeed(player, data)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = 16 + data.SpeedLevel * 4
	end
end

local function rollPet(egg)
	local total = 0
	for _, pet in ipairs(egg.Pets) do
		total += pet.Chance
	end
	local r = math.random() * total
	for _, pet in ipairs(egg.Pets) do
		r -= pet.Chance
		if r <= 0 then
			return pet
		end
	end
	return egg.Pets[1]
end

local function hatch(player, eggName)
	if hatching[player] then
		return
	end
	local data = DataService.Get(player)
	local egg = Config.Eggs[eggName]
	if not data or not egg then
		return
	end
	if data.FreeEggs > 0 then
		data.FreeEggs -= 1
	elseif data.Coins >= egg.Cost then
		data.Coins -= egg.Cost
		syncCoins(player, data)
	else
		Notify:FireClient(player, "Need " .. egg.Cost .. " coins")
		return
	end
	hatching[player] = true
	local pet = rollPet(egg)
	table.insert(data.Pets, { Id = HttpService:GenerateGUID(false), Name = pet.Name })
	HatchResult:FireClient(player, pet.Name, pet.Rarity)
	PetService.Refresh(player, data)
	task.delay(1.5, function()
		hatching[player] = nil
	end)
end

Buy.OnServerInvoke = function(player, item)
	local data = DataService.Get(player)
	if not data then
		return false, "No data"
	end
	if item == "SecondSlot" then
		if data.MaxEquipped >= 2 then
			return false, "Already owned"
		end
		if data.Coins < Config.Shop.SecondSlot.Cost then
			return false, "Not enough coins"
		end
		data.Coins -= Config.Shop.SecondSlot.Cost
		data.MaxEquipped = 2
		PetService.Refresh(player, data)
	elseif item == "Speed" then
		if data.SpeedLevel >= Config.Shop.Speed.MaxLevel then
			return false, "Maxed out"
		end
		if data.Coins < Config.Shop.Speed.Cost then
			return false, "Not enough coins"
		end
		data.Coins -= Config.Shop.Speed.Cost
		data.SpeedLevel += 1
		applySpeed(player, data)
	else
		return false, "Unknown item"
	end
	syncCoins(player, data)
	return true
end

Players.PlayerAdded:Connect(function(player)
	local data = DataService.Load(player)
	if not data then
		return
	end

	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local coins = Instance.new("IntValue")
	coins.Name = "Coins"
	coins.Value = data.Coins
	coins.Parent = stats
	stats.Parent = player

	if os.time() - data.LastDaily >= 86400 then
		data.LastDaily = os.time()
		data.FreeEggs += 1
		task.delay(3, function()
			Notify:FireClient(player, "Daily reward: 1 free egg! Go hatch it.")
		end)
	end

	doubleCache[player] = hasDouble(player)

	local function onCharacter()
		task.wait(0.5)
		applySpeed(player, data)
		PetService.Refresh(player, data)
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter()
	end
end)

Players.PlayerRemoving:Connect(function(player)
	PetService.Clear(player)
	doubleCache[player] = nil
	hatching[player] = nil
	DataService.Release(player)
end)

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
	if purchased and passId == Config.DoubleCoinsPassId then
		doubleCache[player] = true
	end
end)

local eggStand = Workspace:WaitForChild("EggStand")
local prompt = Instance.new("ProximityPrompt")
prompt.ActionText = "Hatch (" .. Config.Eggs.Basic.Cost .. " coins)"
prompt.ObjectText = "Basic Egg"
prompt.HoldDuration = 0
prompt.Parent = eggStand
prompt.Triggered:Connect(function(player)
	hatch(player, "Basic")
end)

CoinService.Start(addCoins)
PetService.Start()
