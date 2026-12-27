local ffi = require("ffi")
local bass = require("bass")
local bass_mix = require("bass.mix")
local Wave = require("audio.Wave")
local SoftwareMixer = require("rizu.engine.audio.SoftwareMixer")
local Source = require("rizu.engine.audio.bass.Source")
local MixerSource = require("rizu.engine.audio.bass.MixerSource")
local Master = require("rizu.engine.audio.bass.Master")
local Provider = require("rizu.engine.audio.bass.Provider")
local IProvider = require("rizu.engine.audio.IProvider")
local Engine = require("rizu.engine.audio.Engine")
local ChartFactory = require("chart.format.notechart.ChartFactory")
local Bms = require("chart.format.bms.TestFixtures")
local Iidx = require("chart.format.iidx.TestFixtures")

local test = {}

---@param frames integer
---@return string
local function sample(frames)
	local wave = Wave()
	wave:initBuffer(2, frames)
	wave:setSampleInt(0, 1, 8192)
	wave:setSampleInt(441, 1, 16384)
	return wave:encode()
end

---@param channel integer
---@param frames integer
---@return number
local function render(channel, frames)
	---@type {[integer]: number}
	local pcm = ffi.new("float[?]", frames * 2)
	assert(bass.BASS_ChannelGetData(channel, pcm, frames * 8) == frames * 8)
	return pcm[0]
end

---@param t testing.T
function test.overlap_rewind_and_reset_gain(t)
	assert(bass.initNoSound())
	local mixer = MixerSource(false, "float32", true)
	local data = sample(882)
	mixer:prepare(data)
	mixer:playSample(data, 0.25)
	mixer:playSample(data, 0.5)
	t:eq(mixer.cache_bytes, 882 * 8)
	t:eq(#mixer.active_sounds, 2)
	local first = mixer.active_sounds[1].channel
	t:assert(first ~= mixer.active_sounds[2].channel)
	t:aeq(render(mixer.channel, 1024), 0.1875, 1e-6)
	mixer:update()
	t:eq(mixer.idle_count, 2)
	mixer:playSample(data, nil, 0.01)
	t:eq(mixer.active_sounds[1].channel, first)
	t:aeq(render(mixer.channel, 512), 0.5, 1e-6)
	mixer:update()
	mixer:playSample(data)
	t:aeq(render(mixer.channel, 1), 0.25, 1e-6)
	mixer:release()
	t:eq(mixer.cache_bytes, 0)
end

---@param t testing.T
function test.long_and_over_budget_sounds_stream(t)
	assert(bass.initNoSound())
	local mixer = MixerSource(false, "float32", true)
	mixer:playSample(sample(88201))
	t:eq(mixer.cache_bytes, 0)
	t:assert(mixer.active_sounds[1].decoder ~= nil)
	render(mixer.channel, 89000)
	mixer:update()
	t:eq(#mixer.active_sounds, 0)
	mixer.cache_limit = 882 * 8
	mixer:prepare(sample(882))
	mixer:playSample(sample(883))
	t:assert(mixer.active_sounds[1].decoder ~= nil)
	t:eq(mixer.cache_bytes, mixer.cache_limit)
	mixer:release()
end

---@param t testing.T
function test.master_keeps_ui_independent(t)
	assert(bass.initNoSound())
	local ui = MixerSource(false, "float32", true)
	local hits = MixerSource(false, "float32", true)
	local master = Master({ui, hits}, true)
	local data = sample(882)
	ui:setVolume(0.5)
	ui:playSample(data, 1, nil, "click")
	ui:playSample(data, 1, nil, "click")
	hits:playSample(data)
	t:aeq(render(master.mixer_channel, 1024), 0.375, 1e-6)
	master:attach(hits, false)
	ui:playSample(data, 1, nil, "click")
	hits:playSample(data)
	t:aeq(render(master.mixer_channel, 1024), 0.125, 1e-6)
	master:release()
	ui:release()
	hits:release()
end

---@param t testing.T
function test.native_master_clock_preserves_seek_and_audio_offset(t)
	assert(bass.initNoSound())
	local engine = Engine()
	local source = Source(SoftwareMixer({}, {}, "float32"), true, true)
	engine.source = source
	engine:setOffset(0.025)
	engine:setPosition(-1)
	local master = Master({source})
	master:play()
	require("socket").sleep(0.05)
	---@return number
	local function mixerTime()
		local bytes = bass_mix.BASS_Mixer_ChannelGetPosition(source.channel, 0)
		return bass.BASS_ChannelBytes2Seconds(source.channel, bytes) - 1
	end
	local before = mixerTime()
	local position = assert(engine:getPosition(true))
	local after = mixerTime()
	t:le(before - 1e-9, position)
	t:le(position, after + 1e-9)
	master:attach(source, false)
	engine:setPosition(2)
	t:aeq(engine:getPosition(), 2, 1e-9)
	master:release()
	engine:unload()
end

---@param t testing.T
function test.dense_bms_and_iidx_manual_hits(t)
	assert(bass.initNoSound())
	local events = {
		{tick = 0, type = 4, lane = 0, value = 150},
		{tick = 0, type = 12, lane = 0, value = 0},
		{tick = 3000, type = 12, lane = 0, value = 0},
	}
	for i = 1, 96 do
		table.insert(events, {tick = i * 20, type = 2, lane = i % 7, value = 1})
		table.insert(events, {tick = i * 20, type = 0, lane = i % 7, value = 0})
	end
	local factory = ChartFactory()
	local bms = assert(factory:getCharts("test.bms", Bms.basic({"#00111:" .. ("01"):rep(96)})))
	local iidx = assert(factory:getCharts("01234.1", Iidx.chart1({SPN = events}), nil, {song_id = 1234}))
	local data = sample(88201)
	for _, chart in ipairs({bms[1].chart, iidx[1].chart}) do
		local engine = Engine()
		engine.provider = Provider(true)
		engine.provider.createOutput = IProvider.createOutput
		engine:load(chart, {["hit.wav"] = data, ["1"] = data}, false)
		local mixer = engine.foregroundSource --[[@as rizu.audio.bass.MixerSource]]
		t:eq(mixer.cache_bytes, 88201 * 8)
		for _ = 1, 2 do
			for _, note in chart.notes:iter() do
				if note.type == "tap" then engine:playSample(note.data.sounds[1][1], 1 / 96) end
			end
			t:eq(#mixer.active_sounds, 96)
			t:aeq(render(mixer.channel, 89000), 0.25, 1e-6)
			mixer:update()
			t:eq(#mixer.active_sounds, 0)
			t:eq(mixer.idle_count, 64)
		end
		engine:unload()
		t:eq(mixer.cache_bytes, 0)
	end
end

return test
