-- ============================================================================
-- NEW FAWN: a cozy fawns-vs-wolves game for Achaea, run from Mudlet
-- ============================================================================
-- Install: in Mudlet, open the Script Editor, add a new Script, paste this in
-- and save. Re-saving reloads it safely (old aliases and handlers are removed).
-- Needs GMCP on (Achaea sends gmcp.Comm.Channel.Text by default).
--
-- Host commands (type them in Mudlet):
--   nf add <name> [<name> ...]   add players (setup only)
--   nf remove <name>             remove a player (setup only)
--   nf role <name> wolf|fawn|owl|doe   assign a role manually
--   nf roll                      auto-assign roles (1 wolf per 4 fawns, min 2)
--   nf owl on|off                include the optional Owl when rolling
--   nf doe on|off                include the optional Doe when rolling
--   nf kick <name>               kick a player out mid-game (their role is gone)
--   nf kick <name> <other>       kick them and hand their role to <other>:
--                                  a new player (joins the game), or for a wolf,
--                                  a fawn already in the meadow
--   nf kick <name> random        kick a wolf and turn a random fawn into a wolf
--   nf start / nf stop           start or stop the game
--   nf skip                      resolve the current phase right now
--   nf hold / nf resume          pause / restart the phase timer
--   nf status                    show players, roles, cuddles, votes
--   nf help                      brief how-to for whoever is hosting
--   nf votes                     day only: announce the chase vote counts in
--                                  party chat, with a little encouragement
--   nf reset                     wipe everything and go back to setup
--
-- Player commands:
--   night, as a tell to the host:   cuddle <name>   (wolves; anything else = den chat)
--                                   watch <name>    (the Owl)
--                                   protect <name>  (the Doe)
--   day, in party chat:             chase <name>
-- ============================================================================

nf = nf or {}

nf.cfg = {
  nightSeconds = 120,
  daySeconds = 300,
  nightWarning = 30,   -- warn this many seconds before night ends
  dayWarning = 60,     -- warn this many seconds before day ends
  partySay = "pt ",    -- command prefix for speaking in party chat (adjust if yours differs)
  savePath = getMudletHomeDir() .. "/newfawn_state.lua",
  owl = false,         -- optional roles: "nf owl on" / "nf doe on" include them in "nf roll"
  doe = false,
}

math.randomseed(os.time())

----------------------------------------------------------------------------
-- Small helpers
----------------------------------------------------------------------------

local function freshState()
  return {
    phase = "setup",   -- setup | night | day | over
    round = 0,
    held = false,
    remaining = 0,
    deadline = 0,
    order = {},        -- player names in join order
    players = {},      -- [name] = { role = "wolf"|"fawn"|"owl"|"doe"|"none", status = "meadow"|"chased", cuddled = 0, selfUsed = false }
    votes = {},        -- [voter] = target (the last vote wins)
    owlPick = nil,     -- who the Owl is watching tonight (last pick wins)
    doePick = nil,     -- who the Doe is protecting tonight (last pick wins)
  }
end

nf.S = nf.S or freshState()
nf.timers = nf.timers or {}

local function say(msg)
  cecho("\n<pink>[New Fawn]<reset> " .. msg .. "\n")
end

local function norm(name)
  name = tostring(name or ""):gsub("%s+", "")
  return name:sub(1, 1):upper() .. name:sub(2):lower()
end

local function stripAnsi(s)
  return (s:gsub("\27%[[%d;]*m", ""))
end

function nf.party(msg)
  send(nf.cfg.partySay .. msg, false)
end

function nf.tell(name, msg)
  send("tell " .. name .. " " .. msg, false)
end

function nf.save()
  table.save(nf.cfg.savePath, nf.S)
end

local function pick(list)
  return list[math.random(#list)]
end

----------------------------------------------------------------------------
-- Player queries
----------------------------------------------------------------------------

local function playersWhere(fn)
  local out = {}
  for _, n in ipairs(nf.S.order) do
    local p = nf.S.players[n]
    if fn(n, p) then out[#out + 1] = n end
  end
  return out
end

function nf.meadowAll()
  return playersWhere(function(_, p) return p.status == "meadow" end)
end

function nf.meadowWolves()
  return playersWhere(function(_, p) return p.status == "meadow" and p.role == "wolf" end)
end

-- Everyone on the fawns' side still in the meadow: plain fawns, the Owl and the Doe
function nf.meadowFawns()
  return playersWhere(function(_, p)
    return p.status == "meadow" and (p.role == "fawn" or p.role == "owl" or p.role == "doe")
  end)
end

-- The player (if any) holding an optional role who is still in the meadow
function nf.findRole(role)
  local found = playersWhere(function(_, p) return p.status == "meadow" and p.role == role end)
  return found[1]
end

local function tellWolves(msg)
  for _, w in ipairs(nf.meadowWolves()) do nf.tell(w, msg) end
end

-- Wolves, the Owl and the Doe: everyone who acts at night
local function tellNightActors(msg)
  tellWolves(msg)
  local owl, doe = nf.findRole("owl"), nf.findRole("doe")
  if owl then nf.tell(owl, msg) end
  if doe then nf.tell(doe, msg) end
end

----------------------------------------------------------------------------
-- Setup commands
----------------------------------------------------------------------------

function nf.add(names)
  local S = nf.S
  if S.phase ~= "setup" then say("Players can only be added during setup.") return end
  for raw in tostring(names):gmatch("%a+") do
    local n = norm(raw)
    if S.players[n] then
      say(n .. " is already in the meadow.")
    else
      S.players[n] = { role = "none", status = "meadow", cuddled = 0 }
      S.order[#S.order + 1] = n
      say("Added " .. n .. ".")
    end
  end
  nf.save()
end

function nf.remove(name)
  local S = nf.S
  if S.phase ~= "setup" then say("Players can only be removed during setup.") return end
  name = norm(name)
  if not S.players[name] then say(name .. " isn't in the game.") return end
  S.players[name] = nil
  for i, n in ipairs(S.order) do
    if n == name then table.remove(S.order, i) break end
  end
  say("Removed " .. name .. ".")
  nf.save()
end

function nf.setRole(name, role)
  local S = nf.S
  if S.phase ~= "setup" then say("Roles can only be set during setup.") return end
  name = norm(name)
  role = tostring(role):lower()
  if not S.players[name] then say(name .. " isn't in the game.") return end
  if role ~= "wolf" and role ~= "fawn" and role ~= "owl" and role ~= "doe" then
    say("Role must be wolf, fawn, owl or doe.")
    return
  end
  S.players[name].role = role
  say(name .. " is now " .. ((role == "owl") and "the owl" or (role == "doe") and "the doe" or ("a " .. role)) .. ".")
  nf.save()
end

function nf.toggle(role, on)
  nf.cfg[role] = on
  say("The " .. role .. " is switched " .. (on and "on" or "off") .. " for the next 'nf roll'.")
end

function nf.roll()
  local S = nf.S
  if S.phase ~= "setup" then say("Roles can only be rolled during setup.") return end
  local n = #S.order
  -- 1 wolf to every 4 fawns, so about 1 wolf per 5 players (rounded), min 2
  local wolves = math.max(2, math.floor(n / 5 + 0.5))
  if n < wolves + 1 then say("Not enough players to roll roles yet.") return end
  local pool = {}
  for i, name in ipairs(S.order) do pool[i] = name end
  for i = #pool, 2, -1 do
    local j = math.random(i)
    pool[i], pool[j] = pool[j], pool[i]
  end
  -- The Owl and the Doe come out of the fawns' side
  local extras = {}
  if nf.cfg.owl then extras[#extras + 1] = "owl" end
  if nf.cfg.doe then extras[#extras + 1] = "doe" end
  if n - wolves < #extras then say("Not enough players for the optional roles yet.") return end
  for i, name in ipairs(pool) do
    local role = "fawn"
    if i <= wolves then
      role = "wolf"
    elseif extras[i - wolves] then
      role = extras[i - wolves]
    end
    S.players[name].role = role
  end
  local note = (#extras > 0) and (", including the " .. table.concat(extras, " and the ")) or ""
  say("Rolled roles for " .. n .. " players: " .. wolves .. " wolves, " .. (n - wolves) .. " on the fawns' side" .. note .. ".")
  nf.status()
  nf.save()
end

----------------------------------------------------------------------------
-- Voting
----------------------------------------------------------------------------

-- Returns the winning target (random among ties), the counts, and how many tied.
function nf.tally()
  local counts, best = {}, 0
  for _, target in pairs(nf.S.votes) do
    counts[target] = (counts[target] or 0) + 1
    if counts[target] > best then best = counts[target] end
  end
  if best == 0 then return nil, counts, 0 end
  local tied = {}
  for target, c in pairs(counts) do
    if c == best then tied[#tied + 1] = target end
  end
  table.sort(tied)
  return tied[math.random(#tied)], counts, #tied
end

local function countsText(counts)
  local names = {}
  for target in pairs(counts) do names[#names + 1] = target end
  table.sort(names, function(a, b)
    if counts[a] ~= counts[b] then return counts[a] > counts[b] end
    return a < b
  end)
  local parts = {}
  for _, t in ipairs(names) do parts[#parts + 1] = t .. " " .. counts[t] end
  return table.concat(parts, ", ")
end

----------------------------------------------------------------------------
-- Timers
----------------------------------------------------------------------------

function nf.killTimers()
  for _, id in ipairs(nf.timers) do killTimer(id) end
  nf.timers = {}
end

function nf.schedule(seconds, kind)
  local S = nf.S
  nf.killTimers()
  S.deadline = os.time() + seconds
  S.held = false
  local warn = (kind == "night") and nf.cfg.nightWarning or nf.cfg.dayWarning
  nf.timers[#nf.timers + 1] = tempTimer(seconds, function() nf.onTimer(kind) end)
  if seconds > warn then
    nf.timers[#nf.timers + 1] = tempTimer(seconds - warn, function() nf.onWarning(kind, warn) end)
  end
  nf.save()
end

function nf.onTimer(kind)
  if nf.S.phase ~= kind or nf.S.held then return end
  if kind == "night" then nf.resolveNight() else nf.resolveDay() end
end

function nf.onWarning(kind, secs)
  if nf.S.phase ~= kind or nf.S.held then return end
  if kind == "night" then
    tellNightActors("Only " .. secs .. " seconds of moonlight left! Make your night choices!")
  else
    nf.party(secs .. " seconds left to chase! No votes means nobody goes.")
  end
end

function nf.hold()
  local S = nf.S
  if (S.phase ~= "night" and S.phase ~= "day") or S.held then
    say("Nothing to hold right now.")
    return
  end
  S.remaining = math.max(1, S.deadline - os.time())
  nf.killTimers()
  S.held = true
  nf.save()
  say("Timer held with " .. S.remaining .. " seconds left. Type 'nf resume' to continue.")
end

function nf.resume()
  local S = nf.S
  if not S.held then say("The timer isn't held.") return end
  nf.schedule(math.max(1, S.remaining), S.phase)
  say("Timer resumed.")
end

----------------------------------------------------------------------------
-- Phases
----------------------------------------------------------------------------

local cuddleTexts = {
  "Pad, pad, pad... a warm, fluffy wolf snuck up in the dark and gave you the BEST cuddle! You've been cuddled! Tell the meadow if you like, or keep it a secret.",
  "Something soft and furry nuzzled you in the moonlight... you were cuddled by a wolf! Whether you announce it is up to you.",
  "A shadow slipped through the meadow and wrapped you in a big, cozy wolf cuddle. Aww! You were cuddled, and you may share that tomorrow or not.",
}

local owlFawnText = "This one is a sweet Fawn."
local owlWolfText = "This one is a sneaky Wolf."

local doeTexts = {
  "Sweet dreams, gentle Doe. Your friend slept soundly under your watchful eye.",
  "You kept a soft, quiet vigil all night long. Your friend is cozy and safe, whatever came creeping.",
}

local doeRestText = "Sweet dreams, gentle Doe. You rested in the quiet meadow tonight."

local blockedText = "The wolves came creeping, but the meadow stayed cozy tonight."

local roleIntros = {
  owl = "You are the OWL! Each night, tell me 'watch <name>' to quietly watch one friend. I'll whisper back whether they are a sweet Fawn or a sneaky Wolf. Share what you learn, or keep it to yourself: that's up to you!",
  doe = "You are the DOE! Each night, tell me 'protect <name>' to keep one friend safe from cuddles. You may tuck yourself in once per game. You'll get a tell from me every night.",
}

function nf.startNight()
  local S = nf.S
  S.phase = "night"
  S.round = S.round + 1
  S.votes = {}
  S.owlPick = nil
  S.doePick = nil
  nf.party("Night " .. S.round .. " falls over the meadow. The fawns curl up and close their sleepy eyes... zzz")

  local wolves = nf.meadowWolves()
  local fawnBits = {}
  for _, f in ipairs(nf.meadowFawns()) do
    fawnBits[#fawnBits + 1] = f .. " (cuddled " .. S.players[f].cuddled .. "x)"
  end
  for _, w in ipairs(wolves) do
    nf.tell(w, "Night " .. S.round .. ": moonlight on the meadow! Your pack: " .. table.concat(wolves, ", ") .. ".")
    nf.tell(w, "Fawns in the meadow: " .. table.concat(fawnBits, ", ") .. ".")
    nf.tell(w, "Tell me 'cuddle <name>' to vote. Other messages are relayed to your pack. You have " .. nf.cfg.nightSeconds .. " seconds.")
  end

  local everyone = table.concat(nf.meadowAll(), ", ")
  local owl, doe = nf.findRole("owl"), nf.findRole("doe")
  if owl then
    nf.tell(owl, "Night " .. S.round .. ": tell me 'watch <name>' to watch a friend. In the meadow: " .. everyone .. ". You have " .. nf.cfg.nightSeconds .. " seconds.")
  end
  if doe then
    local tuck = S.players[doe].selfUsed and " (you have already tucked yourself in this game)" or " (you may tuck yourself in once)"
    nf.tell(doe, "Night " .. S.round .. ": tell me 'protect <name>' to keep a friend safe" .. tuck .. ". In the meadow: " .. everyone .. ". You have " .. nf.cfg.nightSeconds .. " seconds.")
  end
  say("Night " .. S.round .. " started (" .. nf.cfg.nightSeconds .. "s).")
  nf.schedule(nf.cfg.nightSeconds, "night")
end

function nf.resolveNight()
  local S = nf.S
  nf.killTimers()
  local target, counts = nf.tally()

  -- The Owl learns the true nature of the friend she watched
  local owl = nf.findRole("owl")
  if owl and S.owlPick then
    local watched = S.players[S.owlPick]
    if watched and watched.status == "meadow" then
      nf.tell(owl, (watched.role == "wolf") and owlWolfText or owlFawnText)
      say("Owl " .. owl .. " watched " .. S.owlPick .. " (" .. watched.role .. ").")
    end
  end

  -- The Doe always gets a friendly tell; her pick only matters if it is the wolves' target
  local doe = nf.findRole("doe")
  local blocked = false
  if doe then
    if S.doePick then
      if S.doePick == doe then S.players[doe].selfUsed = true end
      blocked = (target ~= nil and S.doePick == target)
      nf.tell(doe, pick(doeTexts))
    else
      nf.tell(doe, doeRestText)
    end
  end

  if target and blocked then
    tellWolves("The pack crept toward " .. target .. ", but the meadow stayed cozy! Nobody was cuddled. (Votes: " .. countsText(counts) .. ")")
    say("Night result: " .. target .. " was protected by the Doe, nobody was cuddled. Votes: " .. countsText(counts))
  elseif target then
    local p = S.players[target]
    p.cuddled = p.cuddled + 1
    nf.tell(target, pick(cuddleTexts))
    tellWolves("The pack cuddled " .. target .. "! (Votes: " .. countsText(counts) .. ")")
    say("Night result: " .. target .. " was cuddled (total " .. p.cuddled .. "x). Votes: " .. countsText(counts))
  else
    tellWolves("The night ended with no decision, so nobody was cuddled.")
    say("Night result: no votes, nobody was cuddled.")
  end
  nf.party("Dawn breaks over the meadow! Birds sing, dew sparkles, and the fawns wake up and stretch.")
  if blocked then nf.party(blockedText) end
  if nf.checkWin() then return end
  nf.startDay()
end

function nf.startDay()
  local S = nf.S
  S.phase = "day"
  S.votes = {}
  nf.party("Day " .. S.round .. ". In the meadow: " .. table.concat(nf.meadowAll(), ", ") .. ".")
  nf.party("Talk it over! Vote with 'chase <name>' in party chat (your last vote counts). You have " .. math.floor(nf.cfg.daySeconds / 60) .. " minutes.")
  say("Day " .. S.round .. " started (" .. nf.cfg.daySeconds .. "s).")
  nf.schedule(nf.cfg.daySeconds, "day")
end

function nf.resolveDay()
  local S = nf.S
  nf.killTimers()
  local target, counts, tied = nf.tally()
  if target then
    local p = S.players[target]
    p.status = "chased"
    local msg = "Final votes: " .. countsText(counts) .. "."
    if tied > 1 then msg = msg .. " It was a tie, so a name was drawn at random!" end
    nf.party(msg)
    local revealed = { wolf = "a WOLF", fawn = "a FAWN", owl = "the OWL", doe = "the DOE" }
    nf.party(target .. " has been chased out of the meadow! They were " .. (revealed[p.role] or ("a " .. string.upper(p.role))) .. ". Please stay quiet from here on.")
    say("Day result: " .. target .. " (" .. p.role .. ") was chased out.")
  else
    nf.party("Nobody made up their mind, so nobody is chased out today!")
    say("Day result: no votes, nobody was chased out.")
  end
  if nf.checkWin() then return end
  nf.startNight()
end

function nf.checkWin()
  if #nf.meadowWolves() == 0 then
    nf.finish("fawns")
    return true
  end
  local uncuddled = 0
  for _, f in ipairs(nf.meadowFawns()) do
    if nf.S.players[f].cuddled == 0 then uncuddled = uncuddled + 1 end
  end
  if uncuddled == 0 then
    nf.finish("wolves")
    return true
  end
  return false
end

function nf.finish(winner)
  local S = nf.S
  nf.killTimers()
  S.phase = "over"
  S.held = false
  if winner == "fawns" then
    nf.party("The fawns win! Every wolf has been chased out of the meadow. Hooray!")
  elseif winner == "wolves" then
    nf.party("The wolves win! Every fawn left in the meadow has been cuddled. Group hug!")
  else
    nf.party("The game has ended early. Thanks for playing!")
  end
  local wolves = playersWhere(function(_, p) return p.role == "wolf" end)
  nf.party("The wolves were: " .. table.concat(wolves, ", ") .. ".")
  say("Game over (" .. tostring(winner or "stopped") .. ").")
  nf.save()
end

----------------------------------------------------------------------------
-- Host game controls
----------------------------------------------------------------------------

function nf.start()
  local S = nf.S
  if S.phase ~= "setup" then say("A game is already running. Use 'nf stop' or 'nf reset'.") return end
  local n, wolves, fawns, owls, does = #S.order, 0, 0, 0, 0
  for _, name in ipairs(S.order) do
    local role = S.players[name].role
    if role == "none" then say(name .. " has no role yet. Use 'nf roll' or 'nf role'.") return end
    if role == "wolf" then wolves = wolves + 1 else fawns = fawns + 1 end
    if role == "owl" then owls = owls + 1 elseif role == "doe" then does = does + 1 end
  end
  if wolves < 1 or fawns < 1 then say("Need at least one wolf and one fawn.") return end
  if owls > 1 or does > 1 then say("There can be at most one Owl and one Doe.") return end
  if does == 1 and wolves < 2 then say("The Doe needs at least 2 wolves in the game.") return end
  if wolves < 2 or n < 8 then
    say("Heads up: fewer than 8 players or 2 wolves, so the game may feel small. Starting anyway.")
  end
  local pack = {}
  for _, name in ipairs(S.order) do
    if S.players[name].role == "wolf" then pack[#pack + 1] = name end
  end
  for _, name in ipairs(S.order) do
    local role = S.players[name].role
    if role == "wolf" then
      nf.tell(name, "You are a WOLF! Your pack: " .. table.concat(pack, ", ") .. ". Cuddle every fawn at least once to win, and don't get chased out!")
    elseif roleIntros[role] then
      nf.tell(name, roleIntros[role] .. " You win with the fawns by chasing out every wolf.")
    else
      nf.tell(name, "You are a FAWN! Find the wolves hiding in the meadow and chase them all out. Be careful, though: chasing out the wrong fawn helps the wolves!")
    end
  end
  nf.party("Welcome to New Fawn! " .. n .. " are in the meadow, and " .. wolves .. " of them are secretly wolves. Roles have been sent by tell.")
  nf.startNight()
end

function nf.stop()
  if nf.S.phase == "setup" or nf.S.phase == "over" then say("No game is running.") return end
  nf.finish(nil)
end

-- Kick a player. Optionally give their role to someone else.
function nf.kick(name, replacement)
  local S = nf.S
  name = norm(name)
  local p = S.players[name]
  if not p then say(name .. " isn't in the game.") return end
  if S.phase == "setup" then
    nf.remove(name)
    return
  end
  if S.phase == "over" then say("The game is over. Use 'nf reset' to start fresh.") return end
  if p.status ~= "meadow" then say(name .. " is already out of the meadow.") return end

  -- Work out who (if anyone) takes over the role
  local newName, isNew
  if replacement then
    if tostring(replacement):lower() == "random" then
      -- only plain fawns can turn into wolves; the Owl and the Doe keep their roles
      local fawns = playersWhere(function(_, q) return q.status == "meadow" and q.role == "fawn" end)
      if p.role ~= "wolf" then say("'random' only works when kicking a wolf.") return end
      if #fawns < 2 then say("Not enough fawns to turn one into a wolf.") return end
      newName = pick(fawns)
    else
      newName = norm(replacement)
      local t = S.players[newName]
      if t then
        if t.status ~= "meadow" then say(newName .. " has already left the meadow.") return end
        if p.role ~= "wolf" or t.role ~= "fawn" then
          say("Only a fawn can take over a wolf's role. To replace a fawn, bring in a new player.")
          return
        end
      else
        isNew = true
      end
    end
  elseif p.role == "wolf" and #nf.meadowWolves() == 1 then
    say(name .. " is the last wolf! Hand the role over with 'nf kick " .. name .. " [other]', or use 'nf stop' to end the game.")
    return
  end

  local role = p.role
  p.status = "kicked"

  -- Drop their votes, and any votes aimed at them
  S.votes[name] = nil
  for voter, target in pairs(S.votes) do
    if target == name then S.votes[voter] = nil end
  end
  -- ...and the Owl's and Doe's picks too (a replacement starts fresh)
  if role == "owl" or S.owlPick == name then S.owlPick = nil end
  if role == "doe" or S.doePick == name then S.doePick = nil end

  nf.party(name .. " has left the meadow.")

  if newName then
    if isNew then
      S.players[newName] = { role = role, status = "meadow", cuddled = (role ~= "wolf") and p.cuddled or 0, selfUsed = p.selfUsed or false }
      S.order[#S.order + 1] = newName
      nf.party(newName .. " has joined the meadow in their place!")
    else
      S.players[newName].role = "wolf"
    end
    p.role = "none"  -- their role now lives with the new player

    if role == "wolf" then
      local pack = nf.meadowWolves()
      nf.tell(newName, "You are now a WOLF! Your pack: " .. table.concat(pack, ", ") .. ". Cuddle every fawn at least once to win, and don't get chased out!")
      if S.phase == "night" then
        nf.tell(newName, "It's night: tell me 'cuddle <name>' to vote. Other messages are relayed to your pack.")
      end
      for _, w in ipairs(pack) do
        if w ~= newName then nf.tell(w, "[Den] " .. name .. " left the pack, and " .. newName .. " is a wolf now!") end
      end
    elseif roleIntros[role] then
      nf.tell(newName, "You are now " .. roleIntros[role]:gsub("^You are ", "") .. " You've been cuddled " .. S.players[newName].cuddled .. "x so far.")
      if S.phase == "night" then
        nf.tell(newName, "It's night: send your choice now, you still have time before dawn.")
      end
    else
      nf.tell(newName, "You are now a FAWN! Find the wolves hiding in the meadow and chase them all out. You've been cuddled " .. S.players[newName].cuddled .. "x so far.")
    end
    say(name .. " kicked. " .. newName .. " takes over as " .. role .. ".")
  else
    if role == "wolf" then tellWolves("[Den] " .. name .. " left the pack.") end
    say(name .. " kicked (they were a " .. role .. ").")
  end

  nf.save()
  if not nf.checkWin() then nf.status() end
end

local noVoteQuips = {
  "Not a single vote yet! The meadow is so quiet you can hear the clover growing. Somebody chase somebody!",
  "Zero votes! The wolves are having the coziest nap of their lives. Wake up, fawns!",
  "Crickets... just crickets. Type 'chase <name>' and make the meadow proud!",
}

local someVoteQuips = {
  "The suspicion is thick as clover honey! Keep chasing, little fawns!",
  "Hooves are pointing, tails are twitching... things are getting spicy!",
  "Ooh, the plot thickens! Changed your mind? Your last vote is the one that counts.",
  "A wolf somewhere is sweating through their fluff. Keep those votes coming!",
  "Democracy in the meadow, hoof by hoof! Don't let your vote go to waste.",
}

local idleQuips = {
  "Still munching clover instead of voting: ",
  "Napping on the job (come on, vote!): ",
  "Haven't picked a name yet (the wolves thank you): ",
}

-- Report the current day-vote counts in party chat, with encouragement.
function nf.reportVotes()
  local S = nf.S
  if S.phase ~= "day" then say("Vote counts can only be reported during the day.") return end

  local counts, voted = {}, 0
  for _, target in pairs(S.votes) do
    counts[target] = (counts[target] or 0) + 1
    voted = voted + 1
  end

  if voted == 0 then
    nf.party(pick(noVoteQuips))
  else
    nf.party("Chase votes so far: " .. countsText(counts) .. ".")
    nf.party(pick(someVoteQuips))
  end

  local idle = {}
  for _, name in ipairs(nf.meadowAll()) do
    if not S.votes[name] then idle[#idle + 1] = name end
  end
  if #idle > 0 then
    nf.party(pick(idleQuips) .. table.concat(idle, ", ") .. ".")
  end

  if S.held then
    nf.party("The sun is holding still in the sky for now, so take your time!")
  else
    nf.party(math.max(0, S.deadline - os.time()) .. " seconds of daylight left. Type 'chase <name>' to vote!")
  end
end

function nf.skip()
  local phase = nf.S.phase
  if phase == "night" then
    say("Skipping the night.")
    nf.resolveNight()
  elseif phase == "day" then
    say("Skipping the day.")
    nf.resolveDay()
  else
    say("Nothing to skip right now.")
  end
end

function nf.reset()
  nf.killTimers()
  nf.S = freshState()
  nf.save()
  say("Everything reset. Back to setup!")
end

-- Brief how-to, shown on the host's own screen (not sent to anyone).
function nf.help()
  local function dur(s)
    if s % 60 == 0 then return math.floor(s / 60) .. " min" end
    return s .. " sec"
  end
  local c = nf.cfg
  say(table.concat({
    "NEW FAWN help. The host runs everything from Mudlet and doesn't play.",
    "",
    "Starting a game:",
    "  nf add [name] [name] ...   add everyone who is playing",
    "  nf roll                    random roles (or: nf role [name] wolf|fawn|owl|doe)",
    "  nf owl on|off, nf doe on|off   optional night roles, used by the next nf roll",
    "  nf start                   roles go out by tell and night 1 begins",
    "  nf remove [name]           take someone out again (setup only)",
    "",
    "During the game (nights last " .. dur(c.nightSeconds) .. ", days " .. dur(c.daySeconds) .. "):",
    "  nf votes                   day: announce the chase votes in party chat",
    "  nf skip                    end the current night or day right now",
    "  nf hold / nf resume        pause / restart the timer",
    "  nf kick [name]             someone left! Add [other] to give their role",
    "                               to a new player (or to a fawn if a wolf left),",
    "                               or add 'random' to turn a random fawn into a wolf",
    "  nf status                  roles, cuddles and votes (spoilers, host eyes only!)",
    "",
    "Ending: nf stop ends the game, nf reset wipes everything for a fresh one.",
    "",
    "What players do:",
    "  Night (wolves, by tell to the host): cuddle [name]. Any other tell goes to",
    "    the rest of the pack as den chat. Fawns sleep through the night.",
    "  Night (Owl): watch [name], she hears if they are a Fawn or a Wolf.",
    "  Night (Doe): protect [name], blocks a cuddle on that friend. Herself only once.",
    "  Day (everyone in the meadow, in party chat): chase [name]. The last vote counts.",
    "",
    "Wolves win by cuddling every fawn at least once. Fawns win by chasing out every wolf.",
  }, "\n"))
end

function nf.status()
  local S = nf.S
  local lines = { "Phase: " .. S.phase .. " (round " .. S.round .. ")" .. (S.held and " [HELD]" or "") }
  if (S.phase == "night" or S.phase == "day") and not S.held then
    lines[#lines + 1] = "Time left: " .. math.max(0, S.deadline - os.time()) .. "s"
  end
  for _, name in ipairs(S.order) do
    local p = S.players[name]
    lines[#lines + 1] = string.format("  %-12s %-5s %-7s cuddled %dx", name, p.role, p.status, p.cuddled)
  end
  local vparts = {}
  for voter, target in pairs(S.votes) do vparts[#vparts + 1] = voter .. "->" .. target end
  table.sort(vparts)
  lines[#lines + 1] = "Votes: " .. (#vparts > 0 and table.concat(vparts, ", ") or "none")
  if S.phase == "night" then
    if nf.findRole("owl") then lines[#lines + 1] = "Owl is watching: " .. (S.owlPick or "nobody yet") end
    if nf.findRole("doe") then lines[#lines + 1] = "Doe is protecting: " .. (S.doePick or "nobody yet") end
  end
  say(table.concat(lines, "\n"))
end

----------------------------------------------------------------------------
-- Incoming messages (GMCP)
----------------------------------------------------------------------------

-- The Owl: "watch <name>" picks who to watch tonight (the last pick wins)
function nf.onOwlTell(sender, body)
  local S = nf.S
  local target = body:lower():match("watch%s+(%a+)")
  if not target then
    nf.tell(sender, "Tell me 'watch <name>' to quietly watch one friend tonight.")
    return
  end
  target = norm(target)
  local t = S.players[target]
  if not t or t.status ~= "meadow" then
    nf.tell(sender, "I don't see that friend in the meadow. Try again!")
    return
  end
  if target == sender then
    nf.tell(sender, "A wise Owl watches others. Please pick someone else.")
    return
  end
  S.owlPick = target
  nf.save()
  nf.tell(sender, "Noted! You will watch " .. target .. " tonight. You can change your mind until dawn.")
  say(sender .. " (owl) -> " .. target)
end

-- The Doe: "protect <name>" picks who to protect tonight (the last pick wins).
-- She may protect herself only once per game, and the same friend on any nights.
function nf.onDoeTell(sender, body)
  local S = nf.S
  local target = body:lower():match("protect%s+(%a+)")
  if not target then
    nf.tell(sender, "Tell me 'protect <name>' to keep one friend safe tonight.")
    return
  end
  target = norm(target)
  local t = S.players[target]
  if not t or t.status ~= "meadow" then
    nf.tell(sender, "I don't see that friend in the meadow. Try again!")
    return
  end
  if target == sender and S.players[sender].selfUsed then
    nf.tell(sender, "You have already tucked yourself in once. Please pick someone else.")
    return
  end
  S.doePick = target
  nf.save()
  nf.tell(sender, "Noted! You will protect " .. target .. " tonight. You can change your mind until dawn.")
  say(sender .. " (doe) -> " .. target)
end

function nf.onTell(sender, body)
  local S = nf.S
  local p = S.players[sender]
  if not p or p.status ~= "meadow" then return end

  if S.phase ~= "night" then
    if p.role == "wolf" and S.phase == "day" then
      nf.tell(sender, "Shh, wolves nap by day. Wait for moonrise!")
    end
    return
  end
  if p.role == "owl" then nf.onOwlTell(sender, body) return end
  if p.role == "doe" then nf.onDoeTell(sender, body) return end
  if p.role ~= "wolf" then
    nf.tell(sender, "Zzz... the fawns are fast asleep and can't hear you.")
    return
  end

  local target = body:lower():match("cuddle%s+(%a+)")
  if target then
    target = norm(target)
    local t = S.players[target]
    if not t or t.status ~= "meadow" or t.role == "wolf" then
      nf.tell(sender, "That isn't a fawn in the meadow. Try again!")
      return
    end
    S.votes[sender] = target
    nf.save()
    nf.tell(sender, "Noted! You vote to cuddle " .. target .. ". You can change your vote until dawn.")
    for _, w in ipairs(nf.meadowWolves()) do
      if w ~= sender then nf.tell(w, "[Den] " .. sender .. " votes to cuddle " .. target .. ".") end
    end
    say(sender .. " (night vote) -> " .. target)
  else
    for _, w in ipairs(nf.meadowWolves()) do
      if w ~= sender then nf.tell(w, "[Den] " .. sender .. ": " .. body) end
    end
  end
end

function nf.onParty(sender, body)
  local S = nf.S
  if S.phase ~= "day" then return end
  local p = S.players[sender]
  if not p or p.status ~= "meadow" then return end

  local target = body:lower():match("chase%s+(%a+)")
  if not target then return end
  target = norm(target)
  local t = S.players[target]
  if not t or t.status ~= "meadow" or target == sender then
    nf.tell(sender, "You can't chase that one. Pick someone else who is still in the meadow!")
    return
  end
  S.votes[sender] = target
  nf.save()
  say(sender .. " (day vote) -> " .. target)
end

function nf.onGmcp()
  local d = gmcp and gmcp.Comm and gmcp.Comm.Channel and gmcp.Comm.Channel.Text
  if type(d) ~= "table" then return end
  local sender = d.talker
  if not sender or sender == "You" then return end
  sender = norm(sender)
  local clean = stripAnsi(d.text or "")
  local channel = d.channel or ""

  if channel == "party" then
    local body = clean:match('^%(Party%): .-, "(.*)"$')
    if body then nf.onParty(sender, body) end
  elseif channel:find("^tell ") then
    local body = clean:match('^.-tells you, "(.*)"$')
    if body then nf.onTell(sender, body) end
  end
end

if nf.handlerId then killAnonymousEventHandler(nf.handlerId) end
nf.handlerId = registerAnonymousEventHandler("gmcp.Comm.Channel.Text", nf.onGmcp)

----------------------------------------------------------------------------
-- Host aliases
----------------------------------------------------------------------------

for _, id in ipairs(nf.aliasIds or {}) do killAlias(id) end
nf.aliasIds = {}

local function alias(pattern, code)
  nf.aliasIds[#nf.aliasIds + 1] = tempAlias(pattern, code)
end

alias("^nf add (.+)$", [[nf.add(matches[2])]])
alias("^nf remove (\\w+)$", [[nf.remove(matches[2])]])
alias("^nf role (\\w+) (wolf|fawn|owl|doe)$", [[nf.setRole(matches[2], matches[3])]])
alias("^nf owl (on|off)$", [[nf.toggle("owl", matches[2] == "on")]])
alias("^nf doe (on|off)$", [[nf.toggle("doe", matches[2] == "on")]])
alias("^nf roll$", [[nf.roll()]])
alias("^nf kick (\\w+)$", [[nf.kick(matches[2])]])
alias("^nf kick (\\w+) (\\w+)$", [[nf.kick(matches[2], matches[3])]])
alias("^nf start$", [[nf.start()]])
alias("^nf stop$", [[nf.stop()]])
alias("^nf skip$", [[nf.skip()]])
alias("^nf hold$", [[nf.hold()]])
alias("^nf resume$", [[nf.resume()]])
alias("^nf status$", [[nf.status()]])
alias("^nf help$", [[nf.help()]])
alias("^nf votes$", [[nf.reportVotes()]])
alias("^nf reset$", [[nf.reset()]])

----------------------------------------------------------------------------
-- Load a saved game (if any)
----------------------------------------------------------------------------

function nf.load()
  if not io.exists(nf.cfg.savePath) then return end
  local t = {}
  table.load(nf.cfg.savePath, t)
  if not t.phase then return end
  nf.S = t
  if t.phase == "night" or t.phase == "day" then
    t.held = true
    t.remaining = math.max(15, (t.deadline or 0) - os.time())
    say("Restored a game in progress (" .. t.phase .. ", round " .. t.round .. "). Timer is held; type 'nf resume' to continue.")
  end
end

nf.load()
say("New Fawn loaded! Type 'nf status' to see the game.")
