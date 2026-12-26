-- A* on a random grid, in Lua (5.3+). Standard library only.
-- Run: lua Lua/astar.lua [seed]
-- Coordinates are {row, col}, like the Python version (1-based here).

local DIAGONALS = true
local HEURISTIC = "euclidean" -- or "manhattan"
local LENGTH, HEIGHT = 70, 20
local P_WALLS = 0.2
local P_HEURISTIC = 0.8 -- start and goal at least 80% of the grid diagonal apart

local FREE, WALL, PATH, FINISH = 0, 1, 2, 3

local SQRT2 = math.sqrt(2)
local MOVES = { { -1, 0, 1 }, { 0, -1, 1 }, { 1, 0, 1 }, { 0, 1, 1 } }
if DIAGONALS then
  for _, m in ipairs({ { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } }) do
    MOVES[#MOVES + 1] = { m[1], m[2], SQRT2 }
  end
end

local function heuristic(ar, ac, br, bc)
  local dr, dc = ar - br, ac - bc
  if HEURISTIC == "manhattan" then return math.abs(dr) + math.abs(dc) end
  return math.sqrt(dr * dr + dc * dc)
end

-- Binary min-heap of {f, key} pairs.
local Heap = {}
Heap.__index = Heap

function Heap.new() return setmetatable({ n = 0 }, Heap) end

function Heap:push(f, key)
  self.n = self.n + 1
  local i = self.n
  self[i] = { f, key }
  while i > 1 do
    local p = i // 2
    if self[p][1] <= self[i][1] then break end
    self[p], self[i] = self[i], self[p]
    i = p
  end
end

function Heap:pop()
  if self.n == 0 then return nil end
  local top = self[1]
  self[1] = self[self.n]
  self[self.n] = nil
  self.n = self.n - 1
  local i = 1
  while true do
    local l, r, m = 2 * i, 2 * i + 1, i
    if l <= self.n and self[l][1] < self[m][1] then m = l end
    if r <= self.n and self[r][1] < self[m][1] then m = r end
    if m == i then break end
    self[m], self[i] = self[i], self[m]
    i = m
  end
  return top[1], top[2]
end

local function make_world()
  local grid = {}
  for r = 1, HEIGHT do
    grid[r] = {}
    for c = 1, LENGTH do
      local border = r == 1 or r == HEIGHT or c == 1 or c == LENGTH
      grid[r][c] = (border or math.random() < P_WALLS) and WALL or FREE
    end
  end
  return grid
end

local function random_free(grid)
  for _ = 1, LENGTH * HEIGHT * 100 do
    local r, c = math.random(HEIGHT), math.random(LENGTH)
    if grid[r][c] == FREE then return r, c end
  end
  return nil
end

-- Draw start and goal until they are at least P_HEURISTIC * diagonal apart.
local function start_goal(grid)
  local target = heuristic(1, 1, HEIGHT, LENGTH) * P_HEURISTIC
  for _ = 1, LENGTH * HEIGHT * 100 do
    local sr, sc = random_free(grid)
    local gr, gc = random_free(grid)
    if not sr or not gr then return nil end
    if heuristic(sr, sc, gr, gc) >= target then return { sr, sc }, { gr, gc } end
  end
  return nil
end

local function key(r, c) return (r - 1) * LENGTH + c end
local function unkey(k) return (k - 1) // LENGTH + 1, (k - 1) % LENGTH + 1 end

local function search(grid, start, goal)
  local g, parent, closed = {}, {}, {}
  local open = Heap.new()
  local sk, gk = key(start[1], start[2]), key(goal[1], goal[2])
  g[sk] = 0
  open:push(heuristic(start[1], start[2], goal[1], goal[2]), sk)

  while open.n > 0 do
    local _, cur = open:pop()
    if not closed[cur] then -- skip stale heap entries
      if cur == gk then
        local path, k = {}, cur
        while k do
          local r, c = unkey(k)
          table.insert(path, 1, { r, c })
          k = parent[k]
        end
        return path
      end
      closed[cur] = true

      local r, c = unkey(cur)
      for _, m in ipairs(MOVES) do
        local nr, nc = r + m[1], c + m[2]
        if nr >= 1 and nr <= HEIGHT and nc >= 1 and nc <= LENGTH and grid[nr][nc] == FREE then
          local nk = key(nr, nc)
          if not closed[nk] then
            local t = g[cur] + m[3]
            if t < (g[nk] or math.huge) then
              g[nk] = t
              parent[nk] = cur
              open:push(t + heuristic(nr, nc, goal[1], goal[2]), nk)
            end
          end
        end
      end
    end
  end
  return nil
end

local function print_grid(grid)
  local glyph = {
    [FREE] = " ",
    [WALL] = "\27[31m█\27[0m",
    [PATH] = "\27[34m¤\27[0m",
    [FINISH] = "\27[32mx\27[0m",
  }
  for r = 1, HEIGHT do
    local row = {}
    for c = 1, LENGTH do row[c] = glyph[grid[r][c]] end
    print(table.concat(row))
  end
end

local seed = tonumber(arg and arg[1] or "") or os.time()
math.randomseed(seed)

local grid = make_world()
print_grid(grid)

local start, goal = start_goal(grid)
if not start then
  print("\27[31mCouldn't find start and goal respecting the constraints.\27[0m")
  os.exit(0)
end
print(string.format("seed %d  start [%d, %d]  goal [%d, %d]", seed, start[1], start[2], goal[1], goal[2]))

local t0 = os.clock()
local path = search(grid, start, goal)
local elapsed = os.clock() - t0

if not path then
  print("\27[31mPath not found\27[0m")
else
  print(string.format("\27[32mFound path.\27[0m %d cells", #path))
  for i, p in ipairs(path) do
    grid[p[1]][p[2]] = (i == 1 or i == #path) and FINISH or PATH
  end
end
print(string.format("Search() Execution Time : %.6f seconds", elapsed))
print_grid(grid)
