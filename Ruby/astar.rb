# frozen_string_literal: true

# A* on a random grid, in Ruby. Standard library only.
# Run: ruby Ruby/astar.rb [seed]
# Coordinates are [row, col], like the Python version.

DIAGONALS = true
HEURISTIC = :euclidean # or :manhattan
LENGTH = 70
HEIGHT = 20
P_WALLS = 0.2
P_HEURISTIC = 0.8 # start and goal at least 80% of the grid diagonal apart

FREE = 0
WALL = 1
PATH = 2
FINISH = 3

MOVES = [[-1, 0, 1.0], [0, -1, 1.0], [1, 0, 1.0], [0, 1, 1.0]] +
        (DIAGONALS ? [[-1, -1, Math.sqrt(2)], [-1, 1, Math.sqrt(2)], [1, -1, Math.sqrt(2)], [1, 1, Math.sqrt(2)]] : [])

def heuristic(a, b)
  dr = a[0] - b[0]
  dc = a[1] - b[1]
  HEURISTIC == :manhattan ? dr.abs + dc.abs : Math.hypot(dr, dc)
end

# Binary min-heap of [f, key] pairs.
class MinHeap
  def initialize
    @a = []
  end

  def empty?
    @a.empty?
  end

  def push(item)
    @a << item
    i = @a.size - 1
    while i.positive?
      p = (i - 1) / 2
      break if @a[p][0] <= @a[i][0]

      @a[p], @a[i] = @a[i], @a[p]
      i = p
    end
  end

  def pop
    return nil if @a.empty?

    top = @a[0]
    last = @a.pop
    unless @a.empty?
      @a[0] = last
      i = 0
      loop do
        l = 2 * i + 1
        r = l + 1
        m = i
        m = l if l < @a.size && @a[l][0] < @a[m][0]
        m = r if r < @a.size && @a[r][0] < @a[m][0]
        break if m == i

        @a[m], @a[i] = @a[i], @a[m]
        i = m
      end
    end
    top
  end
end

class World
  attr_reader :grid, :length, :height

  def initialize(length, height, p_walls, rng)
    @length = length
    @height = height
    @rng = rng
    @grid = Array.new(height) do |r|
      Array.new(length) do |c|
        border = r.zero? || r == height - 1 || c.zero? || c == length - 1
        border || @rng.rand < p_walls ? WALL : FREE
      end
    end
  end

  def random_free_position
    (length * height * 100).times do
      r = @rng.rand(height)
      c = @rng.rand(length)
      return [r, c] if grid[r][c] == FREE
    end
    nil
  end

  # Draw start and goal until they are at least p_heuristic * diagonal apart.
  def start_goal(p_heuristic)
    target = heuristic([0, 0], [height - 1, length - 1]) * p_heuristic
    (length * height * 100).times do
      s = random_free_position
      g = random_free_position
      return nil if s.nil? || g.nil?
      return [s, g] if heuristic(s, g) >= target
    end
    nil
  end

  def add_path(path)
    path.each_with_index do |(r, c), i|
      grid[r][c] = i.zero? || i == path.size - 1 ? FINISH : PATH
    end
  end

  def print_grid
    grid.each do |row|
      puts(row.map do |v|
        case v
        when WALL then "\e[31m█\e[0m"
        when PATH then "\e[34m¤\e[0m"
        when FINISH then "\e[32mx\e[0m"
        else ' '
        end
      end.join)
    end
  end
end

def search(world, start, goal)
  key = ->(r, c) { r * world.length + c }
  g = { key.call(*start) => 0.0 }
  parent = {}
  closed = {}
  open = MinHeap.new
  goal_key = key.call(*goal)
  open.push([heuristic(start, goal), key.call(*start)])

  until open.empty?
    _, current = open.pop
    next if closed[current] # stale heap entry

    if current == goal_key
      path = []
      k = current
      until k.nil?
        path << k.divmod(world.length)
        k = parent[k]
      end
      return path.reverse
    end
    closed[current] = true

    r, c = current.divmod(world.length)
    MOVES.each do |dr, dc, cost|
      nr = r + dr
      nc = c + dc
      next if nr.negative? || nr >= world.height || nc.negative? || nc >= world.length
      next unless world.grid[nr][nc] == FREE

      nxt = key.call(nr, nc)
      next if closed[nxt]

      tentative = g[current] + cost
      next unless tentative < g.fetch(nxt, Float::INFINITY)

      g[nxt] = tentative
      parent[nxt] = current
      open.push([tentative + heuristic([nr, nc], goal), nxt])
    end
  end
  nil
end

seed = ARGV[0]&.match?(/\A\d+\z/) ? ARGV[0].to_i : Random.new_seed % (2**32)
world = World.new(LENGTH, HEIGHT, P_WALLS, Random.new(seed))
world.print_grid

ends = world.start_goal(P_HEURISTIC)
if ends.nil?
  puts "\e[31mCouldn't find start and goal respecting the constraints.\e[0m"
  exit 0
end
start, goal = ends
puts "seed #{seed}  start #{start}  goal #{goal}"

t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
path = search(world, start, goal)
elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0

if path.nil?
  puts "\e[31mPath not found\e[0m"
else
  puts "\e[32mFound path.\e[0m #{path.size} cells"
  world.add_path(path)
end
puts format('Search() Execution Time : %.6f seconds', elapsed)
world.print_grid
