local SleepFunctionFactory = require("rizu.loop.sleep.SleepFunctionFactory")

local test = {}

---@param t testing.T
function test.unknown_type_falls_back_to_os_default(t)
	local factory = SleepFunctionFactory()
	-- Legacy configs may carry "ffi", which is not a real type name.
	t:raweq(factory:get("ffi"), factory:get(nil))
	t:raweq(factory:get("love"), factory:get("love"))
end

return test
