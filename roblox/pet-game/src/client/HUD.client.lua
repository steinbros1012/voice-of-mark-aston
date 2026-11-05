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
