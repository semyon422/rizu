-- Inline SVG icons: Lucide (ISC license) paths, Discord logo from Simple Icons (CC0).
-- Server-rendered so icons exist at first paint (no icon-font/JS flash, view-transition safe).

local icons = {
	search = [[<path d="m21 21-4.34-4.34" />  <circle cx="11" cy="11" r="8" />]],
	check = [[<path d="M20 6 9 17l-5-5" />]],
	x = [[<path d="M18 6 6 18" />  <path d="m6 6 12 12" />]],
	arrow_up = [[<path d="m5 12 7-7 7 7" />  <path d="M12 19V5" />]],
	arrow_down = [[<path d="M12 5v14" />  <path d="m19 12-7 7-7-7" />]],
	chevron_down = [[<path d="m6 9 6 6 6-6" />]],
	palette = [[<path d="M12 22a1 1 0 0 1 0-20 10 9 0 0 1 10 9 5 5 0 0 1-5 5h-2.25a1.75 1.75 0 0 0-1.4 2.8l.3.4a1.75 1.75 0 0 1-1.4 2.8z" />  <circle cx="13.5" cy="6.5" r=".5" fill="currentColor" />  <circle cx="17.5" cy="10.5" r=".5" fill="currentColor" />  <circle cx="6.5" cy="12.5" r=".5" fill="currentColor" />  <circle cx="8.5" cy="7.5" r=".5" fill="currentColor" />]],
	sun = [[<circle cx="12" cy="12" r="4" />  <path d="M12 2v2" />  <path d="M12 20v2" />  <path d="m4.93 4.93 1.41 1.41" />  <path d="m17.66 17.66 1.41 1.41" />  <path d="M2 12h2" />  <path d="M20 12h2" />  <path d="m6.34 17.66-1.41 1.41" />  <path d="m19.07 4.93-1.41 1.41" />]],
	moon = [[<path d="M20.985 12.486a9 9 0 1 1-9.473-9.472c.405-.022.617.46.402.803a6 6 0 0 0 8.268 8.268c.344-.215.825-.004.803.401" />]],
	monitor = [[<rect width="20" height="14" x="2" y="3" rx="2" />  <line x1="8" x2="16" y1="21" y2="21" />  <line x1="12" x2="12" y1="17" y2="21" />]],
	book = [[<path d="M4 19.5v-15A2.5 2.5 0 0 1 6.5 2H19a1 1 0 0 1 1 1v18a1 1 0 0 1-1 1H6.5a1 1 0 0 1 0-5H20" />]],
	book_text = [[<path d="M4 19.5v-15A2.5 2.5 0 0 1 6.5 2H19a1 1 0 0 1 1 1v18a1 1 0 0 1-1 1H6.5a1 1 0 0 1 0-5H20" />  <path d="M8 7h6" />  <path d="M8 11h6" />]],
	heart = [[<path d="M2 9.5a5.5 5.5 0 0 1 9.591-3.676.56.56 0 0 0 .818 0A5.49 5.49 0 0 1 22 9.5c0 2.29-1.5 4-3 5.5l-5.492 5.313a2 2 0 0 1-3 .019L5 15c-1.5-1.5-3-3.2-3-5.5" />]],
	users = [[<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2" />  <path d="M16 3.128a4 4 0 0 1 0 7.744" />  <path d="M22 21v-2a4 4 0 0 0-3-3.87" />  <circle cx="9" cy="7" r="4" />]],
	copy = [[<rect width="14" height="14" x="8" y="8" rx="2" ry="2" />  <path d="M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2" />]],
	clock = [[<circle cx="12" cy="12" r="10" />  <path d="M12 6v6l4 2" />]],
	key = [[<path d="m2 21 9.6-9.6" />  <path d="m7.5 15.5 2.3 2.3a1 1 0 0 1 0 1.4l-2.1 2.1a1 1 0 0 1-1.4 0L4 19" />  <circle cx="15.5" cy="7.5" r="5.5" />]],
	user = [[<path d="M19 21v-2a4 4 0 0 0-4-4H9a4 4 0 0 0-4 4v2" />  <circle cx="12" cy="7" r="4" />]],
	user_plus = [[<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2" />  <circle cx="9" cy="7" r="4" />  <line x1="19" x2="19" y1="8" y2="14" />  <line x1="22" x2="16" y1="11" y2="11" />]],
	user_x = [[<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2" />  <circle cx="9" cy="7" r="4" />  <line x1="17" x2="22" y1="8" y2="13" />  <line x1="22" x2="17" y1="8" y2="13" />]],
	at_sign = [[<circle cx="12" cy="12" r="4" />  <path d="M16 8v5a3 3 0 0 0 6 0v-1a10 10 0 1 0-4 8" />]],
	link = [[<path d="m11 6 1.5-1.5a5 5 0 0 1 8.415 3.51A5 5 0 0 1 19.5 11.5L18 13" />  <path d="m13 18-1.5 1.5a5 5 0 0 1-8.415-3.51A5 5 0 0 1 4.5 12.5L6 11" />  <path d="m9 15 6-6" />]],
	wrench = [[<path d="M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3.106-3.105c.32-.322.863-.22.983.218a6 6 0 0 1-8.259 7.057l-7.91 7.91a1 1 0 0 1-2.999-3l7.91-7.91a6 6 0 0 1 7.057-8.259c.438.12.54.662.219.984z" />]],
	pencil = [[<path d="M21.174 6.812a1 1 0 0 0-3.986-3.987L3.842 16.174a2 2 0 0 0-.5.83l-1.321 4.352a.5.5 0 0 0 .623.622l4.353-1.32a2 2 0 0 0 .83-.497z" />  <path d="m15 5 4 4" />]],
	square_pen = [[<path d="M12 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-7" />  <path d="M18.375 2.625a1 1 0 0 1 3 3l-9.013 9.014a2 2 0 0 1-.853.505l-2.873.84a.5.5 0 0 1-.62-.62l.84-2.873a2 2 0 0 1 .506-.852z" />]],
	award = [[<path d="m15.477 12.89 1.515 8.526a.5.5 0 0 1-.81.47l-3.58-2.687a1 1 0 0 0-1.197 0l-3.586 2.686a.5.5 0 0 1-.81-.469l1.514-8.526" />  <circle cx="12" cy="8" r="6" />]],
	globe = [[<circle cx="12" cy="12" r="10" />  <path d="M12 2a14.5 14.5 0 0 0 0 20 14.5 14.5 0 0 0 0-20" />  <path d="M2 12h20" />]],
	hand_fist = [[<path d="M12.035 17.012a3 3 0 0 0-3-3l-.311-.002a.72.72 0 0 1-.505-1.229l1.195-1.195A2 2 0 0 1 10.828 11H12a2 2 0 0 0 0-4H9.243a3 3 0 0 0-2.122.879l-2.707 2.707A4.83 4.83 0 0 0 3 14a8 8 0 0 0 8 8h2a8 8 0 0 0 8-8V7a2 2 0 1 0-4 0v2a2 2 0 1 0 4 0" />  <path d="M13.888 9.662A2 2 0 0 0 17 8V5a2 2 0 1 0-4 0" />  <path d="M9 5a2 2 0 1 0-4 0v5" />  <path d="M9 7V4a2 2 0 1 1 4 0v3.268" />]],
	id_card = [[<path d="M13 19a4 4 0 0 0-8 0" />  <path d="M16 10h2" />  <path d="M16 14h2" />  <circle cx="9" cy="12" r="3" />  <rect x="2" y="5" width="20" height="14" rx="2" />]],
	code_xml = [[<path d="m18 16 4-4-4-4" />  <path d="m6 8-4 4 4 4" />  <path d="m14.5 4-5 16" />]],
	download = [[<path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4" />  <polyline points="7 10 12 15 17 10" />  <line x1="12" x2="12" y1="15" y2="3" />]],
	link_2 = [[<path d="M9 17H7A5 5 0 0 1 7 7h2" />  <path d="M15 7h2a5 5 0 1 1 0 10h-2" />  <line x1="8" x2="16" y1="12" y2="12" />]],
	arrow_right = [[<path d="M5 12h14" />  <path d="m12 5 7 7-7 7" />]],
	eye = [[<path d="M1 12s4-8 11-8 11 8 11 8-4 8-11 8-11-8-11-8z" />  <circle cx="12" cy="12" r="3" />]],
	eye_off = [[<path d="M17.94 17.94A10.07 10.07 0 0 1 12 20c-7 0-11-8-11-8a18.45 18.45 0 0 1 5.06-5.94" />  <path d="M9.9 4.24A9.12 9.12 0 0 1 12 4c7 0 11 8 11 8a18.5 18.5 0 0 1-2.16 3.19" />  <path d="M14.12 14.12a3 3 0 1 1-4.24-4.24" />  <line x1="1" y1="1" x2="23" y2="23" />]],
	menu = [[<line x1="4" x2="20" y1="6" y2="6" />  <line x1="4" x2="20" y1="12" y2="12" />  <line x1="4" x2="20" y1="18" y2="18" />]],
}

-- Filled (brand) icons: name -> inner markup, rendered with fill instead of stroke.
local filled_icons = {
	discord = [[<title>Discord</title><path d="M20.317 4.3698a19.7913 19.7913 0 00-4.8851-1.5152.0741.0741 0 00-.0785.0371c-.211.3753-.4447.8648-.6083 1.2495-1.8447-.2762-3.68-.2762-5.4868 0-.1636-.3933-.4058-.8742-.6177-1.2495a.077.077 0 00-.0785-.037 19.7363 19.7363 0 00-4.8852 1.515.0699.0699 0 00-.0321.0277C.5334 9.0458-.319 13.5799.0992 18.0578a.0824.0824 0 00.0312.0561c2.0528 1.5076 4.0413 2.4228 5.9929 3.0294a.0777.0777 0 00.0842-.0276c.4616-.6304.8731-1.2952 1.226-1.9942a.076.076 0 00-.0416-.1057c-.6528-.2476-1.2743-.5495-1.8722-.8923a.077.077 0 01-.0076-.1277c.1258-.0943.2517-.1923.3718-.2914a.0743.0743 0 01.0776-.0105c3.9278 1.7933 8.18 1.7933 12.0614 0a.0739.0739 0 01.0785.0095c.1202.099.246.1981.3728.2924a.077.077 0 01-.0066.1276 12.2986 12.2986 0 01-1.873.8914.0766.0766 0 00-.0407.1067c.3604.698.7719 1.3628 1.225 1.9932a.076.076 0 00.0842.0286c1.961-.6067 3.9495-1.5219 6.0023-3.0294a.077.077 0 00.0313-.0552c.5004-5.177-.8382-9.6739-3.5485-13.6604a.061.061 0 00-.0312-.0286zM8.02 15.3312c-1.1825 0-2.1569-1.0857-2.1569-2.419 0-1.3332.9555-2.4189 2.157-2.4189 1.2108 0 2.1757 1.0952 2.1568 2.419 0 1.3332-.9555 2.4189-2.1569 2.4189zm7.9748 0c-1.1825 0-2.1569-1.0857-2.1569-2.419 0-1.3332.9554-2.4189 2.1569-2.4189 1.2108 0 2.1757 1.0952 2.1568 2.419 0 1.3332-.946 2.4189-2.1568 2.4189Z"/>]],
}

---@param name string lucide icon name, or a filled brand name (discord)
---@param class? string extra class(es)
---@param attrs? string extra attributes, verbatim (developer-controlled, e.g. Alpine x-show)
---@return string
return function(name, class, attrs)
	local inner = icons[name:gsub("-", "_")]
	local filled = false

	if not inner then
		inner = filled_icons[name]
		filled = inner ~= nil
	end

	if not inner then
		error(("unknown icon '%s'"):format(tostring(name)))
	end

	class = "lucide-icon" .. (class and (" " .. class) or "")
	attrs = attrs and (" " .. attrs) or ""

	if filled then
		return ([[<svg xmlns="http://www.w3.org/2000/svg" width="1em" height="1em" viewBox="0 0 24 24" fill="currentColor" class="%s" aria-hidden="true"%s>%s</svg>]]):format(class, attrs, inner)
	end

	return ([[<svg xmlns="http://www.w3.org/2000/svg" width="1em" height="1em" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="%s" aria-hidden="true"%s>%s</svg>]]):format(class, attrs, inner)
end
