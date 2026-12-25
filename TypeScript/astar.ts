// A* on a random grid, in TypeScript. No dependencies.
// Run: node TypeScript/astar.ts [seed]   (Node >= 22.18 strips types natively)
//  or: npx tsx TypeScript/astar.ts [seed]
// Coordinates are [row, col], like the Python version.

const DIAGONALS = true;
const HEURISTIC: "euclidean" | "manhattan" = "euclidean";
const LENGTH = 70;
const HEIGHT = 20;
const P_WALLS = 0.2;
const P_HEURISTIC = 0.8; // start and goal at least 80% of the grid diagonal apart

type Pos = [number, number];

const FREE = 0;
const WALL = 1;
const PATH = 2;
const END = 3;

// Small seedable PRNG (mulberry32) so a run can be reproduced.
function makeRng(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const MOVES: Array<[number, number, number]> = [
  [-1, 0, 1],
  [0, -1, 1],
  [1, 0, 1],
  [0, 1, 1],
  ...(DIAGONALS
    ? ([
        [-1, -1, Math.SQRT2],
        [-1, 1, Math.SQRT2],
        [1, -1, Math.SQRT2],
        [1, 1, Math.SQRT2],
      ] as Array<[number, number, number]>)
    : []),
];

function heuristic(a: Pos, b: Pos): number {
  const dr = a[0] - b[0];
  const dc = a[1] - b[1];
  return HEURISTIC === "manhattan" ? Math.abs(dr) + Math.abs(dc) : Math.hypot(dr, dc);
}

class World {
  readonly grid: number[][];
  readonly length: number;
  readonly height: number;
  private readonly rng: () => number;

  constructor(length: number, height: number, pWalls: number, rng: () => number) {
    this.length = length;
    this.height = height;
    this.rng = rng;
    this.grid = [];
    for (let r = 0; r < height; r++) {
      const row: number[] = [];
      for (let c = 0; c < length; c++) {
        const border = r === 0 || r === height - 1 || c === 0 || c === length - 1;
        row.push(border || rng() < pWalls ? WALL : FREE);
      }
      this.grid.push(row);
    }
  }

  randomFreePosition(): Pos | null {
    for (let i = 0; i < this.length * this.height * 100; i++) {
      const r = Math.floor(this.rng() * this.height);
      const c = Math.floor(this.rng() * this.length);
      if (this.grid[r][c] === FREE) return [r, c];
    }
    return null;
  }

  // Draw start and goal until they are at least pHeuristic * diagonal apart.
  startGoal(pHeuristic: number): [Pos, Pos] | null {
    const target = heuristic([0, 0], [this.height - 1, this.length - 1]) * pHeuristic;
    for (let i = 0; i < this.length * this.height * 100; i++) {
      const s = this.randomFreePosition();
      const g = this.randomFreePosition();
      if (!s || !g) return null;
      if (heuristic(s, g) >= target) return [s, g];
    }
    return null;
  }

  addPath(path: Pos[]): void {
    path.forEach(([r, c], i) => {
      this.grid[r][c] = i === 0 || i === path.length - 1 ? END : PATH;
    });
  }

  print(): void {
    const out = this.grid
      .map((row) =>
        row
          .map((v) =>
            v === WALL ? "\x1b[31m█\x1b[0m" : v === PATH ? "\x1b[34m¤\x1b[0m" : v === END ? "\x1b[32mx\x1b[0m" : " ",
          )
          .join(""),
      )
      .join("\n");
    console.log(out);
  }
}

// Binary min-heap on f-cost.
class Heap {
  private items: Array<{ f: number; key: number }> = [];

  get size(): number {
    return this.items.length;
  }

  push(item: { f: number; key: number }): void {
    const a = this.items;
    a.push(item);
    let i = a.length - 1;
    while (i > 0) {
      const p = (i - 1) >> 1;
      if (a[p].f <= a[i].f) break;
      [a[p], a[i]] = [a[i], a[p]];
      i = p;
    }
  }

  pop(): { f: number; key: number } | undefined {
    const a = this.items;
    if (a.length === 0) return undefined;
    const top = a[0];
    const last = a.pop()!;
    if (a.length > 0) {
      a[0] = last;
      let i = 0;
      for (;;) {
        const l = 2 * i + 1;
        const r = l + 1;
        let m = i;
        if (l < a.length && a[l].f < a[m].f) m = l;
        if (r < a.length && a[r].f < a[m].f) m = r;
        if (m === i) break;
        [a[m], a[i]] = [a[i], a[m]];
        i = m;
      }
    }
    return top;
  }
}

function search(world: World, start: Pos, goal: Pos): Pos[] | null {
  const key = (r: number, c: number) => r * world.length + c;
  const g = new Map<number, number>();
  const parent = new Map<number, number>();
  const closed = new Set<number>();
  const open = new Heap();

  const startKey = key(start[0], start[1]);
  const goalKey = key(goal[0], goal[1]);
  g.set(startKey, 0);
  open.push({ f: heuristic(start, goal), key: startKey });

  while (open.size > 0) {
    const { key: current } = open.pop()!;
    if (closed.has(current)) continue; // stale heap entry
    if (current === goalKey) {
      const path: Pos[] = [];
      for (let k: number | undefined = current; k !== undefined; k = parent.get(k)) {
        path.push([Math.floor(k / world.length), k % world.length]);
      }
      return path.reverse();
    }
    closed.add(current);

    const r = Math.floor(current / world.length);
    const c = current % world.length;
    for (const [dr, dc, cost] of MOVES) {
      const nr = r + dr;
      const nc = c + dc;
      if (nr < 0 || nr >= world.height || nc < 0 || nc >= world.length) continue;
      if (world.grid[nr][nc] !== FREE) continue;
      const next = key(nr, nc);
      if (closed.has(next)) continue;
      const tentative = g.get(current)! + cost;
      if (tentative < (g.get(next) ?? Infinity)) {
        g.set(next, tentative);
        parent.set(next, current);
        open.push({ f: tentative + heuristic([nr, nc], goal), key: next });
      }
    }
  }
  return null;
}

function main(): void {
  const arg = process.argv[2];
  const seed = arg !== undefined && /^\d+$/.test(arg) ? Number(arg) : Date.now() % 2 ** 32;
  const world = new World(LENGTH, HEIGHT, P_WALLS, makeRng(seed));
  world.print();

  const ends = world.startGoal(P_HEURISTIC);
  if (!ends) {
    console.log("\x1b[31mCouldn't find start and goal respecting the constraints.\x1b[0m");
    return;
  }
  const [start, goal] = ends;
  console.log(`seed ${seed}  start [${start}]  goal [${goal}]`);

  const t0 = performance.now();
  const path = search(world, start, goal);
  const ms = performance.now() - t0;

  if (!path) {
    console.log("\x1b[31mPath not found\x1b[0m");
  } else {
    console.log(`\x1b[32mFound path.\x1b[0m ${path.length} cells`);
    world.addPath(path);
  }
  console.log(`Search() Execution Time : ${(ms / 1000).toFixed(6)} seconds`);
  world.print();
}

main();
