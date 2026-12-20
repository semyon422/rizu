local class = require("class")

---@class rizu.gamemodes.mania.osu.OsuManiaBatchPlan
---@operator call: rizu.gamemodes.mania.osu.OsuManiaBatchPlan
---@field groups {[string]: string}
local OsuManiaBatchPlan = class()

-- Asset discovery describes how an image is used. This table is the only place
-- that decides which users share an atlas and which ones remain standalone.
local GROUPS = {
	note = "playfield",
	key = "playfield",
	stage_hint = "playfield",
	lighting = "standalone",
	stage_decoration = "standalone",
}

function OsuManiaBatchPlan:new()
	self.groups = {}
	for role, group in pairs(GROUPS) do self.groups[role] = group end
end

---@param role string
---@return string
function OsuManiaBatchPlan:getGroup(role)
	local group = self.groups[role]
	if type(group) ~= "string" then error("unknown osu!mania asset role: " .. tostring(role), 2) end
	return group
end

---@return {[string]: string}
function OsuManiaBatchPlan:getGroups()
	local groups = {} ---@type {[string]: string}
	for role, group in pairs(self.groups) do
		if type(group) == "string" then groups[role] = group end
	end
	return groups
end

---@param requests rizu.gamemodes.mania.osu.OsuManiaSkinAssetFinder.Request[]
---@return rizu.skin.SkinTextures.Asset[]
function OsuManiaBatchPlan:build(requests)
	local assets = {} ---@type rizu.skin.SkinTextures.Asset[]

	for _, request in ipairs(requests) do
		local group = self:getGroup(request.role)
		assets[#assets + 1] = {
			name = request.name,
			fallback = request.fallback,
			animation = request.animation,
			group = group,
		}
	end
	return assets
end

return OsuManiaBatchPlan
