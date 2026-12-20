local FilePicker = require("rizu.files.FilePicker")
local AudioFilePicker = require("rizu.mapperatorinator.AudioFilePicker")

local audio_file_picker = AudioFilePicker()

-- Returns commands specific to this user interface.
---@param ui ui.UserInterface
---@return rizu.command.Command[]
return function(ui)
	local commands = {
		{
			id = "ui.global.open_chart",
			title = "Open Chart",
			description = "Play an .osu or .ksh file from disk without importing it or saving a score",
			callback = function()
				local screen = ui.screen_manager.input_screen
				if screen == ui.chart_loading or screen == ui.gameplay then return end
				local title = ui.localization:get("command.open_chart")
				FilePicker():open(title, {["osu!"] = "osu", ["K-Shoot MANIA"] = "ksh"}, function(path, err)
					if err then
						ui.api.notifications:post("error", "open_chart", title, err)
					elseif path and ui.screen_manager.input_screen == screen then
						ui.play_options = {path = path}
						ui.skin_editor = false
						ui:setScreen(ui.chart_loading, screen == ui.song_select)
					end
				end)
			end,
		},
		{
			id = "ui.global.mapperatorinator",
			title = "Mapperatorinator: Generate Chart",
			description = "Selects audio and opens AI beatmap generation settings",
			callback = function()
				audio_file_picker:pick(function(path, err)
					if err then
						ui.mapperatorinator_workflow.status = err
						ui.modal_manager:attachMapperatorinator()
					elseif path then
						ui.modal_manager.mapperatorinator:setAudioPath(path)
						ui.modal_manager:attachMapperatorinator()
					end
				end)
			end,
		},
		{
			id = "ui.global.video_export",
			title = "Export: Chart Preview Animation",
			description = "Saves the notes preview of the selected chart as an animated WebP without audio (needs ffmpeg)",
			callback = function()
				ui.modal_manager:attachVideoExport()
			end,
		},
		{
			id = "ui.global.toggle_fps",
			title = "FPS: Toggle",
			description = "Toggles the FPS overlay",
			callback = function()
				local show_fps = ui.config:getBoolean("show_fps")
				ui.config:setBoolean("show_fps", not show_fps)
			end,
		},
	}
	return commands
end
