-- ============================================================================
-- NEW FAWN LEADERBOARD: an optional add-on for script.lua
-- ============================================================================
-- Install: in Mudlet, add a second Script next to the New Fawn one, paste this
-- in and save. Either order works, and re-saving reloads it safely (your saved
-- results are never touched). Without this script, New Fawn plays exactly the
-- same; it just doesn't keep score.
--
-- How it works: when a game ends with a win for one side, one row per player
-- is appended to a Mudlet database (Database_newfawn.db in your Mudlet profile
-- folder). Nothing is ever stored as a rate: every stat is worked out from the
-- rows, so the rules for ranking can change without losing any history.
--
--   ts       when the game ended (UTC epoch seconds, same for everyone in it)
--   name     the player, as Achaea capitalizes the character name
--   game     the three-word name this game was given, e.g. "Dewy Clover Burrow"
--   role     fawn | wolf | doe
--   win      1 if the player's side won, otherwise 0
--   host     the character that ran the game (so logs can be merged later)
--   ruleset  a label for the rules in play (see cfg.ruleset below)
--   rowkey   host|ts|name, so the same result can never be recorded twice
--
-- Host commands (type them in Mudlet):
--   nf board          show the leaderboard on your own screen
--   nf board party    post the leaderboard in party chat
--   nf stats <name>   show one player's record on your own screen
--   nf export         pick a folder; every result is saved there as a Lua table file
--   nf import         pick an export file; results you don't already have are added
--                     (nf export <folder> and nf import <file> skip the dialog)
-- ============================================================================

nf = nf or {}
nf.stats = nf.stats or {}
local st = nf.stats

-- Settings survive a re-save. Edit them here, or from the Mudlet command line,
-- e.g. lua nf.stats.cfg.ruleset = "my-wolfier-rules"
st.cfg = st.cfg or {}
local defaults = {
  dbName = "newfawn",
  ruleset = "standard",  -- change this whenever you change the rules (ratio, roles,
                         -- timings): the boards only count games under the current
                         -- label, so results from different rules never get mixed
  host = nil,            -- who is hosting; defaults to your character name from GMCP
  minGames = 3,          -- games on a side before a player appears on that board
  boardSize = 3,         -- how many names per board
  priorWins = 2,         -- ranking is smoothed as (wins + priorWins) / (games + priorGames),
  priorGames = 4,        --   so one lucky game doesn't beat a long record
  streakMin = 3,         -- show a "hot streak" shout-out from this many wins in a row
}
for k, v in pairs(defaults) do
  if st.cfg[k] == nil then st.cfg[k] = v end
end

----------------------------------------------------------------------------
-- Small helpers
----------------------------------------------------------------------------

local function say(msg)
  cecho("\n<pink>[New Fawn]<reset> " .. msg .. "\n")
end

local function norm(name)
  name = tostring(name or ""):gsub("%s+", "")
  return name:sub(1, 1):upper() .. name:sub(2):lower()
end

local function pick(list)
  return list[math.random(#list)]
end

local function pct(w, g)
  if g == 0 then return 0 end
  return math.floor(100 * w / g + 0.5)
end

local function fmt(s)
  return string.format("%d/%d (%d%%)", s.w, s.g, pct(s.w, s.g))
end

----------------------------------------------------------------------------
-- The database
----------------------------------------------------------------------------

function st.init()
  db:create(st.cfg.dbName, {
    results = {
      ts = 0,
      name = "",
      game = "",
      role = "",
      win = 0,
      host = "",
      ruleset = "",
      rowkey = "",
      _index = { "name", "ruleset" },
      _unique = { "rowkey" },
      _violations = "IGNORE",  -- a result that is already there is simply skipped
    },
  })
end

function st.db()
  return db:get_database(st.cfg.dbName)
end

-- Who ran the game: the setting, else the character name Achaea sends via GMCP.
function st.host()
  if st.cfg.host and st.cfg.host ~= "" then return st.cfg.host end
  local n = gmcp and gmcp.Char and gmcp.Char.Name and gmcp.Char.Name.name
  if type(n) == "string" and n ~= "" then return n end
  return "unknown"
end

-- Every result recorded under the current ruleset, oldest first.
function st.fetchRows()
  local r = st.db().results
  return db:fetch(r, db:eq(r.ruleset, st.cfg.ruleset), { r.ts }) or {}
end

----------------------------------------------------------------------------
-- Game names
----------------------------------------------------------------------------

st.words = {
  { "Dewy", "Mossy", "Sleepy", "Fluffy", "Cozy", "Misty", "Sunny", "Velvet",
    "Gentle", "Moonlit", "Snuggly", "Twinkly", "Fuzzy", "Breezy", "Honeyed", "Drowsy",
    "Dappled", "Whispering", "Tiptoeing", "Giggly", "Rosy", "Amber", "Silvery", "Buttery" },
  { "Clover", "Fern", "Willow", "Acorn", "Daisy", "Pebble", "Thistle", "Bramble",
    "Moss", "Petal", "Dandelion", "Mushroom", "Berry", "Lavender", "Sparrow", "Cricket",
    "Firefly", "Hazel", "Primrose", "Toadstool", "Bluebell", "Nettle", "Maple", "Buttercup" },
  { "Burrow", "Glade", "Hollow", "Meadow", "Brook", "Thicket", "Knoll", "Grove",
    "Dell", "Copse", "Hillock", "Nook", "Clearing", "Orchard", "Den", "Pond",
    "Hedgerow", "Bower", "Glen", "Haven", "Warren", "Lea", "Dingle", "Heath" },
}

-- The set of game names already in the database.
function st.takenGames()
  local taken = {}
  for _, r in ipairs(db:fetch(st.db().results) or {}) do taken[r.game] = true end
  return taken
end

-- A fresh three-word name that isn't in the database yet.
function st.newGameName(taken)
  taken = taken or st.takenGames()
  local name
  for _ = 1, 100 do
    name = pick(st.words[1]) .. " " .. pick(st.words[2]) .. " " .. pick(st.words[3])
    if not taken[name] then return name end
  end
  return name  -- every name tried was taken (a huge history); a repeat is harmless
end

----------------------------------------------------------------------------
-- Turning a finished game into rows
----------------------------------------------------------------------------

-- winner is "fawns" or "wolves". The Doe is on the fawns' side.
function st.winOf(role, winner)
  if role == "wolf" then return winner == "wolves" and 1 or 0 end
  return winner == "fawns" and 1 or 0
end

-- One row per player still in the game at the end (in the meadow or chased out).
-- Players who were kicked are left out. A fawn who was turned into a wolf
-- mid-game, or a replacement who joined late, counts under the role they held
-- at the end.
function st.makeRows(S, winner, now, host, ruleset)
  local rows = {}
  local game = S.game or "Unnamed Meadow"
  for _, name in ipairs(S.order) do
    local p = S.players[name]
    local playing = p and (p.status == "meadow" or p.status == "chased")
    if playing and (p.role == "wolf" or p.role == "fawn" or p.role == "doe") then
      rows[#rows + 1] = {
        ts = now, name = name, game = game, role = p.role,
        win = st.winOf(p.role, winner), host = host, ruleset = ruleset,
        rowkey = host .. "|" .. now .. "|" .. name,
      }
    end
  end
  return rows
end

function st.record(rows)
  local sheet = st.db().results
  for _, row in ipairs(rows) do
    local ok, err = pcall(db.add, db, sheet, row)
    if not ok then say("Couldn't record " .. row.name .. ": " .. tostring(err)) end
  end
end

----------------------------------------------------------------------------
-- Working out the stats
----------------------------------------------------------------------------

-- Smoothed score used for ranking.
function st.score(w, g)
  return (w + st.cfg.priorWins) / (g + st.cfg.priorGames)
end

-- Rows in, one summary per player out:
--   fawn  = games and wins on the fawns' side (plain fawn and Doe together)
--   wolf  = games and wins as a wolf
--   doe   = games and wins as the Doe (also counted in fawn)
--   all   = everything
--   streak = wins in a row up to the latest game, best = longest run ever
function st.aggregate(rows)
  local by = {}
  for _, r in ipairs(rows) do
    local list = by[r.name]
    if not list then list = {} by[r.name] = list end
    list[#list + 1] = {
      ts = tonumber(r.ts) or 0,
      role = r.role,
      win = ((tonumber(r.win) or 0) == 1) and 1 or 0,
    }
  end

  local agg = {}
  for name, list in pairs(by) do
    table.sort(list, function(a, b)
      if a.ts ~= b.ts then return a.ts < b.ts end
      return tostring(a.role) < tostring(b.role)
    end)
    local a = {
      fawn = { g = 0, w = 0 }, wolf = { g = 0, w = 0 },
      doe = { g = 0, w = 0 }, all = { g = 0, w = 0 },
      streak = 0, best = 0,
    }
    local run = 0
    for _, r in ipairs(list) do
      local side = (r.role == "wolf") and a.wolf or a.fawn
      side.g, side.w = side.g + 1, side.w + r.win
      if r.role == "doe" then a.doe.g, a.doe.w = a.doe.g + 1, a.doe.w + r.win end
      a.all.g, a.all.w = a.all.g + 1, a.all.w + r.win
      if r.win == 1 then
        run = run + 1
        if run > a.best then a.best = run end
      else
        run = 0
      end
    end
    a.streak = run
    agg[name] = a
  end
  return agg
end

-- Players with enough games on a side ("fawn" or "wolf"), best first.
function st.rank(agg, side)
  local out = {}
  for name, a in pairs(agg) do
    local s = a[side]
    if s.g >= st.cfg.minGames then
      out[#out + 1] = { name = name, w = s.w, g = s.g, score = st.score(s.w, s.g) }
    end
  end
  table.sort(out, function(x, y)
    if x.score ~= y.score then return x.score > y.score end
    if x.g ~= y.g then return x.g > y.g end
    return x.name < y.name
  end)
  return out
end

local function topText(list)
  local parts = {}
  for i = 1, math.min(st.cfg.boardSize, #list) do
    parts[#parts + 1] = i .. ". " .. list[i].name .. " " .. fmt(list[i])
  end
  return table.concat(parts, "   ")
end

-- A couple of cozy shout-outs that come straight from the same rows.
function st.funFacts(agg)
  local regular, hot
  for name, a in pairs(agg) do
    if a.all.g >= st.cfg.minGames
        and (not regular or a.all.g > agg[regular].all.g
             or (a.all.g == agg[regular].all.g and name < regular)) then
      regular = name
    end
    if a.streak >= st.cfg.streakMin
        and (not hot or a.streak > agg[hot].streak
             or (a.streak == agg[hot].streak and name < hot)) then
      hot = name
    end
  end
  local facts = {}
  if regular then
    facts[#facts + 1] = "Meadow regular: " .. regular .. ", with " .. agg[regular].all.g .. " games played. Thank you for always showing up!"
  end
  if hot then
    facts[#facts + 1] = "Hot streak: " .. hot .. " has won " .. agg[hot].streak .. " games in a row!"
  end
  return facts
end

-- The lines for party chat (or the host's screen).
function st.boardLines(agg)
  local fawns, wolves = st.rank(agg, "fawn"), st.rank(agg, "wolf")
  if #fawns == 0 and #wolves == 0 then
    return { "The leaderboard is just getting started! Play " .. st.cfg.minGames .. " games on one side to earn a spot." }
  end
  local lines = { "Meadow leaderboard (wins/games, " .. st.cfg.ruleset .. " rules):" }
  if #fawns > 0 then lines[#lines + 1] = "Top fawns: " .. topText(fawns) end
  if #wolves > 0 then lines[#lines + 1] = "Top wolves: " .. topText(wolves) end
  for _, f in ipairs(st.funFacts(agg)) do lines[#lines + 1] = f end
  return lines
end

local function article(role)
  if role == "doe" then return "the Doe" end
  return "a " .. role
end

-- "fawn 8/12 (67%), wolf 2/5 (40%)": only the sides someone has actually played.
local function recordText(a)
  local bits = {}
  if a.fawn.g > 0 then bits[#bits + 1] = "fawn " .. fmt(a.fawn) end
  if a.wolf.g > 0 then bits[#bits + 1] = "wolf " .. fmt(a.wolf) end
  if a.doe.g > 0 then bits[#bits + 1] = "(as the Doe " .. fmt(a.doe) .. ")" end
  return table.concat(bits, ", ")
end

-- A private line for each player after a game, with their result and record.
function st.personalLine(a, row)
  local line = "You " .. (row.win == 1 and "won" or "lost") .. " that game as " .. article(row.role)
    .. ". Your meadow record: " .. recordText(a) .. "."
  if a.streak >= 2 then
    line = line .. " You're on a " .. a.streak .. "-game winning streak!"
  end
  return line
end

----------------------------------------------------------------------------
-- Hooks called by script.lua
----------------------------------------------------------------------------

-- Called as a game begins: gives it a name and tells the meadow.
function st.onStart()
  local S = nf.S
  S.game = st.newGameName()
  nf.party('This game is called "' .. S.game .. '". Wins and losses go on the meadow leaderboard!')
  nf.save()
end

-- Called when a game ends. winner is "fawns", "wolves", or nil for a game that
-- was stopped early (those are not counted).
function st.onFinish(winner)
  local S = nf.S
  if winner ~= "fawns" and winner ~= "wolves" then
    say("The game ended early, so no results were recorded.")
    return
  end
  S.game = S.game or st.newGameName()

  local rows = st.makeRows(S, winner, os.time(), st.host(), st.cfg.ruleset)
  st.record(rows)
  local agg = st.aggregate(st.fetchRows())

  for _, line in ipairs(st.boardLines(agg)) do nf.party(line) end
  for _, row in ipairs(rows) do
    if agg[row.name] then nf.tell(row.name, st.personalLine(agg[row.name], row)) end
  end
  say('Recorded ' .. #rows .. ' results for "' .. S.game .. '".')
end

----------------------------------------------------------------------------
-- Host commands
----------------------------------------------------------------------------

function st.showBoard(toParty)
  local lines = st.boardLines(st.aggregate(st.fetchRows()))
  if toParty then
    for _, line in ipairs(lines) do nf.party(line) end
  else
    say(table.concat(lines, "\n"))
  end
end

function st.showPlayer(name)
  name = norm(name)
  local a = st.aggregate(st.fetchRows())[name]
  if not a then
    say("No games recorded for " .. name .. " under the " .. st.cfg.ruleset .. " rules.")
    return
  end
  say(name .. ": " .. recordText(a) .. "; current streak " .. a.streak .. ", best streak " .. a.best .. ".")
end

----------------------------------------------------------------------------
-- Export and import
----------------------------------------------------------------------------
-- The export is a Lua table saved with table.save: a small header plus every
-- row in the results sheet (all rulesets, so nothing is lost). Importing adds
-- the rows back one by one. A row whose rowkey is already in the database is
-- skipped (see _violations in st.init), so importing the same file twice, or
-- two hosts' files that overlap, never double counts anything.

st.exportFormat = "newfawn-results"
st.exportVersion = 1
st.columns = { "ts", "name", "game", "role", "win", "host", "ruleset", "rowkey" }

-- Mudlet's invokeFileDialog(true, title) picks a FILE and (false, title) picks a
-- FOLDER; either way it returns "" when the dialog is cancelled. A path typed
-- after the command skips the dialog.
local function chooseFile(title)
  return invokeFileDialog(true, title)
end

local function chooseFolder(title)
  return invokeFileDialog(false, title)
end

-- Every recorded result, oldest first, with only the real columns (no _row_id).
function st.allRows()
  local sheet = st.db().results
  local out = {}
  for _, row in ipairs(db:fetch(sheet, nil, { sheet.ts }) or {}) do
    local clean = {}
    for _, col in ipairs(st.columns) do clean[col] = row[col] end
    out[#out + 1] = clean
  end
  return out
end

function st.export(folder)
  if not folder or folder == "" then
    folder = chooseFolder("Choose a folder to save your New Fawn results in")
  end
  if not folder or folder == "" then
    say("Export cancelled.")
    return
  end
  folder = folder:gsub("[/\\]+$", "")

  local rows = st.allRows()
  if #rows == 0 then
    say("There are no results to export yet.")
    return
  end

  local path = string.format("%s/newfawn-results-%s.lua", folder, os.date("%Y%m%d-%H%M%S"))
  local data = {
    format = st.exportFormat,
    version = st.exportVersion,
    exported = os.time(),
    host = st.host(),
    rows = rows,
  }
  local ok, err = pcall(table.save, path, data)
  if not ok then
    say("Couldn't write " .. path .. ": " .. tostring(err))
    return
  end
  say("Exported " .. #rows .. " results to " .. path)
end

-- A row is only imported if it has every column, with sensible values.
local function validRow(row)
  if type(row) ~= "table" then return false end
  local win = tonumber(row.win)
  if tonumber(row.ts) == nil or (win ~= 0 and win ~= 1) then return false end
  for _, col in ipairs({ "name", "game", "role", "host", "ruleset", "rowkey" }) do
    if type(row[col]) ~= "string" or row[col] == "" then return false end
  end
  return row.role == "fawn" or row.role == "wolf" or row.role == "doe"
end

local function countRows()
  return #(db:fetch(st.db().results) or {})
end

function st.import(path)
  if not path or path == "" then
    path = chooseFile("Choose a New Fawn results file to import")
  end
  if not path or path == "" then
    say("Import cancelled.")
    return
  end

  local data = {}
  local ok, err = pcall(table.load, path, data)
  if not ok then
    say("Couldn't read " .. path .. ": " .. tostring(err))
    return
  end
  if data.format ~= st.exportFormat or type(data.rows) ~= "table" then
    say("That file doesn't look like a New Fawn export, so nothing was imported.")
    return
  end
  if type(data.version) ~= "number" or data.version > st.exportVersion then
    say("That export is from a newer version of New Fawn. Update the script and try again.")
    return
  end

  local sheet = st.db().results
  local before = countRows()
  local valid, invalid, failed = 0, 0, 0
  for _, row in ipairs(data.rows) do
    if validRow(row) then
      local clean = {}
      for _, col in ipairs(st.columns) do clean[col] = row[col] end
      clean.ts, clean.win = tonumber(clean.ts), tonumber(clean.win)
      valid = valid + 1
      if not pcall(db.add, db, sheet, clean) then failed = failed + 1 end
    else
      invalid = invalid + 1
    end
  end

  local added = countRows() - before
  local msg = "Imported " .. added .. " new results from " .. path
    .. " (" .. math.max(0, valid - failed - added) .. " were already here"
  if invalid > 0 then msg = msg .. ", " .. invalid .. " had missing or odd values and were skipped" end
  if failed > 0 then msg = msg .. ", " .. failed .. " couldn't be saved" end
  say(msg .. ").")
end

for _, id in ipairs(st.aliasIds or {}) do killAlias(id) end
st.aliasIds = {}

local function alias(pattern, code)
  st.aliasIds[#st.aliasIds + 1] = tempAlias(pattern, code)
end

alias("^nf board$", [[nf.stats.showBoard(false)]])
alias("^nf board party$", [[nf.stats.showBoard(true)]])
alias("^nf stats (\\w+)$", [[nf.stats.showPlayer(matches[2])]])
alias("^nf export$", [[nf.stats.export()]])
alias("^nf export (.+)$", [[nf.stats.export(matches[2])]])
alias("^nf import$", [[nf.stats.import()]])
alias("^nf import (.+)$", [[nf.stats.import(matches[2])]])

st.init()
say("Leaderboard loaded! Type 'nf board' to see it.")
