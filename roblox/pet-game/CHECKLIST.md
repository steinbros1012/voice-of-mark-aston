# Pet Game v1 — Build Checklist

One field, one egg, eight pets, one shop, one leaderboard, one daily hook. Nothing else.

**The rule:** if an idea is not on this page, it goes in the "v2" list at the bottom. You do not build it.

---

## 1. Studio setup (30 min)

1. New Baseplate place. Rename it.
2. **Game Settings → Security → Enable Studio Access to API Services** (DataStores will not work without this).
3. Build the world. Three anchored Parts in `Workspace`, named exactly:
   - `CoinField` — a flat part, around 200 x 1 x 200. Coins spawn on top of it.
   - `EggStand` — any part, around 4 x 6 x 4. Players walk up and press E.
   - `LeaderboardPart` — a wall, around 12 x 8 x 1. Add a `SurfaceGui` inside it, and inside that a `TextLabel` named `List` (size 1,0,1,0, TextScaled on, TextYAlignment Top).
4. In `ReplicatedStorage` create:
   - `ModuleScript` named `Config`
   - `Folder` named `Remotes` containing: `RemoteEvent` `HatchResult`, `RemoteFunction` `Buy`, `RemoteEvent` `Notify`
   - `Folder` named `Pets` containing 8 `Model`s named exactly: `Dog`, `Cat`, `Bunny`, `Fox`, `Panda`, `Dragon`, `Unicorn`, `Phoenix`. For v1 each one is a Model with a single 2x2x2 sphere Part in a different color, with that Part set as the Model's `PrimaryPart`. Swap in real models later.
5. In `ServerScriptService` create: `ModuleScript` `DataService`, `ModuleScript` `CoinService`, `ModuleScript` `PetService`, `Script` `Main`, `Script` `Leaderboard`.
6. In `StarterPlayer → StarterPlayerScripts` create: `LocalScript` `HUD`.

Final tree:

```
ReplicatedStorage
  Config (ModuleScript)
  Remotes (Folder)
    HatchResult (RemoteEvent)
    Buy (RemoteFunction)
    Notify (RemoteEvent)
  Pets (Folder)
    Dog, Cat, Bunny, Fox, Panda, Dragon, Unicorn, Phoenix (Models)
ServerScriptService
  DataService, CoinService, PetService (ModuleScripts)
  Main, Leaderboard (Scripts)
StarterPlayer/StarterPlayerScripts
  HUD (LocalScript)
Workspace
  CoinField, EggStand, LeaderboardPart (Parts)
```

---

## 2. Data shape

One table per player, saved as one DataStore key.

```lua
{
  Coins = 0,          -- spendable
  TotalCoins = 0,     -- lifetime, drives the leaderboard
  Pets = {            -- everything they own
    { Id = "guid", Name = "Dog" },
  },
  MaxEquipped = 1,    -- 1, or 2 after buying the slot
  SpeedLevel = 0,     -- 0 to 3
  FreeEggs = 0,       -- from the daily reward
  LastDaily = 0,      -- os.time() of last daily claim
}
```

**v1 decision:** there is no inventory UI. The game auto-equips your strongest pets up to `MaxEquipped`. That cuts a whole screen of UI work. Inventory goes in v2.

---

## 3. Rarity table

| Pet | Rarity | Chance | Power (coin multiplier) |
|---|---|---|---|
| Dog | Common | 30% | 1x |
| Cat | Common | 25% | 1x |
| Bunny | Common | 20% | 1x |
| Fox | Rare | 10% | 2x |
| Panda | Rare | 8% | 2x |
| Dragon | Epic | 4% | 4x |
| Unicorn | Legendary | 2.5% | 8x |
| Phoenix | Mythic | 0.5% | 20x |

Egg costs 100 coins. A coin is worth 5. A new player with no pet picks up coins by walking into them, so the first egg takes 20 coins of running around. That is about two minutes, which is the right length for a first hatch.

---

## 4. Scripts

Copy each one into the matching object. They are complete.

### ReplicatedStorage / Config (ModuleScript)

```lua
local Config = {}

Config.Rarities = {
	Common    = { Color = Color3.fromRGB(180, 180, 180), Power = 1 },
	Rare      = { Color = Color3.fromRGB(80, 160, 255),  Power = 2 },
	Epic      = { Color = Color3.fromRGB(170, 80, 255),  Power = 4 },
	Legendary = { Color = Color3.fromRGB(255, 180, 0),   Power = 8 },
	Mythic    = { Color = Color3.fromRGB(255, 60, 120),  Power = 20 },
}

Config.Eggs = {
	Basic = {
		Cost = 100,
		Pets = {
			{ Name = "Dog",     Rarity = "Common",    Chance = 30 },
			{ Name = "Cat",     Rarity = "Common",    Chance = 25 },
			{ Name = "Bunny",   Rarity = "Common",    Chance = 20 },
			{ Name = "Fox",     Rarity = "Rare",      Chance = 10 },
			{ Name = "Panda",   Rarity = "Rare",      Chance = 8 },
			{ Name = "Dragon",  Rarity = "Epic",      Chance = 4 },
			{ Name = "Unicorn", Rarity = "Legendary", Chance = 2.5 },
			{ Name = "Phoenix", Rarity = "Mythic",    Chance = 0.5 },
		},
	},
}

Config.Shop = {
	SecondSlot = { Cost = 500 },
	Speed = { Cost = 250, MaxLevel = 3 },
}

Config.CoinValue = 5
Config.MaxCoins = 40
Config.CoinRespawn = 2
Config.PetCollectRadius = 12
Config.DoubleCoinsPassId = 0 -- paste your gamepass id here once you make it

function Config.PetInfo(name)
	for _, egg in pairs(Config.Eggs) do
		for _, pet in ipairs(egg.Pets) do
			if pet.Name == name then
				return pet
			end
		end
	end
end

function Config.PetPower(name)
	local info = Config.PetInfo(name)
	return info and Config.Rarities[info.Rarity].Power or 1
end

return Config
```

### ServerScriptService / DataService (ModuleScript)

```lua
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
```

### ServerScriptService / CoinService (ModuleScript)

```lua
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local Config = require(game.ReplicatedStorage.Config)

local CoinService = {}
local field = Workspace:WaitForChild("CoinField")
local folder = Instance.new("Folder")
folder.Name = "Coins"
folder.Parent = Workspace

local onCollect

local function spawnCoin()
	local size = field.Size
	local pos = field.Position + Vector3.new(
		(math.random() - 0.5) * size.X,
		size.Y / 2 + 2,
		(math.random() - 0.5) * size.Z
	)
	local coin = Instance.new("Part")
	coin.Name = "Coin"
	coin.Shape = Enum.PartType.Cylinder
	coin.Size = Vector3.new(0.4, 2, 2)
	coin.Color = Color3.fromRGB(255, 200, 0)
	coin.Material = Enum.Material.Neon
	coin.Anchored = true
	coin.CanCollide = false
	coin.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90))
	coin.Touched:Connect(function(hit)
		local player = Players:GetPlayerFromCharacter(hit.Parent)
		if player and coin.Parent then
			CoinService.Collect(player, coin)
		end
	end)
	coin.Parent = folder
end

function CoinService.Collect(player, coin, multiplier)
	if not coin.Parent then
		return
	end
	coin:Destroy()
	onCollect(player, Config.CoinValue * (multiplier or 1))
end

function CoinService.GetCoins()
	return folder:GetChildren()
end

function CoinService.Start(callback)
	onCollect = callback
	task.spawn(function()
		while true do
			if #folder:GetChildren() < Config.MaxCoins then
				spawnCoin()
			end
			task.wait(Config.CoinRespawn)
		end
	end)
end

return CoinService
```

### ServerScriptService / PetService (ModuleScript)

Pets are physics-driven with AlignPosition and owned by the player's client, so they move smoothly without any per-frame server code.

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Config = require(ReplicatedStorage.Config)
local CoinService = require(script.Parent.CoinService)

local PetService = {}
local petModels = ReplicatedStorage:WaitForChild("Pets")
local active = {}

local petFolder = Instance.new("Folder")
petFolder.Name = "ActivePets"
petFolder.Parent = Workspace

local OFFSETS = { Vector3.new(-4, 0, 3), Vector3.new(4, 0, 3) }

local function attach(player, petName, index)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	local template = petModels:FindFirstChild(petName)
	if not template or not template.PrimaryPart then
		warn("Pet model missing or has no PrimaryPart: " .. petName)
		return nil
	end

	local pet = template:Clone()
	local primary = pet.PrimaryPart
	for _, part in ipairs(pet:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.Massless = true
			part.Anchored = false
		end
	end
	pet:SetAttribute("Power", Config.PetPower(petName))

	local offset = OFFSETS[index] or Vector3.new(0, 0, 4)

	local target = Instance.new("Attachment")
	target.Name = "PetTarget" .. index
	target.Position = offset
	target.Parent = root

	local source = Instance.new("Attachment")
	source.Parent = primary

	local ap = Instance.new("AlignPosition")
	ap.Attachment0 = source
	ap.Attachment1 = target
	ap.MaxForce = 1e5
	ap.Responsiveness = 20
	ap.Parent = primary

	local ao = Instance.new("AlignOrientation")
	ao.Attachment0 = source
	ao.Attachment1 = target
	ao.Responsiveness = 20
	ao.Parent = primary

	pet:PivotTo(root.CFrame * CFrame.new(offset))
	pet.Parent = petFolder
	primary:SetNetworkOwner(player)
	return pet
end

function PetService.Clear(player)
	for _, pet in ipairs(active[player] or {}) do
		pet:Destroy()
	end
	active[player] = nil
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if root then
		for _, child in ipairs(root:GetChildren()) do
			if child.Name:match("^PetTarget") then
				child:Destroy()
			end
		end
	end
end

-- auto-equip the strongest pets up to MaxEquipped
function PetService.Refresh(player, data)
	PetService.Clear(player)
	local owned = table.clone(data.Pets)
	table.sort(owned, function(a, b)
		return Config.PetPower(a.Name) > Config.PetPower(b.Name)
	end)
	active[player] = {}
	for i = 1, math.min(data.MaxEquipped, #owned) do
		local pet = attach(player, owned[i].Name, i)
		if pet then
			table.insert(active[player], pet)
		end
	end
end

-- pets pick up nearby coins
function PetService.Start()
	task.spawn(function()
		while true do
			task.wait(0.5)
			local coins = CoinService.GetCoins()
			for player, pets in pairs(active) do
				for _, pet in ipairs(pets) do
					local primary = pet.PrimaryPart
					if primary then
						for _, coin in ipairs(coins) do
							if coin.Parent and (coin.Position - primary.Position).Magnitude <= Config.PetCollectRadius then
								CoinService.Collect(player, coin, pet:GetAttribute("Power"))
								break
							end
						end
					end
				end
			end
		end
	end)
end

return PetService
```

### ServerScriptService / Main (Script)

```lua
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
```

### ServerScriptService / Leaderboard (Script)

```lua
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local DataService = require(script.Parent.DataService)

local ordered = DataStoreService:GetOrderedDataStore("TotalCoins_v1")
local board = Workspace:WaitForChild("LeaderboardPart"):WaitForChild("SurfaceGui"):WaitForChild("List")

while true do
	for _, player in ipairs(Players:GetPlayers()) do
		local data = DataService.Get(player)
		if data then
			pcall(function()
				ordered:SetAsync(tostring(player.UserId), data.TotalCoins)
			end)
		end
	end
	local ok, pages = pcall(function()
		return ordered:GetSortedAsync(false, 10)
	end)
	if ok then
		local lines = {}
		for i, entry in ipairs(pages:GetCurrentPage()) do
			local name = "?"
			pcall(function()
				name = Players:GetNameFromUserIdAsync(tonumber(entry.key))
			end)
			table.insert(lines, i .. ". " .. name .. "  " .. entry.value)
		end
		board.Text = table.concat(lines, "\n")
	end
	task.wait(60)
end
```

### StarterPlayerScripts / HUD (LocalScript)

Builds the whole UI in code so there is nothing to assemble in Studio. Coins show in the default player list via leaderstats.

```lua
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local MarketplaceService = game:GetService("MarketplaceService")
local Config = require(ReplicatedStorage.Config)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer
local gui = Instance.new("ScreenGui")
gui.Name = "HUD"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

-- hatch popup
local hatchFrame = Instance.new("Frame")
hatchFrame.Size = UDim2.fromScale(0.3, 0.2)
hatchFrame.Position = UDim2.fromScale(0.35, 0.4)
hatchFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
hatchFrame.Visible = false
hatchFrame.Parent = gui
Instance.new("UICorner", hatchFrame)

local hatchLabel = Instance.new("TextLabel")
hatchLabel.Size = UDim2.fromScale(1, 1)
hatchLabel.BackgroundTransparency = 1
hatchLabel.TextScaled = true
hatchLabel.Font = Enum.Font.FredokaOne
hatchLabel.TextColor3 = Color3.new(1, 1, 1)
hatchLabel.Parent = hatchFrame

Remotes.HatchResult.OnClientEvent:Connect(function(petName, rarity)
	hatchFrame.Visible = true
	hatchFrame.Size = UDim2.fromScale(0.3, 0.2)
	hatchLabel.TextColor3 = Color3.new(1, 1, 1)
	hatchLabel.Text = "Hatching..."
	for i = 1, 8 do
		hatchFrame.Rotation = (i % 2 == 0) and 5 or -5
		task.wait(0.1)
	end
	hatchFrame.Rotation = 0
	hatchLabel.Text = rarity:upper() .. "\n" .. petName
	hatchLabel.TextColor3 = Config.Rarities[rarity].Color
	hatchFrame.Size = UDim2.fromScale(0.1, 0.1)
	TweenService:Create(hatchFrame, TweenInfo.new(0.3, Enum.EasingStyle.Back), {
		Size = UDim2.fromScale(0.3, 0.2),
	}):Play()
	task.wait(2)
	hatchFrame.Visible = false
end)

-- toast
local toast = Instance.new("TextLabel")
toast.Size = UDim2.fromScale(0.4, 0.06)
toast.Position = UDim2.fromScale(0.3, 0.1)
toast.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
toast.TextColor3 = Color3.new(1, 1, 1)
toast.TextScaled = true
toast.Font = Enum.Font.FredokaOne
toast.Visible = false
toast.Parent = gui
Instance.new("UICorner", toast)

local function showToast(msg)
	toast.Text = msg
	toast.Visible = true
	task.delay(3, function()
		if toast.Text == msg then
			toast.Visible = false
		end
	end)
end

Remotes.Notify.OnClientEvent:Connect(showToast)

-- shop
local shop = Instance.new("Frame")
shop.Size = UDim2.fromScale(0.2, 0.25)
shop.Position = UDim2.fromScale(0.01, 0.4)
shop.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
shop.Parent = gui
Instance.new("UICorner", shop)
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 6)
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.VerticalAlignment = Enum.VerticalAlignment.Center
layout.Parent = shop

local function button(text, onClick)
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromScale(0.9, 0.28)
	b.Text = text
	b.TextScaled = true
	b.Font = Enum.Font.FredokaOne
	b.BackgroundColor3 = Color3.fromRGB(60, 180, 90)
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Parent = shop
	Instance.new("UICorner", b)
	b.MouseButton1Click:Connect(onClick)
end

local function buy(item)
	local ok, err = Remotes.Buy:InvokeServer(item)
	showToast(ok and "Purchased!" or err)
end

button("2nd Pet Slot (" .. Config.Shop.SecondSlot.Cost .. ")", function()
	buy("SecondSlot")
end)
button("Speed +1 (" .. Config.Shop.Speed.Cost .. ")", function()
	buy("Speed")
end)
button("2x Coins Pass", function()
	if Config.DoubleCoinsPassId ~= 0 then
		MarketplaceService:PromptGamePassPurchase(player, Config.DoubleCoinsPassId)
	end
end)
```

---

## 5. Build order

Check each one off. Do not skip ahead.

**Day 1 — Skeleton**
- [ ] Studio setup from section 1, all objects named exactly.
- [ ] Paste Config, DataService, Main. Comment out the last two lines of Main (`CoinService.Start` / `PetService.Start`) and the egg prompt block for now.
- [ ] Play. You should see a Coins stat in the player list. Stop, play again. It should still be there. Data works.

**Day 2 — Coins**
- [ ] Paste CoinService. Uncomment `CoinService.Start(addCoins)`.
- [ ] Play. Coins spawn on the field, you walk into them, the number goes up.
- [ ] Tune `MaxCoins` and `CoinRespawn` until the field feels alive but not cluttered.

**Day 3 — Pets**
- [ ] Make the 8 placeholder pet models (colored spheres, PrimaryPart set).
- [ ] Paste PetService. Uncomment `PetService.Start()` and the egg prompt block.
- [ ] Play. Collect 100 coins, press E at the stand, a sphere follows you and grabs coins.
- [ ] Hatch ten times. Confirm rarities feel right and the Mythic actually shows up eventually (you can set Phoenix to 50% temporarily to test it).

**Day 4 — Feel**
- [ ] Paste HUD. Hatch popup, toast, shop buttons all work.
- [ ] Buy the second slot. Two pets follow you.
- [ ] Buy speed. You move faster.
- [ ] Set `LastDaily` to 0 in a test and confirm the free egg fires.

**Day 5 — Publish**
- [ ] Paste Leaderboard. Confirm names appear on the wall.
- [ ] Create the 2x Coins gamepass on the Roblox site, paste its id into Config.
- [ ] Test → Clients and Servers with 2 players. Confirm each sees the other's pets.
- [ ] Take a screenshot for the thumbnail. Write a one-line description. Publish as public.

**Day 6 and 7 — Watch**
- [ ] Get 3 to 5 friends in. Watch, do not explain. Write down where they get confused.
- [ ] Fix only things that blocked them. Nothing new.

---

## 6. The cut line (v2 list)

Everything below is a real idea and none of it is in v1. Add to this list, do not build from it until v1 has been public for two weeks.

- Pet inventory UI with equip/unequip
- Merging duplicates
- Trading
- Second egg / second area
- Pet levels or XP
- Rebirth
- Coin spin animation, hatch particles, sounds
- Real pet models instead of spheres
- Codes, quests, achievements
- More gamepasses

---

## 7. Things that will bite you

- **DataStores off in Studio.** If coins reset every test, you skipped step 2 of setup.
- **Pet does not move.** The model has no PrimaryPart set, or the name in the Pets folder does not match the Config exactly.
- **Pet flies away.** Some part inside the model is still anchored or CanCollide, or Massless is not set. The script sets these, but only on BaseParts. Check for MeshParts with weird physics.
- **BindToClose hangs Studio for a few seconds on stop.** That is it saving. Normal.
- **Leaderboard blank.** The TextLabel is not named `List`, or the SurfaceGui is not directly under `LeaderboardPart`.
- **Gamepass button does nothing.** `DoubleCoinsPassId` is still 0.
