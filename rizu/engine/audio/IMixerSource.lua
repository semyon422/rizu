local ISource = require("rizu.engine.audio.ISource")

---@class rizu.engine.audio.IMixerSource: rizu.audio.ISource
---@operator call: rizu.engine.audio.IMixerSource
local IMixerSource = ISource + {}

---@param data string
function IMixerSource:prepare(data) end

---@param data string
---@param volume number?
---@param offset number?
function IMixerSource:playSample(data, volume, offset) end

return IMixerSource
