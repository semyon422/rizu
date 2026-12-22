local Output = require("rizu.engine.audio.sdl.Output")

local test = {}

---@param t testing.T
function test.queue_uses_device_period_and_stream_frames(t)
	local device = {sample_frames = 480, sample_rate = 48000, channels = 2, id = 1, name = "", driver = ""}
	local period, frames = Output.getQueueTiming(44100, device, 30)
	t:aeq(period, 0.010, 1e-9)
	t:eq(frames, 882)

	device.sample_frames = 128
	local _, minimum = Output.getQueueTiming(44100, device, 2)
	t:eq(minimum, 118)
end

return test
