local User = require("sea.access.User")
local types = require("sea.shared.types")

---@class sea.UserInsecure: sea.User
---@operator call: sea.UserInsecure
---@field email string
---@field password string
local UserInsecure = User + {}

---@return sea.User
function UserInsecure:hideCredentials()
	self.email = nil
	self.password = nil
	return setmetatable(self, User)
end

---@return true?, string?
function UserInsecure:validateRegister()
	if not types.email(self.email) then
		return nil, "invalid email"
	end
	if not types.password(self.password) then
		return nil, "invalid new password"
	end
	local ok, err = types.name(self.name)
	if not ok then
		return nil, "name is " .. err
	end
	if not self.name:find("%S") or self.name:find("%c") then
		return nil, "invalid name"
	end
	return true
end

return UserInsecure
