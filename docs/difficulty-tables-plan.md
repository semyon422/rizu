# Difficulty storage

The difficulty values of a chart live in `chartdiffs` columns, one per calculator:

- `enps_diff`, the ENPS rating;
- `osu_diff`, the osu!mania star rating;
- `rizu_diff`, Rizu Difficulty on the MSD scale.

`select.diff_column` holds one of those columns directly, and `QueryFragments.getDifficultyField` prefixes it with `chartdiffs.`, so filtering and sorting need no join. `rizu_diff` is NULL for keymodes Rizu Difficulty does not rate.

The calculators are fixed parts of the game, `chart.EnpsDiffcalc`, `chart.OsuDiffcalc` and `chart.RizuDiffcalc`, run by `chart.DifficultyModel` together with the notes, preview and metadata diffcalcs. There is no plugin calculator registry and no generic per-chart difficulty table: a new calculator is a new column and a new diffcalc.

## Play ratings

When saving or replaying a score, `rizu.engine.ChartplayComputedFactory` rescores the events with osu!mania V2 at OD8.5 in every keymode. This counts hold releases. At 96% a play earns the chart's Rizu difficulty.

`PatternDiffcalc.skillsetDifficulties` weights each skillset's mean section difficulty by `share / (share + 0.05)`. It scales the strongest result to the overall chart difficulty and the others proportionally. Absent skills score zero. It also groups the sections by their strongest skillset.

For the overall difficulty and each present skill, `chart.scoring.rizu_play_rating` adds `4 * ln(4.1 / (100.1 - accuracy_percent))` using the same whole-play V2 accuracy. Both losses include 0.1 percentage points. The rating has a floor of zero and a maximum gain of two points, so scores from about 97.61% through 100% earn the same bonus.

The 4K short-note calculator discounts adjacent chords sharing exactly one lane and rewards two successive transitions with repeated keys. The weights taper from full at 135 ms to zero at 180 ms. The same factor scales the short-note curve before combining it with the unchanged LN component. Dan estimates use the 1× REFORM section ratings in `RizuDifficulty.dan_tables`, independent of course OD.

The player's Rizu rating gives half its weight to the average of the best 20 `rating_rizu` scores. The other half comes from the mean of the independent top 20 averages for `rating_speed`, `rating_stamina`, `rating_jacks` and `rating_technical`. Each list counts one best play per chart and fills missing slots with zeros.

`chartplay_ratings (chartplay_id, calculator, key, value)` stores what a calculator rates a play, one row per named value: `calculator` is its name, such as `"rizu"`, and `key` the value name, such as `"speed"`, `"stamina"`, `"chordjack"` or `"technical"`. It accepts any calculator and any number of values, unlike the fixed chart columns. The table has no writer yet; it is there for play rating systems with more than one value.

## Patterns

The top skillset and the two most significant patterns live in `chartdiff` columns, made by `chart.PatternDiffcalc` from the chart notes and the labels of `chart.scoring.pattern_classifier`, alongside the other difficulties. `rizu.library.Library:getChartPatterns` reads them back for the UI. Bump `DifficultyModel.version` when any of them changes: at startup the library compares it with `scores.difficulty_version` and recomputes every chartdiff once.
