local decibel = require("decibel")
local ControlFactory = require("ui.modals.config.rows.RowFactory")
local Label = require("ui.views.Label")
local Resources = require("ui.Resources")
local Section = require("ui.modals.config.Section")
local Settings = require("rizu.config.Settings")

---@class ui.modals.config.sections.Audio : ui.modals.config.Section
---@operator call: ui.modals.config.sections.Audio
local Audio = Section + {}

local MIN_DECIBELS = -60

---@param preset rizu.AudioDevicePreset
---@param localization ui.localization.Localization
---@return string formatted
local function formatLatencyPreset(preset, localization)
	return localization:get("settings.audio_latency_" .. preset)
end

---@param value string
---@return string formatted
local function formatVolumeScale(value)
	return value:sub(1, 1):upper() .. value:sub(2)
end

---@param value string
---@param localization ui.localization.Localization
---@return string formatted
local function formatAudioMode(value, localization)
	return localization:get("settings.audio_mode_" .. value)
end

---@param value number
---@return number decibels
local function toDecibels(value)
	return math.max(MIN_DECIBELS, decibel.f_to_lf(math.max(0, math.min(1, value))))
end

---@param value number
---@return number linear
local function toLinear(value)
	return decibel.lf_to_f(value)
end

---@param value number
---@return string formatted
local function formatLinear(value)
	return ("%d%%"):format(math.floor(value * 100 + 0.5))
end

---@param value number
---@return string formatted
local function formatDecibels(value)
	return ("%d dB"):format(value)
end

---@param value number
---@param localization ui.localization.Localization
---@return string formatted
local function formatMilliseconds(value, localization)
	if value == 0 then
		return localization:get("settings.audio_latency_system_value")
	end
	return localization:get("settings.audio_latency_milliseconds", {value = value})
end

---@param settings rizu.config.Config
---@param localization ui.localization.Localization
---@param app rizu.api.App?
---@param form ui.views.form.Form?
---@param popup_container ui.views.PopupContainer?
function Audio:new(settings, localization, app, form, popup_container)
	Section.new(self, {
		name = localization:get("settings.audio"),
		icon = Resources.sprites.icon_volume_1,
		build = function(section)
			local keys = Settings.keys.audio
			local logarithmic = settings:getChoice(keys.volume_type) == "logarithmic"
			local advanced = settings:getBoolean(Settings.keys.misc.advanced_options)
			---@type gui.View[]
			local controls = {}
			if advanced and app then
				controls[#controls + 1] = ControlFactory.choice(settings, keys.backend, {
					form = form,
					popup_container = popup_container,
					name = localization:get("settings.audio_backend"),
					keywords = {"audio", "backend", "pipewire", "device", "sdl3", "wasapi", "shared", "exclusive"},
					tip = localization:get("settings.audio_backend_tip"),
					format = function(backend)
						return localization:get("settings.audio_backend_" .. backend)
					end,
					on_change = function()
						section:invalidate()
					end,
				})
			end
			if advanced then
				controls[#controls + 1] = ControlFactory.choice(settings, keys.device_preset, {
					form = form,
					popup_container = popup_container,
					name = localization:get("settings.audio_latency"),
					keywords = {"audio", "latency", "buffer", "period"},
					tip = localization:get("settings.audio_latency_tip"),
					format = function(preset)
						return formatLatencyPreset(preset, localization)
					end,
					on_change = function()
						section:invalidate()
					end,
				})
			end
			controls[#controls + 1] = ControlFactory.segmentedChoice(settings, keys.volume_type, {
				name = localization:get("settings.volume_scale"),
				tip = localization:get("settings.volume_scale_tip"),
				format = formatVolumeScale,
				on_change = function()
					section:invalidate()
				end,
			})
			if advanced then
				controls[#controls + 1] = ControlFactory.segmentedChoice(settings, keys.mode_primary, {
					name = localization:get("settings.music_playback_mode"),
					keywords = {"audio", "music", "playback", "tempo", "bass"},
					tip = localization:get("settings.music_playback_mode_tip"),
					format = function(value)
						return formatAudioMode(value, localization)
					end,
				})
			end
			if advanced and app then
				local status = app:getAudioStatus()
				controls[#controls + 1] = Label({
					font_name = "medium",
					font_size = 16,
					text = localization:get("settings.audio_device_status", {
						name = status.device_name,
						driver = status.device_driver ~= "" and status.device_driver or "—",
					}),
				})
				local latency_key = "settings.audio_latency_status"
				if status.transport == "BASSWASAPI" and status.period == 0 then
					latency_key = "settings.audio_wasapi_shared_status"
				elseif status.transport == "SDL3" or status.transport == "BASSWASAPI" then
					latency_key = "settings.audio_latency_estimate_status"
				end
				controls[#controls + 1] = Label({
					font_name = "medium",
					font_size = 16,
					text = localization:get(latency_key, {
						latency = status.latency,
						minimum = status.min_buffer,
						period = status.period,
						buffer = status.buffer,
					}),
				})
				if status.transport == "SDL3" then
					controls[#controls + 1] = Label({
						font_name = "medium",
						font_size = 16,
						text = localization:get("settings.audio_sdl_status", {
							queued = math.floor((status.queued_ms or 0) * 10 + 0.5) / 10,
							underruns = status.underruns or 0,
						}),
					})
				end
				if status.warning then
					controls[#controls + 1] = Label({
						font_name = "medium",
						font_size = 16,
						text = localization:get("settings.audio_startup_warning", {warning = status.warning}),
					})
				end
			end
			if advanced and settings:getChoice(keys.device_preset) == "custom" then
				local backend = settings:getChoice(keys.backend)
				local samples = jit.os == "Linux" and (backend == "bass_default" or backend == "pipewire_low_latency")
				if samples then
					controls[#controls + 1] = ControlFactory.choice(settings, keys.device_period_samples, {
						form = form,
						popup_container = popup_container,
						name = localization:get("settings.audio_period_samples"),
						keywords = {"audio", "latency", "period", "samples"},
						tip = localization:get("settings.audio_period_tip"),
						format = function(value)
							return value == "ms" and "ms" or localization:get("settings.audio_samples", {value = value})
						end,
						on_change = function()
							section:invalidate()
						end,
					})
				end
				if not samples or settings:getChoice(keys.device_period_samples) == "ms" then
					controls[#controls + 1] = ControlFactory.number(settings, keys.device_period, {
						name = localization:get("settings.audio_period"),
						keywords = {"audio", "latency", "period", "custom"},
						tip = localization:get("settings.audio_period_tip"),
						value_format = function(value)
							return formatMilliseconds(value, localization)
						end,
					})
				end
				controls[#controls + 1] = ControlFactory.number(settings, keys.device_buffer, {
					name = localization:get("settings.audio_buffer"),
					keywords = {"audio", "latency", "buffer", "custom"},
					tip = localization:get("settings.audio_buffer_tip"),
					value_format = function(value)
						return formatMilliseconds(value, localization)
					end,
				})
			end
			local volumes = {
				{key = keys.volume_master, name = localization:get("settings.master_volume"), keyword = "master"},
				{key = keys.volume_music, name = localization:get("settings.music_volume"), keyword = "music"},
				{key = keys.volume_keysounds, name = localization:get("settings.keysound_volume"), keyword = "keysounds"},
				{key = keys.volume_metronome, name = localization:get("settings.metronome_volume"), keyword = "metronome"},
				{key = keys.volume_ui, name = localization:get("settings.ui_volume"), keyword = "ui"},
			}
			local function addVolume(key, name, keywords, tip)
				controls[#controls + 1] = ControlFactory.number(settings, key, {
					name = name,
					keywords = keywords,
					tip = tip,
					min = logarithmic and MIN_DECIBELS or nil,
					max = logarithmic and 0 or nil,
					step = logarithmic and 1 or nil,
					from_storage = logarithmic and toDecibels or nil,
					to_storage = logarithmic and toLinear or nil,
					value_format = logarithmic and formatDecibels or formatLinear,
				})
			end
			for _, volume in ipairs(volumes) do
				addVolume(
					volume.key,
					volume.name,
					{"audio", "sound", volume.keyword},
					localization:get("settings.volume_tip", {kind = volume.name:lower()})
				)
			end

			if advanced then
				local format_names = {
					sphere = "Sphere",
					osu = "osu!",
					o2jam = "O2Jam",
					stepmania = "StepMania",
					quaver = "Quaver",
					ksm = "KSH",
				}
				for _, format in ipairs({"sphere", "osu", "o2jam", "stepmania", "quaver", "ksm"}) do
					local name = format_names[format]
					addVolume(
						keys.volume_keysounds_format[format],
						localization:get("settings.format_keysound_volume", {format = name}),
						{"audio", "sound", "keysound", "format", format, name},
						localization:get("settings.format_keysound_volume_tip", {format = name})
					)
				end
			end
			return controls
		end,
	})
end

return Audio
