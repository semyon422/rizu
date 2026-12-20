local class = require("class")

local LoveSleepFunction = require("rizu.loop.sleep.LoveSleepFunction")
local WinapiSleepFunction = require("rizu.loop.sleep.WinapiSleepFunction")
local NanosleepFunction = require("rizu.loop.sleep.NanosleepFunction")

---@alias rizu.SleepFunctionType "love"|"winapi"|"nanosleep"

---@class rizu.SleepFunctionFactory
---@operator call: rizu.SleepFunctionFactory
local SleepFunctionFactory = class()

function SleepFunctionFactory:new()
	---@type {[rizu.SleepFunctionType]: table}
	self.types = {
		love = LoveSleepFunction,
		winapi = WinapiSleepFunction,
		nanosleep = NanosleepFunction,
	}
	---@type {[rizu.SleepFunctionType]: rizu.ISleepFunction}
	self.instances = {}
end

---@return rizu.SleepFunctionType
local function defaultType()
	local os_name = jit.os
	if os_name == "Windows" then
		return "winapi"
	elseif os_name == "Linux" then
		return "nanosleep"
	end
	return "love"
end

---@param _type string?
---@return rizu.ISleepFunction
function SleepFunctionFactory:get(_type)
	-- Unknown or missing types (e.g. configs saved with the old "ffi" name)
	-- fall back to the OS high-resolution sleep instead of love.timer.sleep.
	local name = self.types[_type] and _type or defaultType()
	if not self.instances[name] then
		self.instances[name] = self.types[name]()
	end
	return self.instances[name]
end

---@return rizu.SleepFunctionType[]
function SleepFunctionFactory:getAvailableTypes()
	local os_name = jit.os
	local available = {}
	for name, T in pairs(self.types) do
		if T:isAvailable(os_name) then
			table.insert(available, name)
		end
	end
	table.sort(available)
	return available
end

return SleepFunctionFactory
