local Chartplay = require("sea.chart.Chartplay")

---@class sea.Chartplayview: sea.Chartplay
---@operator call: sea.Chartplayview
---@field chartplay_id integer
---@field chartdiff_id integer
---@field chartmeta_id integer
---@field difftable_id integer
---@field difftable_level number
---@field chartmeta_level number
---@field chartmeta_timings sea.Timings
---@field chartmeta_healths sea.Healths
---@field chartmeta_inputmode string
---@field chartdiff_inputmode string
---@field notes_count integer
---@field chartdiff sea.Chartdiff?
---@field chartmeta sea.Chartmeta?
local Chartplayview = Chartplay + {}

---Fields returned to the local profile score list, including chart metadata.
---@class sea.Chartplayview.LocalProfileScore
---@field id integer
---@field hash string
---@field index integer
---@field title string
---@field artist string
---@field chart_name string
---@field chartdiff_inputmode string
---@field mode string
---@field pass boolean
---@field accuracy number
---@field rate number
---@field modifiers table[]
---@field created_at integer
---@field rating_rizu number
---@field rating_speed number?
---@field rating_stamina number?
---@field rating_jacks number?
---@field rating_technical number?

return Chartplayview
