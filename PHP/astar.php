<?php

declare(strict_types=1);

// A* on a random grid, in PHP. No extensions or Composer packages needed.
// Run: php PHP/astar.php [seed]
// Coordinates are [row, col], like the Python version.

const DIAGONALS = true;
const HEURISTIC = 'euclidean'; // or 'manhattan'
const LENGTH = 70;
const HEIGHT = 20;
const P_WALLS = 0.2;
const P_HEURISTIC = 0.8; // start and goal at least 80% of the grid diagonal apart

const FREE = 0;
const WALL = 1;
const PATH = 2;
const FINISH = 3;

function moves(): array
{
    $m = [[-1, 0, 1.0], [0, -1, 1.0], [1, 0, 1.0], [0, 1, 1.0]];
    if (DIAGONALS) {
        $d = M_SQRT2;
        array_push($m, [-1, -1, $d], [-1, 1, $d], [1, -1, $d], [1, 1, $d]);
    }
    return $m;
}

function heuristic(array $a, array $b): float
{
    $dr = $a[0] - $b[0];
    $dc = $a[1] - $b[1];
    return HEURISTIC === 'manhattan' ? (float) (abs($dr) + abs($dc)) : hypot($dr, $dc);
}

// SplMinHeap compares arrays element by element, so [f, key] pops lowest f first.
final class OpenSet extends SplMinHeap
{
}

final class World
{
    /** @var int[][] */
    public array $grid = [];

    public function __construct(public readonly int $length, public readonly int $height, float $pWalls)
    {
        for ($r = 0; $r < $height; $r++) {
            $row = [];
            for ($c = 0; $c < $length; $c++) {
                $border = $r === 0 || $r === $height - 1 || $c === 0 || $c === $length - 1;
                $row[] = ($border || self::rand() < $pWalls) ? WALL : FREE;
            }
            $this->grid[] = $row;
        }
    }

    public static function rand(): float
    {
        return mt_rand() / (mt_getrandmax() + 1);
    }

    public function randomFreePosition(): ?array
    {
        for ($i = 0; $i < $this->length * $this->height * 100; $i++) {
            $r = mt_rand(0, $this->height - 1);
            $c = mt_rand(0, $this->length - 1);
            if ($this->grid[$r][$c] === FREE) {
                return [$r, $c];
            }
        }
        return null;
    }

    /** Draw start and goal until they are at least $pHeuristic * diagonal apart. */
    public function startGoal(float $pHeuristic): ?array
    {
        $target = heuristic([0, 0], [$this->height - 1, $this->length - 1]) * $pHeuristic;
        for ($i = 0; $i < $this->length * $this->height * 100; $i++) {
            $s = $this->randomFreePosition();
            $g = $this->randomFreePosition();
            if ($s === null || $g === null) {
                return null;
            }
            if (heuristic($s, $g) >= $target) {
                return [$s, $g];
            }
        }
        return null;
    }

    public function addPath(array $path): void
    {
        $last = count($path) - 1;
        foreach ($path as $i => [$r, $c]) {
            $this->grid[$r][$c] = ($i === 0 || $i === $last) ? FINISH : PATH;
        }
    }

    public function print(): void
    {
        foreach ($this->grid as $row) {
            $line = '';
            foreach ($row as $v) {
                $line .= match ($v) {
                    WALL => "\e[31m█\e[0m",
                    PATH => "\e[34m¤\e[0m",
                    FINISH => "\e[32mx\e[0m",
                    default => ' ',
                };
            }
            echo $line, PHP_EOL;
        }
    }
}

function search(World $world, array $start, array $goal): ?array
{
    $key = fn (int $r, int $c): int => $r * $world->length + $c;
    $startKey = $key($start[0], $start[1]);
    $goalKey = $key($goal[0], $goal[1]);
    $g = [$startKey => 0.0];
    $parent = [];
    $closed = [];
    $open = new OpenSet();
    $open->insert([heuristic($start, $goal), $startKey]);
    $moves = moves();

    while (!$open->isEmpty()) {
        [, $current] = $open->extract();
        if (isset($closed[$current])) {
            continue; // stale heap entry
        }
        if ($current === $goalKey) {
            $path = [];
            for ($k = $current; $k !== null; $k = $parent[$k] ?? null) {
                $path[] = [intdiv($k, $world->length), $k % $world->length];
            }
            return array_reverse($path);
        }
        $closed[$current] = true;

        $r = intdiv($current, $world->length);
        $c = $current % $world->length;
        foreach ($moves as [$dr, $dc, $cost]) {
            $nr = $r + $dr;
            $nc = $c + $dc;
            if ($nr < 0 || $nr >= $world->height || $nc < 0 || $nc >= $world->length) {
                continue;
            }
            if ($world->grid[$nr][$nc] !== FREE) {
                continue;
            }
            $next = $key($nr, $nc);
            if (isset($closed[$next])) {
                continue;
            }
            $tentative = $g[$current] + $cost;
            if ($tentative < ($g[$next] ?? INF)) {
                $g[$next] = $tentative;
                $parent[$next] = $current;
                $open->insert([$tentative + heuristic([$nr, $nc], $goal), $next]);
            }
        }
    }
    return null;
}

$arg = $argv[1] ?? null;
$seed = ($arg !== null && ctype_digit($arg)) ? (int) $arg : random_int(0, 2 ** 31 - 1);
mt_srand($seed);

$world = new World(LENGTH, HEIGHT, P_WALLS);
$world->print();

$ends = $world->startGoal(P_HEURISTIC);
if ($ends === null) {
    echo "\e[31mCouldn't find start and goal respecting the constraints.\e[0m", PHP_EOL;
    exit(0);
}
[$start, $goal] = $ends;
printf("seed %d  start [%d,%d]  goal [%d,%d]\n", $seed, $start[0], $start[1], $goal[0], $goal[1]);

$t0 = hrtime(true);
$path = search($world, $start, $goal);
$elapsed = (hrtime(true) - $t0) / 1e9;

if ($path === null) {
    echo "\e[31mPath not found\e[0m", PHP_EOL;
} else {
    printf("\e[32mFound path.\e[0m %d cells\n", count($path));
    $world->addPath($path);
}
printf("Search() Execution Time : %.6f seconds\n", $elapsed);
$world->print();
