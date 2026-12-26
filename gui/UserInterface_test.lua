local UserInterface = require("gui.UserInterface")
local View = require("gui.View")

local test = {}

local modifiers = {control = true, shift = false, alt = false, super = false}

---@return gui.UserInterface
---@return string[]
local function createInterface()
	local order = {} ---@type string[]
	local target = View()
	target.onMouseDown = function(_, e)
		order[#order + 1] = ("down:%d:%d:%s"):format(e.x, e.y, tostring(e.control_pressed))
		return true
	end
	target.onMouseUp = function(_, e)
		order[#order + 1] = ("up:%d:%d"):format(e.x, e.y)
		return true
	end
	local screen_manager = {
		---@param inputs gui.Inputs
		acceptInputs = function(_, inputs)
			inputs.mouse_hits[1] = target
			inputs.mouse_target = target
		end,
		receive = function() end,
		handleInputs = function() order[#order + 1] = "actions" end,
		update = function() order[#order + 1] = "update" end,
	}
	return UserInterface(screen_manager), order
end

---@param t testing.T
function test.receive_queues_copied_events_until_update(t)
	local ui, order = createInterface()
	local event = {name = "mousepressed", time = 1, 10, 20, 1}
	ui:receive(event, modifiers)
	event[1] = 999

	t:tdeq(order, {})
	ui:update(0)
	t:tdeq(order, {"down:10:20:true", "actions", "update"})
end

---@param t testing.T
function test.queued_pointer_events_keep_order_and_event_coordinates(t)
	local ui, order = createInterface()
	ui:receive({name = "mousepressed", time = 1, 10, 20, 1}, modifiers)
	ui:receive({name = "mousereleased", time = 2, 30, 40, 1}, modifiers)

	ui:update(0)

	t:tdeq(order, {"down:10:20:true", "up:30:40", "actions", "update"})
end

---@param t testing.T
function test.reused_queue_preserves_snapshots_and_defers_nested_events(t)
	local ui = createInterface()
	local seen = {} ---@type table[]
	local keys = {control = true, shift = false, alt = false, super = false}
	function ui.screen_manager:receive(event, mods)
		seen[#seen + 1] = {event.name, event[1], mods and mods.control}
		if event.name == "first" then
			ui:receive({name = "nested", time = 2}, keys)
		end
	end
	ui:receive({name = "first", time = 1, "payload"}, keys)
	keys.control = false
	ui:update(0)
	t:tdeq(seen, {{"first", "payload", true}})
	ui:receive({name = "last", time = 3}, keys)
	ui:update(0)
	t:tdeq(seen, {{"first", "payload", true}, {"nested", nil, false}, {"last", nil, false}})
end

return test
