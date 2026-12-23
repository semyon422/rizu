local Config = require("rizu.config.Config")
local ScrollSpeed = require("rizu.gameplay.ScrollSpeed")
local TimingSystems = require("rizu.engine.scoring.TimingSystems")

---@class rizu.config.Settings.Keys
local keys = {
	user_interface = "graphics.appearance.user_interface",
	editor = {
		audio_offset = "editor.audio_offset",
		waveform_offset = "editor.waveform_offset",
		speed = "editor.speed",
		snap = "editor.snap",
		lock_snap = "editor.lock_snap",
		show_timings = "editor.show_timings",
		time = "editor.time",
		tool = "editor.tool",
		waveform_opacity = "editor.waveform.opacity",
		waveform_scale = "editor.waveform.scale",
	},
	gameplay = {
		speed = "gameplay.speed",
		speed_type = "gameplay.speed_type",
		continue_on_fail = "gameplay.continue_on_fail",
		scale_speed = "gameplay.scale_speed",
		long_note_shortening = "gameplay.long_note_shortening",
		tempo_factor = "gameplay.tempo_factor",
		primary_tempo = "gameplay.primary_tempo",
		last_mean_values = "gameplay.last_mean_values",
		rating_hit_timing_window = "gameplay.rating_hit_timing_window",
		input_debounce_ms = "gameplay.input_debounce_ms",
		auto_key_sound = "gameplay.auto_key_sound",
		swap_velocity_type = "gameplay.swap_velocity_type",
		skin_resources_top_priority = "gameplay.skin_resources_top_priority",
		skins = "gameplay.skins",
		osu_cursor_scale = "gameplay.osu.cursor_scale",
		hp_shift = "gameplay.hp.shift",
		hp_notes = "gameplay.hp.notes",
		bga = "gameplay.bga.enabled",
		analog_scratch_act_w = "gameplay.analog_scratch.act_w",
		analog_scratch_deact_w = "gameplay.analog_scratch.deact_w",
		analog_scratch_act_period = "gameplay.analog_scratch.act_period",
		analog_scratch_deact_period = "gameplay.analog_scratch.deact_period",
		time_prepare = "gameplay.time.prepare",
		time_play_pause = "gameplay.time.play_pause",
		time_pause_play = "gameplay.time.pause_play",
		time_play_retry = "gameplay.time.play_retry",
		time_pause_retry = "gameplay.time.pause_retry",
		offset_input = "gameplay.offset.input",
		offset_format = {
			osu = "gameplay.offset.format.osu",
			quaver = "gameplay.offset.format.qua",
			stepmania = "gameplay.offset.format.sm",
			ksm = "gameplay.offset.format.ksh",
		},
		offset_audio_mode = {
			bass_sample = "gameplay.offset.audio_mode.bass_sample",
			bass_fx_tempo = "gameplay.offset.audio_mode.bass_fx_tempo",
		},
	},
	input = {
		threaded = "input.threaded",
		pause = "input.pause",
		skip_intro = "input.skip_intro",
		quick_restart = "input.quick_restart",
		quick_quit = "input.quick_quit",
		play_speed_decrease = "input.play_speed.decrease",
		play_speed_increase = "input.play_speed.increase",
		time_rate_decrease = "input.time_rate.decrease",
		time_rate_increase = "input.time_rate.increase",
		select_random = "input.select_random",
		screenshot_capture = "input.screenshot.capture",
		screenshot_open = "input.screenshot.open",
	},
	select = {
		primary_mode = "select.primary_mode",
		secondary_mode = "select.secondary_mode",
		diff_column = "select.diff_column",
		locations_in_collections = "select.locations_in_collections",
		collapse = "select.collapse",
		chart_preview = "select.chart_preview",
		random_preview_position = "select.random_preview_position",
		open_on_startup = "select.open_on_startup",
		blurred_background = "select.blurred_background",
		filter_string = "select.filter_string",
		lamp_string = "select.lamp_string",
		sort_function = "select.sort_function",
		score_source = "select.score_source",
		score_filter = "select.score_filter",
		-- Score local scores again in the leaderboard's system, see rizu.select.stores.ScoreStore.getScoring().
		rescore = "select.rescore",
	},
	-- The hit windows of mania plays when replay_base.auto_timings is off, see rizu.gameplay.ReplayBaseConfigurator.
	timings = {
		system = "timings.system",
		osuod = "timings.osuod",
		etternaj = "timings.etternaj",
		bmsrank = "timings.bmsrank",
		osu_score_version = "timings.osu_score_version",
	},
	-- The gauge of mania plays when replay_base.auto_healths is off, whatever the timings.
	healths = {
		system = "healths.system",
		osu_hp = "healths.osu_hp",
		etterna_life = "healths.etterna_life",
		lr2_gauge = "healths.lr2_gauge",
		iidx_gauge = "healths.iidx_gauge",
	},
	-- What counts the accuracy, judges and score of mania plays when replay_base.auto_accuracy is off.
	-- Client only: it is not in the replay, the hits are scored again with it.
	accuracy = {
		system = "accuracy.system",
		osuod = "accuracy.osuod",
		etternaj = "accuracy.etternaj",
		bmsrank = "accuracy.bmsrank",
		osu_score_version = "accuracy.osu_score_version",
	},
	replay_base = {
		auto_timings = "replay_base.auto_timings",
		auto_healths = "replay_base.auto_healths",
		auto_accuracy = "replay_base.auto_accuracy",
		-- Each play shuffles the columns anew, see rizu.gameplay.ReplayBaseConfigurator:createReplayBase().
		random_columns = "replay_base.random_columns",
		-- Like random_columns, but each half of the keys is shuffled within itself.
		random_sides = "replay_base.random_sides",
		-- Each play mirrors the columns, after any shuffle.
		mirror_all = "replay_base.mirror_all",
		mirror_left = "replay_base.mirror_left",
		mirror_right = "replay_base.mirror_right",
	},
	scores = {
		-- Internal: DifficultyModel.version of the last finished recompute, see Library:updateDifficulties().
		difficulty_version = "scores.difficulty_version",
		-- Internal: when the unfinished difficulty recompute began, 0 for none.
		difficulty_since = "scores.difficulty_since",
		-- Internal: ChartplayHitsRepo.hits_version of the last finished update, see Library:updateHits().
		hits_version = "scores.hits_version",
		-- Internal: ScoreTask.version of the last finished recompute, see Library:updateScores().
		compute_version = "scores.compute_version",
		-- Only resume an unfinished run of the same ScoreTask version.
		recompute_version = "scores.recompute_version",
		-- Internal: when the unfinished recompute began, 0 for none.
		recompute_since = "scores.recompute_since",
	},
	graphics = {
		fps = "graphics.fps",
		unlimited_fps = "graphics.unlimited_fps",
		fullscreen = "graphics.mode.fullscreen",
		fullscreen_type = "graphics.mode.fullscreen_type",
		vsync = "graphics.mode.vsync",
		vsync_on_select = "graphics.vsync_on_select",
		msaa = "graphics.mode.msaa",
		borderless = "graphics.mode.borderless",
		centered = "graphics.mode.centered",
		display = "graphics.mode.display",
		resizable = "graphics.mode.resizable",
		usedpiscale = "graphics.mode.usedpiscale",
		dwmflush = "graphics.dwmflush",
		busy_loop_ratio = "graphics.busy_loop_ratio",
		sleep_function = "graphics.sleep_function",
		window_width = "graphics.mode.window.width",
		window_height = "graphics.mode.window.height",
		cursor = "graphics.cursor",
		fonts_dpi = "graphics.fonts_dpi",
		dim_select = "graphics.dim.select",
		dim_gameplay = "graphics.dim.gameplay",
		dim_result = "graphics.dim.result",
		blur_select = "graphics.blur.select",
		blur_gameplay = "graphics.blur.gameplay",
		blur_result = "graphics.blur.result",
		perspective_camera = "graphics.perspective.camera",
		perspective_rx = "graphics.perspective.rx",
		perspective_ry = "graphics.perspective.ry",
		perspective_x = "graphics.perspective.x",
		perspective_y = "graphics.perspective.y",
		perspective_z = "graphics.perspective.z",
		perspective_pitch = "graphics.perspective.pitch",
		perspective_yaw = "graphics.perspective.yaw",
	},
	audio = {
		volume_type = "audio.volume_type",
		volume_master = "audio.volume.master",
		volume_music = "audio.volume.music",
		volume_keysounds = "audio.volume.keysounds",
		volume_metronome = "audio.volume.metronome",
		volume_ui = "audio.volume.ui",
		volume_keysounds_format = {},
		sample_gain = "audio.sample_gain",
		adjust_rate = "audio.adjust_rate",
		mode_primary = "audio.mode.primary",
		mode_secondary = "audio.mode.secondary",
		midi_constant_volume = "audio.midi.constant_volume",
		backend = "audio.backend",
		devices = "audio.devices",
		device_preset = "audio.device.preset",
		device_period_samples = "audio.device.period_samples",
		device_period = "audio.device.period",
		device_buffer = "audio.device.buffer",
	},
	misc = {
		auto_update = "misc.auto_update",
		mute_on_unfocus = "misc.mute_on_unfocus",
		censor_chat = "misc.censor_chat",
		show_fps = "misc.show_fps",
		show_tasks = "misc.show_tasks",
		show_debug_menu = "misc.show_debug_menu",
		discord_presence = "misc.discord_presence",
		generate_gif_result = "misc.generate_gif_result",
		enable_cheats = "misc.enable_cheats",
		advanced_options = "misc.advanced_options",
	},
}

for _, format in ipairs({"sphere", "osu", "o2jam", "bms", "stepmania", "quaver", "midi", "ksm"}) do
	keys.audio.volume_keysounds_format[format] = "audio.volume.keysounds_format." .. format
end

---@class rizu.config.Settings
local Settings = {
	keys = keys,
	-- Compatibility alias for callers being migrated to Settings.keys.
	user_interface = keys.user_interface,
}

---Gameplay settings that only take effect while misc.enable_cheats is on.
---@type string[]
Settings.cheat_keys = {
	keys.gameplay.tempo_factor,
	keys.gameplay.primary_tempo,
	keys.gameplay.swap_velocity_type,
	keys.gameplay.offset_input,
}

---Choices of select.diff_column: the chartview difficulty columns.
---@type string[]
Settings.diff_columns = {"rizu_diff", "enps_diff", "osu_diff"}

---@param filesystem fs.IFilesystem
---@return rizu.config.Config
function Settings.createConfig(filesystem)
	local config = Config(filesystem, "userdata/settings.json")
	local g, i, s, gr, a, m = keys.gameplay, keys.input, keys.select, keys.graphics, keys.audio, keys.misc

	config:setDefaultString(keys.user_interface, "new")

	local e = keys.editor
	config:setDefaultNumber(e.audio_offset, 0, -1, 1, 0.001)
	config:setDefaultNumber(e.waveform_offset, 0, -1, 1, 0.001)
	config:setDefaultNumber(e.speed, 1, 0.05, 10, 0.05)
	config:setDefaultNumber(e.snap, 1, 1, 192, 1)
	config:setDefaultBoolean(e.lock_snap, true)
	config:setDefaultBoolean(e.show_timings, true)
	config:setDefaultNumber(e.time, 0, 0, 86400, 0.001)
	config:setDefaultChoice(e.tool, "Select", {"Select", "ShortNote", "LongNote", "SoundNote"})
	config:setDefaultNumber(e.waveform_opacity, 0.5, 0, 1, 0.01)
	config:setDefaultNumber(e.waveform_scale, 0.5, 0, 2, 0.01)

	config:setDefaultNumber(
		g.speed,
		1,
		ScrollSpeed.canonical_min,
		ScrollSpeed.canonical_max,
		ScrollSpeed.ranges.default[3]
	)
	config:setDefaultChoice(g.speed_type, "osu", ScrollSpeed.types)
	config:setDefaultBoolean(g.continue_on_fail, false)
	config:setDefaultBoolean(g.scale_speed, false) -- Nobody uses it
	config:setDefaultNumber(g.long_note_shortening, 0, -0.3, 0, 0.01)
	config:setDefaultChoice(g.tempo_factor, "average", {"average", "primary", "minimum", "maximum"})
	config:setDefaultNumber(g.primary_tempo, 120, 60, 240, 1)
	config:setDefaultNumber(g.last_mean_values, 10, 1, 100, 1) -- Should go to UI, also should be removed from score system
	config:setDefaultNumber(g.rating_hit_timing_window, 0.032, 0, 0.2, 0.001) -- Not used anymore
	config:setDefaultNumber(g.input_debounce_ms, 0, 0, 100, 1)
	config:setDefaultBoolean(g.auto_key_sound, false)
	config:setDefaultBoolean(g.swap_velocity_type, false)
	config:setDefaultBoolean(g.skin_resources_top_priority, false)
	config:setDefaultStringMap(g.skins, {})
	config:setDefaultBoolean(g.hp_shift, false) -- Not sure if it works
	config:setDefaultNumber(g.hp_notes, 20, 0, 100, 1) -- Not sure if it works
	config:setDefaultBoolean(g.bga, true)
	config:setDefaultNumber(g.analog_scratch_act_w, 1 / 3, 0, 2, 1 / 180)
	config:setDefaultNumber(g.analog_scratch_deact_w, 1 / 9, 0, 2, 1 / 180)
	config:setDefaultNumber(g.analog_scratch_act_period, 0.1, 0, 1, 0.001)
	config:setDefaultNumber(g.analog_scratch_deact_period, 0.05, 0, 1, 0.001)

	config:setDefaultNumber(g.osu_cursor_scale, 1, 0.25, 2, 0.05)

	-- Should to UI
	config:setDefaultNumber(g.time_prepare, 2, 0.5, 3, 0.1)
	config:setDefaultNumber(g.time_play_pause, 0, 0, 2, 0.1)
	config:setDefaultNumber(g.time_pause_play, 0.5, 0, 2, 0.1)
	config:setDefaultNumber(g.time_play_retry, 0.5, 0, 2, 0.1)
	config:setDefaultNumber(g.time_pause_retry, 0.5, 0, 2, 0.1)

	config:setDefaultNumber(g.offset_input, 0, -0.5, 0.5, 0.001)

	-- Existing JSON keys are retained, but these offsets affect audio only.
	local format_offsets = {osu = 0.02, quaver = 0.02, stepmania = -0.05, ksm = 0}
	for format, key in pairs(g.offset_format) do
		config:setDefaultNumber(key, format_offsets[format], -0.5, 0.5, 0.001)
	end
	config:setDefaultNumber(g.offset_audio_mode.bass_sample, 0, -0.5, 0.5, 0.001)
	config:setDefaultNumber(g.offset_audio_mode.bass_fx_tempo, -0.02, -0.5, 0.5, 0.001)

	config:setDefaultBoolean(i.threaded, false)

	local chartview_modes = {"chartfile_sets", "chartfiles", "chartmetas", "chartdiffs", "chartplays"}
	config:setDefaultChoice(s.primary_mode, "chartfile_sets", chartview_modes)
	config:setDefaultChoice(s.secondary_mode, "chartmetas", chartview_modes)
	config:setDefaultChoice(s.diff_column, "rizu_diff", Settings.diff_columns)
	config:setDefaultBoolean(s.locations_in_collections, false)
	config:setDefaultBoolean(s.collapse, true) -- Deprecated?
	config:setDefaultBoolean(s.chart_preview, true)
	config:setDefaultBoolean(s.random_preview_position, false)
	config:setDefaultBoolean(s.open_on_startup, false)
	config:setDefaultBoolean(s.blurred_background, true)
	config:setDefaultString(s.filter_string, "")
	config:setDefaultString(s.lamp_string, "")
	config:setDefaultString(s.sort_function, "title")
	config:setDefaultChoice(s.score_source, "local", {"local", "online"})
	config:setDefaultChoice(s.score_filter, "No filter", {"No filter", "Unmodified"})
	config:setDefaultBoolean(s.rescore, true)

	for _, k in ipairs({keys.timings, keys.accuracy}) do
		config:setDefaultChoice(k.system, "osuod", TimingSystems.selectable)
		for _, name in ipairs({"osuod", "etternaj", "bmsrank"}) do
			local system = TimingSystems.get(name)
			local range = system.range or {min = 0, max = 10, step = 1}
			config:setDefaultNumber(k[name], system.default_value, range.min, range.max, range.step)
		end
		config:setDefaultNumber(k.osu_score_version, 1, 1, 2, 1)
	end
	config:setDefaultChoice(keys.healths.system, "simple", {"simple", "etterna", "lr2", "iidx"})
	config:setDefaultNumber(keys.healths.osu_hp, 5, 0, 10, 0.1)
	config:setDefaultNumber(keys.healths.etterna_life, 4, 1, 7, 1)
	config:setDefaultNumber(keys.healths.lr2_gauge, 0, 0, 3, 1)
	config:setDefaultNumber(keys.healths.iidx_gauge, 2, 0, 4, 1)
	config:setDefaultBoolean(keys.replay_base.auto_timings, true)
	config:setDefaultBoolean(keys.replay_base.auto_healths, true)
	config:setDefaultBoolean(keys.replay_base.auto_accuracy, true)
	config:setDefaultBoolean(keys.replay_base.random_columns, false)
	config:setDefaultBoolean(keys.replay_base.random_sides, false)
	config:setDefaultBoolean(keys.replay_base.mirror_all, false)
	config:setDefaultBoolean(keys.replay_base.mirror_left, false)
	config:setDefaultBoolean(keys.replay_base.mirror_right, false)
	config:setDefaultNumber(keys.scores.difficulty_version, 0, 0, math.huge, 1)
	config:setDefaultNumber(keys.scores.difficulty_since, 0, 0, math.huge, 1)
	config:setDefaultNumber(keys.scores.hits_version, 0, 0, math.huge, 1)
	config:setDefaultNumber(keys.scores.compute_version, 0, 0, math.huge, 1)
	config:setDefaultNumber(keys.scores.recompute_version, 0, 0, math.huge, 1)
	config:setDefaultNumber(keys.scores.recompute_since, 0, 0, math.huge, 1)

	config:setDefaultNumber(gr.fps, 240, 30, 1024, 2)
	config:setDefaultBoolean(gr.unlimited_fps, false)
	config:setDefaultBoolean(gr.fullscreen, false)
	config:setDefaultChoice(gr.fullscreen_type, "exclusive", {"desktop", "exclusive"})
	config:setDefaultNumber(gr.vsync, 0, -1, 1, 1)
	config:setDefaultBoolean(gr.vsync_on_select, true)
	config:setDefaultNumber(gr.msaa, 0, 0, 16, 1) -- We don't need it
	config:setDefaultBoolean(gr.borderless, false)
	config:setDefaultBoolean(gr.centered, true)
	config:setDefaultNumber(gr.display, 1, 1, 16, 1)
	config:setDefaultBoolean(gr.resizable, true)
	config:setDefaultBoolean(gr.usedpiscale, true)
	config:setDefaultBoolean(gr.dwmflush, false) -- Windows only
	config:setDefaultNumber(gr.busy_loop_ratio, 0, 0, 1, 0.01)
	config:setDefaultChoice(gr.sleep_function,
		jit.os == "Windows" and "winapi" or jit.os == "Linux" and "nanosleep" or "love",
		{"love", "winapi", "nanosleep", "ffi"}) -- Legacy "ffi" resolves to the platform default.
	config:setDefaultNumber(gr.window_width, 1280, 320, 7680, 1)
	config:setDefaultNumber(gr.window_height, 720, 240, 4320, 1)
	config:setDefaultChoice(gr.cursor, "circle", {"circle", "arrow", "system"}) -- Should go to UI

	-- Deprecated
	config:setDefaultNumber(gr.fonts_dpi, 1, 1, 2, 1)
	config:setDefaultNumber(gr.dim_select, 0, 0, 1, 0.01)
	config:setDefaultNumber(gr.dim_gameplay, 0.8, 0, 1, 0.01) -- Should go to UI
	config:setDefaultNumber(gr.dim_result, 0, 0, 1, 0.01)
	config:setDefaultNumber(gr.blur_select, 0, 0, 20, 1)
	config:setDefaultNumber(gr.blur_gameplay, 0, 0, 20, 1)
	config:setDefaultNumber(gr.blur_result, 0, 0, 20, 1)

	config:setDefaultBoolean(gr.perspective_camera, false)
	config:setDefaultBoolean(gr.perspective_rx, false)
	config:setDefaultBoolean(gr.perspective_ry, true)
	config:setDefaultNumber(gr.perspective_x, 0.5)
	config:setDefaultNumber(gr.perspective_y, 0.5)
	config:setDefaultNumber(gr.perspective_z, -0.71407400337106)
	config:setDefaultNumber(gr.perspective_pitch, 0)
	config:setDefaultNumber(gr.perspective_yaw, 0)

	config:setDefaultChoice(a.volume_type, "linear", {"linear", "logarithmic"})
	config:setDefaultNumber(a.volume_master, 0.3, 0, 1, 0.01)
	config:setDefaultNumber(a.volume_music, 1, 0, 1, 0.01)
	config:setDefaultNumber(a.volume_keysounds, 1, 0, 1, 0.01)
	config:setDefaultNumber(a.volume_metronome, 1, 0, 1, 0.01)
	config:setDefaultNumber(a.volume_ui, 1, 0, 1, 0.01)
	for _, key in pairs(a.volume_keysounds_format) do
		config:setDefaultNumber(key, 1, 0, 1, 0.01)
	end
	config:setDefaultNumber(a.sample_gain, 0, 0, 100, 1) -- Not needed
	config:setDefaultNumber(a.adjust_rate, 0.1, 0, 1, 0.01)
	config:setDefaultChoice(a.mode_primary, "bass_fx_tempo", {"bass_sample", "bass_fx_tempo"})
	config:setDefaultChoice(a.mode_secondary, "bass_sample", {"bass_sample", "bass_fx_tempo"})
	config:setDefaultBoolean(a.midi_constant_volume, false)
	local backends = {"bass_default", "sdl3_default"}
	if jit.os == "Linux" then
		table.insert(backends, "pipewire_low_latency")
		table.insert(backends, "sdl3_pipewire")
	elseif jit.os == "Windows" then
		table.insert(backends, "sdl3_wasapi")
		table.insert(backends, "wasapi_shared")
		table.insert(backends, "wasapi_exclusive")
	end
	config:setDefaultChoice(a.backend, "bass_default", backends)
	config:setDefaultStringMap(a.devices, {})
	config:setDefaultChoice(a.device_preset, "system", {
		"system", "safe", "balanced", "low_latency", "experimental", "custom",
	})
	config:setDefaultChoice(a.device_period_samples, "ms", {"ms", "32", "16", "8"})
	config:setDefaultNumber(a.device_period, 0, 0, 50, 1)
	config:setDefaultNumber(a.device_buffer, 0, 0, 500, 1)

	config:setDefaultBoolean(m.auto_update, true)
	config:setDefaultBoolean(m.mute_on_unfocus, false)
	config:setDefaultBoolean(m.censor_chat, true)
	config:setDefaultBoolean(m.show_fps, false)
	config:setDefaultBoolean(m.show_tasks, false)
	config:setDefaultBoolean(m.show_debug_menu, false)
	config:setDefaultBoolean(m.discord_presence, true)
	config:setDefaultBoolean(m.generate_gif_result, false)
	config:setDefaultBoolean(m.enable_cheats, false)
	config:setDefaultBoolean(m.advanced_options, false)

	return config
end

return Settings
