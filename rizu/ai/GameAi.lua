local brand = require("brand")
local json = require("web.json")
local utf8validate = require("utf8validate")

local McpServer = require("mcp.Server")
local OpenAiAgent = require("ai.openai.Agent")
local AiChatModel = require("rizu.ai.ChatModel")
local AiProviderManager = require("rizu.ai.ProviderManager")
local GetToolFailuresTool = require("rizu.ai.GetToolFailuresTool")
local InspectRuntimeTool = require("rizu.ai.InspectRuntimeTool")
local LuaEvalTool = require("rizu.ai.LuaEvalTool")
local ReadFileTool = require("rizu.ai.ReadFileTool")
local SearchSourceTool = require("rizu.ai.SearchSourceTool")
local SourceLocationTool = require("rizu.ai.SourceLocationTool")
local ToolFailureLog = require("rizu.ai.ToolFailureLog")
local McpSessionStore = require("rizu.ai.McpSessionStore")
local RestartTool = require("rizu.ai.RestartTool")
local RuntimeStateTool = require("rizu.ai.RuntimeStateTool")
local ScreenshotTool = require("rizu.ai.ScreenshotTool")
local AiSystemPrompt = require("rizu.ai.SystemPrompt")
local NeedleModel = require("rizu.ai.NeedleModel")
local NeedleGpuProbe = require("rizu.ai.NeedleGpuProbe")
local NeedleGpuEncoderProbe = require("rizu.ai.NeedleGpuEncoderProbe")

local GameAi = {}

---@param surface "agent"|"mcp"
---@param name string?
---@param arguments any
---@param err string
---@param failure_log rizu.ai.ToolFailureLog
local function logToolFailure(failure_log, surface, name, arguments, err)
	failure_log:add(surface, name, arguments, err)
	local ok, encoded = pcall(json.encode, {
		surface = surface,
		tool = name,
		arguments = arguments,
		error = err,
	})
	print("AI tool failure: " .. utf8validate(ok and encoded or tostring(err)))
end

---@param game rizu.game.GameController
function GameAi.load(game)
	local configs = game.configModel.configs
	game.aiToolFailureLog = ToolFailureLog()
	game.aiProviderManager = AiProviderManager({
		config = configs.ai,
		credentials = configs.ai_auth,
		scheduler = game.network.scheduler,
		request = function(url, body, options)
			return game.network:request(url, body, options)
		end,
		open_stream = function(url, options)
			return game.network:openStream(url, options)
		end,
		open_url = function(url) return love.system.openURL(url) end,
		save_config = function() game.configModel:write("ai") end,
		save_credentials = function() game.configModel:write("ai_auth") end,
	})
	local ai_tools = {
		SearchSourceTool(game.fs),
		InspectRuntimeTool(game),
		GetToolFailuresTool(game.aiToolFailureLog),
		SourceLocationTool(game),
		ReadFileTool(game.fs),
		LuaEvalTool(game),
	}
	if game.aiProviderManager:hasModels() then
		local ai_agent = OpenAiAgent(game.aiProviderManager:getClient(), ai_tools, {
			streaming = true,
			max_tool_rounds = 50,
			on_tool_failure = function(name, arguments, err)
				logToolFailure(game.aiToolFailureLog, "agent", name, arguments, err)
			end,
		})
		game.aiChatModel = AiChatModel(ai_agent, AiSystemPrompt, {provider_manager = game.aiProviderManager})
	end
	game.needleModel = NeedleModel(configs.needle)
	game.needleGpuProbe = NeedleGpuProbe()
	game.needleGpuEncoderProbe = NeedleGpuEncoderProbe()
	local mcp_config = configs.mcp
	if mcp_config.enabled then
		local mcp_session_store = McpSessionStore()
		local mcp_tools = {
			RuntimeStateTool(game),
			ScreenshotTool(game),
			RestartTool(),
		}
		for _, tool in ipairs(ai_tools) do
			table.insert(mcp_tools, tool)
		end
		game.mcpServer = McpServer(game.network.scheduler, mcp_tools, {
			host = mcp_config.host,
			port = mcp_config.port,
			token = mcp_config.token,
			on_tool_failure = function(name, arguments, err)
				logToolFailure(game.aiToolFailureLog, "mcp", name, arguments, err)
			end,
			session_id_generator = function()
				return mcp_session_store:generateId()
			end,
			session_store = mcp_session_store,
			server_info = {
				name = brand.name,
				version = "dev",
				description = "MCP access to the running game",
			},
		})
		local ok, err = game.mcpServer:start()
		if not ok then
			print(("MCP server failed to start: %s"):format(err))
			game.mcpServer = nil
		end
	end
end

---@param game rizu.game.GameController
function GameAi.update(game)
	if game.needleModel then game.needleModel:update() end
	if game.needleGpuProbe then game.needleGpuProbe:update() end
	if game.needleGpuEncoderProbe then game.needleGpuEncoderProbe:update() end
end

---@param game rizu.game.GameController
function GameAi.unload(game)
	if game.mcpServer then
		game.mcpServer:stop()
	end
	if game.aiChatModel then
		game.aiChatModel:unload()
	end
	if game.needleModel then
		game.needleModel:unload()
	end
	if game.needleGpuProbe then game.needleGpuProbe:release() end
	if game.needleGpuEncoderProbe then game.needleGpuEncoderProbe:release() end
end

return GameAi
