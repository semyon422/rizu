local BatchProcessor = require("rizu.library.tasks.BatchProcessor")
local FunctionTimer = require("time.FunctionTimer")

local test = {}

---@param t testing.T
function test.computes_outside_batched_transactions(t)
	local in_transaction = false
	local begins = 0
	local commits = 0
	local writes = 0
	local context = {
		startStage = function() end,
		shouldStop = function() return false end,
		addError = function(_, err) error(err) end,
		advance = function() end,
		report = function() end,
		finish = function() end,
		dbTransaction = function(_, write)
			t:eq(in_transaction, false)
			in_transaction = true
			begins = begins + 1
			write()
			t:eq(in_transaction, true)
			in_transaction = false
			commits = commits + 1
		end,
	}
	local processor = BatchProcessor(context, FunctionTimer(function() return 0 end), 10)
	local items = {}
	for i = 1, 21 do
		items[i] = i
	end

	processor:processPrepared(items, "hashing", function(item)
		t:eq(in_transaction, false)
		return item * 2
	end, function(result)
		t:eq(in_transaction, true)
		writes = writes + 1
		t:eq(result, writes * 2)
	end)

	t:eq(begins, 3)
	t:eq(commits, 3)
	t:eq(writes, 21)
end

---@param t testing.T
function test.process_holds_no_transaction(t)
	local context = {
		startStage = function() end,
		shouldStop = function() return false end,
		addError = function(_, err) error(err) end,
		advance = function() end,
		report = function() end,
		finish = function() end,
		dbTransaction = function() error("a transaction would lock out a score saved meanwhile") end,
	}
	local processed = 0
	local result = BatchProcessor(context, FunctionTimer(function() return 0 end)):process({1, 2, 3}, "scores", nil,
		function() processed = processed + 1 end)
	t:eq(processed, 3)
	t:eq(result.processed, 3)
end

---@param t testing.T
function test.failed_batch_rolls_back_before_next_write(t)
	local ctx = require("rizu.library.LibraryTestContext")()
	local worker = ctx.lib.worker
	local db = worker.db
	local batch = BatchProcessor(worker.processor.taskContext, FunctionTimer(os.clock), 2)
	local commits = 0
	batch.onBatchCommitted = function() commits = commits + 1 end
	db.db:exec("CREATE TABLE items (id INTEGER PRIMARY KEY)")
	local function insert(items)
		batch:processPrepared(items, "hashing", function(id) return id end, function(id)
			db.db:query("INSERT INTO items VALUES (?)", {id})
		end)
	end
	t:has_error(function() insert({1, 1}) end)
	t:eq(commits, 0)
	insert({1, 2})
	t:eq(commits, 1)
	t:eq(#db.db:query("SELECT * FROM items"), 2)
	ctx:cleanup()
end

return test
