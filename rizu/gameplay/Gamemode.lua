local class = require("class")
local table_util = require("table_util")

---Everything gameplay needs to know about one gamemode. Modes share audio, time,
---pauses and the replay frame format; the rest is theirs.
---Descriptors are singletons: call their methods on the class itself.
---They are also loaded by the chart worker thread: keep top-level requires light.
---@class rizu.gameplay.Gamemode
---@field name string
---@field restore (fun(self: rizu.gameplay.Gamemode, ctx: sea.ComputeContext, base: sea.ReplayBase|rizu.gameplay.ReplayBase, data: table?))?
---@field configurePlay (fun(self: rizu.gameplay.Gamemode, settings: rizu.config.Config, base: sea.ReplayBase|rizu.gameplay.ReplayBase, meta: sea.Chartmeta))?
---@field matchesFile (fun(self: rizu.gameplay.Gamemode, filename: string, meta: sea.Chartmeta): boolean)?
---@field ReplayBase rizu.gameplay.ReplayBase|sea.ReplayBase Class of this gamemode's replay base.
---@field osu_skin_key string? Settings key for imported osu! skins.
---@field hitsounds string? Fallback samples relative to the package root.
---@field builtin_skin rizu.skin.Skin?
---@field osu_skin_per_input boolean?
---@field createRenderer (fun(self: rizu.gameplay.Gamemode, game: rizu.game.GameController, skin: rizu.skin.Skin?, input_mode: string, screen: rizu.skin.Screen, config: rizu.skin.SkinConfig, config_path: string): rizu.gameplay.views.PlayfieldRenderer)?
---@field renderer string? Renderer module loaded on the main thread.
---@field deferred_input boolean Inputs carry their own timestamps and are resolved before deadlines.
---@field uses_pointer boolean
---@field resource_paths string[] Searched for chart resources after the chart directory.
local Gamemode = class()

Gamemode.ReplayBase = require("rizu.gameplay.ReplayBase")
---@type table
Gamemode.bindings = {}
---@type table
Gamemode.settings = {}
Gamemode.deferred_input = true
Gamemode.uses_pointer = false
Gamemode.resource_paths = {"userdata/hitsounds"}

---Makes this gamemode's replay base out of one of any gamemode, or out of its plain data.
---Only the rate carries over between gamemodes.
---@param source rizu.gameplay.ReplayBase|sea.ReplayBase
---@return rizu.gameplay.ReplayBase|sea.ReplayBase
function Gamemode:createReplayBase(source)
	local base = self.ReplayBase()
	if source.mode == self.name then
		table_util.copy(source, base)
	else
		base.rate = source.rate
	end
	return base
end

---@param source rizu.gameplay.ReplayBase|sea.ReplayBase
---@return rizu.gameplay.ReplayBase|sea.ReplayBase
function Gamemode:getReplayBase(source)
	if self.ReplayBase * source then
		return source
	end
	return self:createReplayBase(source)
end

---@param chart chart.Chart
---@param replay_base rizu.gameplay.ReplayBase|sea.ReplayBase
---@param meta sea.Chartmeta
---@param config rizu.GameplayChartConfig
---@return rizu.gameplay.Gameplay.Bounds bounds
---@return sea.ModifiersMetaState? state
---@return chart.DiffcalcContext? difficulty
---@return table? mode_data Plain data for restore() on the main thread.
function Gamemode:prepare(chart, replay_base, meta, config)
	error("not implemented")
end

---@param replay_base (rizu.gameplay.ReplayBase|sea.ReplayBase)?
---@return rizu.RhythmEngine
function Gamemode:createEngine(replay_base)
	error("not implemented")
end

---@class rizu.gameplay.GamemodeInput
---@field transform fun(self: rizu.gameplay.GamemodeInput, event: table): rizu.VirtualInputEvent?
---@field move (fun(self: rizu.gameplay.GamemodeInput, x: number, y: number): rizu.VirtualInputEvent)? Pointer modes only.

---Translates raw window events into the virtual inputs the engine and replays use.
---@param input_config table
---@param input_mode string
---@return rizu.gameplay.GamemodeInput
function Gamemode:createInput(input_config, input_mode)
	error("not implemented")
end

---Applies the play settings only this gamemode understands.
---@param engine rizu.RhythmEngine
---@param replay_base rizu.gameplay.ReplayBase|sea.ReplayBase
---@param settings rizu.config.Config
---@param mode_settings table
function Gamemode:configureEngine(engine, replay_base, settings, mode_settings) end

return Gamemode
