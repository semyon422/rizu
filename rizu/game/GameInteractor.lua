local class = require("class")
local thread = require("thread")

---@class rizu.GameInteractor
---@operator call: rizu.GameInteractor
local GameInteractor = class()

---@param game rizu.game.GameController
function GameInteractor:new(game)
	self.game = game
end

---@return boolean loaded
function GameInteractor:loadGameplaySelectedChartAsync()
	local game = self.game
	return game.gameplayInteractor:loadGameplayAsync(game.chartSelector.chartview)
end

---@param itemIndex integer?
function GameInteractor:loadScoreAsync(itemIndex)
	local game = self.game

	local scoreEntry = game.scoreSelector.chartplay
	if itemIndex then
		scoreEntry = game.scoreSelector.store.items[itemIndex]
	end

	thread.coro(function()
		game.resultController:replayNoteChartAsync("result", scoreEntry)
	end)()

	if itemIndex then
		game.scoreSelector:scrollScore(nil, itemIndex)
	end
end

return GameInteractor
