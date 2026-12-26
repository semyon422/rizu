local View = require("gui.View")

local test = {}

---@param t testing.T
function test.new_view_has_no_parent(t)
	local v = View()
	t:eq(v.parent, nil)
end

---@param t testing.T
function test.new_view_has_empty_children(t)
	local v = View()
	t:eq(#v.children, 0)
end

---@param t testing.T
function test.add_sets_parent_and_appends(t)
	local parent = View()
	local child = View()

	local ret = parent:add(child)

	t:eq(child.parent, parent)
	t:eq(#parent.children, 1)
	t:eq(parent.children[1], child)
	t:eq(ret, child)
end

---@param t testing.T
function test.add_preserves_sibling_order(t)
	local parent = View()
	local a = View()
	local b = View()
	local c = View()

	parent:add(a)
	parent:add(b)
	parent:add(c)

	t:eq(#parent.children, 3)
	t:eq(parent.children[1], a)
	t:eq(parent.children[2], b)
	t:eq(parent.children[3], c)
end

---@param t testing.T
function test.add_self_is_error(t)
	local v = View()
	t:has_error(function()
		v:add(v)
	end)
end

---@param t testing.T
function test.add_direct_ancestor_is_cycle(t)
	local a = View()
	local b = View()
	a:add(b)

	t:has_error(function()
		b:add(a)
	end)
end

---@param t testing.T
function test.add_deep_ancestor_is_cycle(t)
	local a = View()
	local b = View()
	local c = View()
	a:add(b)
	b:add(c)

	t:has_error(function()
		c:add(a)
	end)
end

---@param t testing.T
function test.add_reparents_from_old_parent(t)
	local a = View()
	local b = View()
	local child = View()
	a:add(child)

	b:add(child)

	t:eq(child.parent, b)
	t:eq(#a.children, 0)
	t:eq(#b.children, 1)
	t:eq(b.children[1], child)
end

---@param t testing.T
function test.add_to_same_parent_moves_to_end(t)
	local parent = View()
	local a = View()
	local b = View()
	local c = View()
	parent:add(a)
	parent:add(b)
	parent:add(c)

	parent:add(a)

	t:eq(#parent.children, 3)
	t:eq(parent.children[1], b)
	t:eq(parent.children[2], c)
	t:eq(parent.children[3], a)
	t:eq(a.parent, parent)
end

---@param t testing.T
function test.insert_places_child_at_index(t)
	local parent = View()
	local a = parent:add(View())
	local c = parent:add(View())
	local b = View()

	local result = parent:insert(2, b)

	t:eq(result, b)
	t:tdeq(parent.children, {a, b, c})
	t:eq(b.parent, parent)
end

---@param t testing.T
function test.insert_reparents_at_index(t)
	local old_parent = View()
	local new_parent = View()
	local child = old_parent:add(View())
	local sibling = new_parent:add(View())

	new_parent:insert(1, child)

	t:eq(#old_parent.children, 0)
	t:tdeq(new_parent.children, {child, sibling})
	t:eq(child.parent, new_parent)
end

---@param t testing.T
function test.insert_rejects_invalid_indices_without_mutation(t)
	local parent = View()
	local child = View()
	local invalid = {0, 2, 1.5, 0 / 0, "1"}

	for _, index in ipairs(invalid) do
		t:has_error(function()
			parent:insert(index, child)
		end)
	end
	t:eq(child.parent, nil)
	t:eq(#parent.children, 0)
end

---@param t testing.T
function test.insert_existing_child_moves_without_detaching(t)
	local parent = View()
	local a = parent:add(View())
	local b = parent:add(View())
	local c = parent:add(View())

	parent:insert(1, c)

	t:tdeq(parent.children, {c, a, b})
	t:eq(c.parent, parent)
	t:eq(c.detached, false)
end

---@param t testing.T
function test.move_reorders_forward_and_backward(t)
	local parent = View()
	local a = parent:add(View())
	local b = parent:add(View())
	local c = parent:add(View())

	parent:move(a, 3)
	t:tdeq(parent.children, {b, c, a})
	parent:move(a, 1)
	t:tdeq(parent.children, {a, b, c})
end

---@param t testing.T
function test.move_rejects_non_child_and_invalid_indices(t)
	local parent = View()
	local child = parent:add(View())
	local orphan = View()

	t:has_error(function()
		parent:move(orphan, 1)
	end)
	for _, index in ipairs({0, 2, 1.5, "1"}) do
		t:has_error(function()
			parent:move(child, index)
		end)
	end
	t:tdeq(parent.children, {child})
end

---@param t testing.T
function test.remove_clears_parent_and_removes(t)
	local parent = View()
	local child = View()
	parent:add(child)

	parent:remove(child)

	t:eq(child.parent, nil)
	t:eq(child.screen, nil)
	t:eq(#parent.children, 0)
end

---@param t testing.T
function test.remove_preserves_sibling_order(t)
	local parent = View()
	local a = View()
	local b = View()
	local c = View()
	parent:add(a)
	parent:add(b)
	parent:add(c)

	parent:remove(b)

	t:eq(#parent.children, 2)
	t:eq(parent.children[1], a)
	t:eq(parent.children[2], c)
end

---@param t testing.T
function test.remove_non_child_is_error(t)
	local parent = View()
	local orphan = View()

	t:has_error(function()
		parent:remove(orphan)
	end)
end

---@param t testing.T
function test.remove_unparented_is_error(t)
	local parent = View()
	local loose = View()

	t:has_error(function()
		parent:remove(loose)
	end)
end

---@param t testing.T
function test.remove_from_wrong_parent_is_error(t)
	local a = View()
	local b = View()
	local child = View()
	a:add(child)

	t:has_error(function()
		b:remove(child)
	end)

	t:eq(child.parent, a)
	t:eq(#a.children, 1)
end

-- ===========================================================================
-- Layout: resolution (§3)
-- ===========================================================================

local function newSizedRoot(w, h)
	local root = View()
	root.width = w
	root.height = h
	return root
end

---@param t testing.T
function test.relayout_does_not_error_on_root_only(t)
	local root = newSizedRoot(100, 100)
	root:relayout()
	t:eq(root.width, 100)
	t:eq(root.height, 100)
end

---@param t testing.T
function test.default_rect_is_empty(t)
	local root = newSizedRoot(100, 100)
	local child = View()
	root:add(child)

	root:relayout()

	t:eq(child.x, 0)
	t:eq(child.y, 0)
	t:eq(child.width, 0)
	t:eq(child.height, 0)
end

---@param t testing.T
function test.setRect_preserves_geometry_through_relayout(t)
	local root = newSizedRoot(100, 100)
	local child = View()
	child:setRect(10, 20, 100, 50)
	root:add(child)

	root:relayout()

	t:eq(child.x, 10)
	t:eq(child.y, 20)
	t:eq(child.width, 100)
	t:eq(child.height, 50)
end

---@param t testing.T
function test.rejects_invalid_rect(t)
	local view = View()
	t:has_error(function() view:setRect(0, 0, -1, 10) end)
	t:has_error(function() view:setRect(0, math.huge, 10, 10) end)
end

-- ===========================================================================
-- Layout: world transform composition (§4)
-- ===========================================================================

---@param t testing.T
function test.root_world_transform_is_identity_at_origin(t)
	local root = newSizedRoot(100, 100)
	root:relayout()

	local x0, y0 = root.world_transform:transformPoint(0, 0)
	local x1, y1 = root.world_transform:transformPoint(100, 100)
	t:aeq(x0, 0, 1e-9)
	t:aeq(y0, 0, 1e-9)
	t:aeq(x1, 100, 1e-9)
	t:aeq(y1, 100, 1e-9)
end

---@param t testing.T
function test.child_world_origin_matches_resolved_xy(t)
	local root = newSizedRoot(100, 100)
	local child = View()
	child:setRect(10, 20, 30, 40)
	root:add(child)

	root:relayout()

	local wx, wy = child:getWorldPosition()
	t:aeq(wx, 10, 1e-9)
	t:aeq(wy, 20, 1e-9)
end

---@param t testing.T
function test.visual_offset_shifts_world_origin_only(t)
	local root = newSizedRoot(100, 100)
	local child = View()
	child:setRect(10, 20, 30, 40)
	child.offset_x = 5
	child.offset_y = 7
	root:add(child)

	root:relayout()

	local wx, wy = child:getWorldPosition()
	t:aeq(wx, 15, 1e-9)
	t:aeq(wy, 27, 1e-9)
	t:eq(child.x, 10)
	t:eq(child.y, 20)
end

---@param t testing.T
function test.nested_world_transforms_compose(t)
	local root = newSizedRoot(100, 100)
	local a = View()
	a:setRect(10, 10, 10, 10)
	root:add(a)

	local b = View()
	b:setRect(10, 10, 10, 10)
	a:add(b)

	root:relayout()

	local wx, wy = b:getWorldPosition()
	t:aeq(wx, 20, 1e-9)
	t:aeq(wy, 20, 1e-9)
end

---@param t testing.T
function test.scale_2x_doubles_world_corner_distance(t)
	local root = newSizedRoot(100, 100)
	local child = View()
	child:setRect(10, 10, 50, 50)
	child.scale_x = 2
	child.scale_y = 2
	root:add(child)

	root:relayout()

	local cx, cy = child.world_transform:transformPoint(child.width, child.height)
	t:aeq(cx, 110, 1e-9)
	t:aeq(cy, 110, 1e-9)
end

---@param t testing.T
function test.pivot_does_not_shift_origin_without_rotation_or_scale(t)
	local root = newSizedRoot(100, 100)
	local child = View()
	child:setRect(10, 20, 30, 40)
	child.pivot = {0.5, 0.5}
	root:add(child)

	root:relayout()

	local wx, wy = child:getWorldPosition()
	t:aeq(wx, 10, 1e-9)
	t:aeq(wy, 20, 1e-9)
end

---@param t testing.T
function test.rotation_pi_around_center_swaps_corners(t)
	local root = newSizedRoot(100, 100)
	local child = View()
	child:setRect(0, 0, 50, 50)
	child.pivot = {0.5, 0.5}
	child.rotation = math.pi
	root:add(child)

	root:relayout()

	local wx, wy = child.world_transform:transformPoint(0, 0)
	t:aeq(wx, 50, 1e-3)
	t:aeq(wy, 50, 1e-3)
end

---@param t testing.T
function test.getWorldPosition_matches_transformPoint_zero_zero(t)
	local root = newSizedRoot(100, 100)
	local child = View()
	child:setRect(7, 13, 23, 27)
	root:add(child)

	root:relayout()

	local px, py = child.world_transform:transformPoint(0, 0)
	local gx, gy = child:getWorldPosition()
	t:aeq(px, gx, 1e-9)
	t:aeq(py, gy, 1e-9)
end

-- ===========================================================================
-- Clipping (§8.2)
-- ===========================================================================

---@param t testing.T
function test.clip_applies_to_view_and_descendants(t)
	local root = newSizedRoot(200, 200)
	local clip = root:add(View():setRect(10, 20, 100, 80))
	clip:setClip(true)
	local child = clip:add(View():setRect(0, 0, clip.width, clip.height))
	root:relayout()

	t:tdeq(clip.clip_rect, {10, 20, 100, 80})
	t:tdeq(child.clip_rect, {10, 20, 100, 80})
end

---@param t testing.T
function test.nested_clips_intersect(t)
	local root = newSizedRoot(200, 200)
	local outer = root:add(View():setRect(10, 10, 100, 100))
	outer:setClip(true)
	local inner = outer:add(View():setRect(50, 50, 100, 100))
	inner:setClip(true)
	local child = inner:add(View():setRect(0, 0, inner.width, inner.height))
	root:relayout()

	t:tdeq(inner.clip_rect, {60, 60, 50, 50})
	t:tdeq(child.clip_rect, {60, 60, 50, 50})
end

---@param t testing.T
function test.clip_follows_visual_transform_without_layout(t)
	local root = newSizedRoot(200, 200)
	local clip = root:add(View():setRect(10, 20, 100, 80))
	clip:setClip(true)
	local child = clip:add(View():setRect(0, 0, clip.width, clip.height))
	root:relayout()

	clip:setOffset(5, 7)

	t:tdeq(child.clip_rect, {15, 27, 100, 80})
end

---@param t testing.T
function test.rotated_clip_errors(t)
	local root = newSizedRoot(200, 200)
	local clip = root:add(View():setRect(10, 20, 100, 80))
	clip:setClip(true)
	clip.rotation = 0.1
	clip:add(View():setRect(0, 0, clip.width, clip.height))

	t:has_error(function()
		root:relayout()
	end)
end

-- ===========================================================================
-- Visual setters and subtree composition (§4)
-- ===========================================================================

---@param t testing.T
function test.visual_offset_setter_recomposes_descendants_without_layout(t)
	local root = newSizedRoot(100, 100)
	local parent = View()
	parent:setRect(0, 0, 20, 20)
	local child = View()
	child:setRect(5, 7, 5, 5)
	root:add(parent)
	parent:add(child)
	root:relayout()
	local resolved_x = parent.x

	local returned = parent:setOffset(10, 20)

	local x, y = child:getWorldPosition()
	t:eq(returned, parent)
	t:eq(parent.x, resolved_x)
	t:aeq(x, 15, 1e-9)
	t:aeq(y, 27, 1e-9)
end

---@param t testing.T
function test.opacity_setter_composes_effective_opacity_and_presence(t)
	local root = newSizedRoot(100, 100)
	local parent = View()
	local child = View()
	root:add(parent)
	parent:add(child)
	root:relayout()

	parent:setOpacity(0.5)
	t:aeq(parent.effective_opacity, 0.5, 1e-9)
	t:aeq(child.effective_opacity, 0.5, 1e-9)
	t:eq(child.present, true)

	parent:setOpacity(0)
	t:eq(parent.present, false)
	t:eq(child.present, false)
end

---@param t testing.T
function test.zero_scale_makes_subtree_root_not_present(t)
	local view = newSizedRoot(100, 100)
	view:relayout()

	view:setScale(0, 1)

	t:eq(view.present, false)
end

-- ===========================================================================
-- Input traversal (§8)
-- ===========================================================================

---@param t testing.T
function test.acceptInputs_traverses_descendants_front_to_back(t)
	local root = View()
	local first = View()
	local last = View()
	local child = View()
	root:add(first)
	root:add(last)
	last:add(child)

	local seen = {}
	root:acceptInputs({
		processView = function(_, view)
			table.insert(seen, view)
		end,
	})

	t:tdeq(seen, {child, last, first, root})
end

-- ===========================================================================
-- Instance callbacks and flat-cache invalidation
-- ===========================================================================

---@param t testing.T
function test.setUpdate_and_setDraw_invalidate_attached_screen(t)
	local screen = {dirty = false}
	function screen:invalidateLayout()
		self.dirty = true
	end
	local view = View()
	view:setScreen(screen)
	local update = function() end
	local draw = function() end

	view:setUpdate(update)
	t:eq(view.update, update)
	t:eq(screen.dirty, true)

	screen.dirty = false
	view:setDraw(draw)
	t:eq(view.draw, draw)
	t:eq(screen.dirty, true)
end

---@param t testing.T
function test.setUpdate_and_setDraw_nil_restore_class_methods(t)
	local view = View()
	view:setUpdate(function() end)
	view:setDraw(function() end)

	view:setUpdate(nil)
	view:setDraw(nil)

	t:eq(view.update, View.update)
	t:eq(view.draw, View.draw)
end

---@param t testing.T
function test.setUpdate_and_setDraw_reject_non_functions(t)
	local view = View()
	t:has_error(function() view:setUpdate(1) end)
	t:has_error(function() view:setDraw({}) end)
end

-- ===========================================================================
-- clear()
-- ===========================================================================

---@param t testing.T
function test.clear_empties_children(t)
	local parent = View()
	parent:add(View())
	parent:add(View())

	parent:clear()

	t:eq(#parent.children, 0)
end

---@param t testing.T
function test.clear_detaches_each_direct_child(t)
	local parent = View()
	local a, b = View(), View()
	parent:add(a)
	parent:add(b)

	parent:clear()

	t:eq(a.parent, nil)
	t:eq(b.parent, nil)
end

---@param t testing.T
function test.clear_keeps_removed_subtrees_intact(t)
	local root = View()
	local a = View()
	local b = View()
	local inner = View()
	root:add(a)
	a:add(b)
	b:add(inner)

	root:clear()

	t:eq(#root.children, 0)
	t:eq(a.parent, nil)
	t:tdeq(a.children, {b})
	t:eq(b.parent, a)
	t:eq(inner.parent, b)
end

---@param t testing.T
function test.clear_keeps_self_attached_to_its_parent(t)
	local root = View()
	local child = View()
	local inner = View()
	root:add(child)
	child:add(inner)

	child:clear()

	t:eq(child.parent, root)
	t:eq(#child.children, 0)
	t:eq(inner.parent, nil)
end

---@param t testing.T
function test.add_of_own_child_moves_it_to_the_end(t)
	local parent = View()
	local a, b = View(), View()
	parent:add(a)
	parent:add(b)

	t:eq(parent:add(a), a)

	t:tdeq(parent.children, {b, a})
end

---@param t testing.T
function test.clear_on_leaf_is_noop(t)
	local leaf = View()
	leaf:clear()
	t:eq(#leaf.children, 0)
end

---@param t testing.T
function test.clear_then_add_again_works(t)
	local parent = View()
	local first = View()
	parent:add(first)
	parent:clear()

	local second = View()
	parent:add(second)

	t:eq(#parent.children, 1)
	t:eq(parent.children[1], second)
	t:eq(second.parent, parent)
	t:eq(first.parent, nil)
end

-- ===========================================================================
-- Placement and invalidating setters
-- ===========================================================================

---@param t testing.T
function test.isPointerOver_respects_ancestor_clip(t)
	local root = newSizedRoot(200, 100)
	local clipper = root:add(View():setRect(0, 0, 50, 50):setClip(true))
	local view = clipper:add(View():setRect(0, 0, 100, 100))
	root:relayout()
	t:eq(view:isMouseOver(80, 20), true)
	t:eq(view:isPointerOver(80, 20), false)
	t:eq(view:isPointerOver(20, 20), true)
end

---@param t testing.T
function test.layout_setters_invalidate_attached_screen(t)
	local screen = {dirty = false}
	function screen:invalidateLayout() self.dirty = true end
	local view = View()
	view:setScreen(screen)
	view:setRect(1, 2, 3, 4)
	t:eq(screen.dirty, true)
	screen.dirty = false
	view:setClip(true)
	t:eq(screen.dirty, true)
end

---@param t testing.T
function test.unchanged_setters_do_not_invalidate_or_recompose(t)
	local screen = {dirty = false}
	function screen:invalidateLayout() self.dirty = true end
	local view = View():setRect(3, 4, 10, 20)
	view:setScreen(screen)
	local composes = 0
	function view:composeSubtree() composes = composes + 1 end

	t:eq(view:setRect(3, 4, 10, 20), view)
	view:setClip(false)
	view:setVisible(true):setEnabled(true):setOffset(0, 0):setScale(1, 1)
	view:setRotation(0):setPivot(0, 0):setOpacity(1)
	t:eq(screen.dirty, false)
	t:eq(composes, 0)

	view:setRect(3, 4, 11, 20)
	t:eq(screen.dirty, true)
	view:setOpacity(0.5)
	t:eq(composes, 1)
end

return test
