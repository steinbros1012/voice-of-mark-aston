local DataStoreService = game:GetService("DataStoreService")

local store = DataStoreService:GetDataStore("PetGame_v1")
local DataService = {}
local cache = {}

local DEFAULT = {
	Coins = 0,
	TotalCoins = 0,
	Pets = {},
	MaxEquipped = 1,
	SpeedLevel = 0,
	FreeEggs = 0,
	LastDaily = 0,
}

local function deepCopy(t)
	local c = {}
	for k, v in pairs(t) do
		c[k] = type(v) == "table" and deepCopy(v) or v
	end
	return c
end

local function retry(fn, tries)
	for i = 1, tries do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		warn("DataStore attempt " .. i .. " failed: " .. tostring(result))
		task.wait(2 ^ i)
	end
	return false
end

function DataService.Load(player)
	local key = "Player_" .. player.UserId
	local ok, saved = retry(function()
		return store:GetAsync(key)
	end, 3)
	if not ok then
		player:Kick("Data failed to load, please rejoin.")
		return nil
	end
	local data = deepCopy(DEFAULT)
	if saved then
		for k, v in pairs(saved) do
			data[k] = v
		end
	end
	cache[player] = data
	return data
end

function DataService.Get(player)
	return cache[player]
end

function DataService.Save(player)
	local data = cache[player]
	if not data then
		return
	end
	local key = "Player_" .. player.UserId
	retry(function()
		store:SetAsync(key, data)
	end, 3)
end

function DataService.Release(player)
	DataService.Save(player)
	cache[player] = nil
end

task.spawn(function()
	while true do
		task.wait(60)
		for player in pairs(cache) do
			DataService.Save(player)
		end
	end
end)

game:BindToClose(function()
	for player in pairs(cache) do
		DataService.Save(player)
	end
end)

return DataService
