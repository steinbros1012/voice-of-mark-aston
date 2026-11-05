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
