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
