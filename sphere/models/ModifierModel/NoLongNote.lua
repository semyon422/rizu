local Modifier = require("sphere.models.ModifierModel.Modifier")

---@class sphere.NoLongNote: sphere.Modifier
---@operator call: sphere.NoLongNote
local NoLongNote = Modifier + {}

NoLongNote.name = "NoLongNote"
NoLongNote.shortName = "NLN"

NoLongNote.description = "Remove long notes"

---@param config table
---@param chart chart.Chart
function NoLongNote:apply(config, chart)
	chart.notes = chart.notes:toTaps({hold = true, laser = true})
end

return NoLongNote
