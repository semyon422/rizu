local json = require("json")
local NotesPreview = require("rizu.preview.NotesPreview")
local features = require("rizu.ai_player.Features")
local J = require("rizu.ai_player.Judgements")

---@class rizu.ai_player.Spec
---@field loss "raw"|"log"
---@field days number
---@field ridge number

---@class rizu.ai_player.Regression
---@field mean number[]
---@field std number[]
---@field coef number[][]

---@class rizu.ai_player.Parameters : rizu.ai_player.Spec
---@field version integer
---@field count integer
---@field models table<string, rizu.ai_player.Regression>

local Model = {}

---@param mode string
---@return string
function Model.path(mode)
	-- Keep existing 4K models readable.
	return "userdata/ai_player/windows" .. (mode == "4key" and "" or "-" .. mode) .. ".json"
end

---@param a number[]
---@param size integer
---@param positive boolean?
local function valid(a, size, positive)
	if not json.isArray(a) or #a ~= size then return false end
	for _, x in ipairs(a) do
		if type(x) ~= "number" or not (math.abs(x) < math.huge) or positive and x <= 0 then return false end
	end
	return true
end

---@param data string?
---@return rizu.ai_player.Parameters?
function Model.decode(data)
	if not data then return end
	local p = json.decode_safe(data)
	if not json.isObject(p) or p.version ~= 2 or (p.loss ~= "log" and p.loss ~= "raw") then return end
	for _, key in ipairs({"days", "ridge", "count"}) do
		if type(p[key]) ~= "number" or not (p[key] > 0 and p[key] < math.huge) then return end
	end
	if not json.isObject(p.models) or not p.models.heads then return end
	local models = p.models ---@type table<string, rizu.ai_player.Regression>
	for key, m in pairs(models) do
		if not J.widths[key] or not json.isObject(m) or not valid(m.mean, 54) or not valid(m.std, 54, true)
			or not json.isArray(m.coef) or #m.coef ~= J.widths[key] then return end
		for _, row in ipairs(m.coef) do if not valid(row, 55) then return end end
	end
	for _, key in ipairs({"holds", "drops", "skipped"}) do
		if (p.models[key] == nil) ~= (p.models.tails == nil) then return end
	end
	return p
end

---@param preview string
---@param rate number
---@param mode string
---@return rizu.ai_player.Note[]
function Model.notes(preview, rate, mode)
	assert(rate >= .01 and rate <= 10)
	return NotesPreview(preview, require("chart.core.InputMode")(mode):getColumns()):playbackNotes(rate)
end

---@param p rizu.ai_player.Parameters
---@param x number[]
---@param n number
---@param m number
---@return rizu.ai_player.Outcome
function Model.predict(p, x, n, m)
	local rates = {} ---@type table<string, number[]>
	for key, model in pairs(p.models) do
		local z, values = {}, {} ---@type number[], number[]
		for i, value in ipairs(x) do
			z[i] = math.max(-4, math.min(4, (value - model.mean[i]) / model.std[i]))
		end
		local limit = 1 ---@type number
		for k, row in ipairs(model.coef) do
			local v = row[1]
			for i = 1, #z do v = v + z[i] * row[i + 1] end
			if p.loss == "log" then v = math.exp(math.min(1, v)) - .001 end
			values[k] = math.max(0, math.min(key == "holds" and k == 1 and 2 or limit, v))
			if key == "heads" or key == "tails" or key == "taps" then limit = values[k] end
		end
		rates[key] = values
	end
	return {rates = rates, n = n, m = m}
end

---@param p rizu.ai_player.Parameters
---@param notes rizu.ai_player.Note[]
---@param mode string
---@param diff number?
---@return rizu.ai_player.Outcome
function Model.predictNotes(p, notes, mode, diff)
	local holds = 0
	for _, note in ipairs(notes) do if note.end_time then holds = holds + 1 end end
	return Model.predict(p, features(notes, mode, diff), #notes, holds)
end

return Model
