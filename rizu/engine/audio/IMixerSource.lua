local ISource = require("rizu.engine.audio.ISource")

---@class rizu.engine.audio.IMixerSource: rizu.audio.ISource
---@operator call: rizu.engine.audio.IMixerSource
local IMixerSource = ISource + {}

---@param data string
---@param uses integer?
function IMixerSource:prepare(data, uses) end

---@param data string
---@param volume number?
---@param offset number?
function IMixerSource:playSample(data, volume, offset) end

return IMixerSource
