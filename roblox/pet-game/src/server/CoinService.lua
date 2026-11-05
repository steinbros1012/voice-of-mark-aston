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
