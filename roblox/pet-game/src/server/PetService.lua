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
	if not template then
		warn("Pet model missing: " .. petName)
		return nil
	end

	local pet = template:Clone()
	local primary = pet.PrimaryPart or pet:FindFirstChildWhichIsA("BasePart", true)
	if not primary then
		warn("Pet model has no parts: " .. petName)
		pet:Destroy()
		return nil
	end
	pet.PrimaryPart = primary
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
