local SelectRow = require("ui.modals.config.rows.SelectRow")
local ControlFactory = require("ui.modals.config.rows.RowFactory")
local Label = require("ui.views.Label")
local Resources = require("ui.Resources")
local Section = require("ui.modals.config.Section")
local Settings = require("rizu.config.Settings")

---@class ui.modals.config.sections.AudioBackend : ui.modals.config.Section
---@operator call: ui.modals.config.sections.AudioBackend
local AudioBackend = Section + {}

---@param preset rizu.AudioDevicePreset
---@param localization ui.localization.Localization
---@return string formatted
local function formatLatencyPreset(preset, localization)
	return localization:get("settings.audio_latency_" .. preset)
end

---@param value string
---@param localization ui.localization.Localization
---@return string formatted
local function formatAudioMode(value, localization)
	return localization:get("settings.audio_mode_" .. value)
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
---@param notifications rizu.api.Notifications?
function AudioBackend:new(settings, localization, app, form, popup_container, notifications)
	Section.new(self, {
		name = localization:get("settings.audio_backend"),
		icon = Resources.sprites.icon_music,
		build = function(section)
			local keys = Settings.keys.audio
			---@type gui.View[]
			local controls = {}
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
			if app and popup_container then
				local devices, selected = app:getAudioDevices()
				if devices then
					local options = {""}
					local names = {[""] = localization:get("settings.audio_default_device")}
					for _, device in ipairs(devices) do
						options[#options + 1] = device.key
						names[device.key] = device.name
					end
					local label = localization:get("settings.audio_device")
					local row = SelectRow({
						form = form, popup_container = popup_container, label = label,
						options = options, value = selected,
						format = function(key) return names[key] or key end,
						on_change = function(key)
							local ok, err = app:setAudioDevice(key)
							if not ok and notifications then notifications:post("error", "audio_device_failed", label, err) end
							section:invalidate()
						end,
					})
					row:setSettingMetadata(label, {"audio", "device", "output"}, nil, keys.devices)
					controls[#controls + 1] = row
				end
			end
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
			controls[#controls + 1] = ControlFactory.segmentedChoice(settings, keys.mode_primary, {
				name = localization:get("settings.music_playback_mode"),
				keywords = {"audio", "music", "playback", "tempo", "bass"},
				tip = localization:get("settings.music_playback_mode_tip"),
				format = function(value)
					return formatAudioMode(value, localization)
				end,
			})
			if app then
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
			if settings:getChoice(keys.device_preset) == "custom" then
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
			return controls
		end,
	})
end

return AudioBackend
