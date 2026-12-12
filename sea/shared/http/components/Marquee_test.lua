local Marquee = require("sea.shared.http.components.Marquee")

local test = {}

---@param t testing.T
function test.repeats_items_four_times(t)
	local html = Marquee({"One", "Two"})

	local count = 0
	for _ in html:gmatch([[class="marquee%-item"]]) do
		count = count + 1
	end
	t:eq(count, 8)
	t:ne(html:find([[class="marquee"]], 1, true), nil)
	t:ne(html:find([[class="marquee-track"]], 1, true), nil)
end

---@param t testing.T
function test.extra_class_and_escaping(t)
	local html = Marquee({[[<script>alert(1)</script>]]}, "marquee--gold")

	t:ne(html:find([[class="marquee marquee--gold"]], 1, true), nil)
	t:eq(html:find("<script>", 1, true), nil)
	t:ne(html:find("&lt;script&gt;", 1, true), nil)
end

return test
