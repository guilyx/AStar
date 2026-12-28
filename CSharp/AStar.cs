// A* on a random grid, in C#. Base class library only.
// Run (.NET SDK):  dotnet run --project CSharp -- [seed]
// Run (Mono):      mcs CSharp/AStar.cs -out:astar.exe && mono astar.exe [seed]
// Coordinates are (row, col), like the Python version.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Text;

static class AStar
{
    static readonly bool Diagonals = true;
    static readonly bool Manhattan = false; // false = Euclidean
    const int Length = 70;
    const int Height = 20;
    const double PWalls = 0.2;
    const double PHeuristic = 0.8; // start and goal at least 80% of the grid diagonal apart

    const int Free = 0, Wall = 1, Path = 2, Finish = 3;

    static readonly int[][] Moves = Diagonals
        ? new[] { new[] { -1, 0 }, new[] { 0, -1 }, new[] { 1, 0 }, new[] { 0, 1 },
                  new[] { -1, -1 }, new[] { -1, 1 }, new[] { 1, -1 }, new[] { 1, 1 } }
        : new[] { new[] { -1, 0 }, new[] { 0, -1 }, new[] { 1, 0 }, new[] { 0, 1 } };

    static double Heuristic(int r1, int c1, int r2, int c2)
    {
        int dr = r1 - r2, dc = c1 - c2;
        return Manhattan ? Math.Abs(dr) + Math.Abs(dc) : Math.Sqrt(dr * dr + dc * dc);
    }

    // Binary min-heap of (f, node) pairs.
    sealed class MinHeap
    {
        readonly List<KeyValuePair<double, int>> a = new List<KeyValuePair<double, int>>();
        public int Count { get { return a.Count; } }

        public void Push(double f, int node)
        {
            a.Add(new KeyValuePair<double, int>(f, node));
            int i = a.Count - 1;
            while (i > 0)
            {
                int p = (i - 1) / 2;
                if (a[p].Key <= a[i].Key) break;
                Swap(p, i);
                i = p;
            }
        }

        public int Pop()
        {
            int top = a[0].Value;
            a[0] = a[a.Count - 1];
            a.RemoveAt(a.Count - 1);
            int i = 0;
            while (true)
            {
                int l = 2 * i + 1, r = l + 1, m = i;
                if (l < a.Count && a[l].Key < a[m].Key) m = l;
                if (r < a.Count && a[r].Key < a[m].Key) m = r;
                if (m == i) break;
                Swap(m, i);
                i = m;
            }
            return top;
        }

        void Swap(int x, int y) { var t = a[x]; a[x] = a[y]; a[y] = t; }
    }

    static int[,] MakeWorld(Random rng)
    {
        var grid = new int[Height, Length];
        for (int r = 0; r < Height; r++)
            for (int c = 0; c < Length; c++)
            {
                bool border = r == 0 || r == Height - 1 || c == 0 || c == Length - 1;
                grid[r, c] = border || rng.NextDouble() < PWalls ? Wall : Free;
            }
        return grid;
    }

    static bool RandomFree(int[,] grid, Random rng, out int row, out int col)
    {
        for (int i = 0; i < Length * Height * 100; i++)
        {
            row = rng.Next(Height);
            col = rng.Next(Length);
            if (grid[row, col] == Free) return true;
        }
        row = col = -1;
        return false;
    }

    // Draw start and goal until they are at least PHeuristic * diagonal apart.
    static bool StartGoal(int[,] grid, Random rng, out int[] start, out int[] goal)
    {
        double target = Heuristic(0, 0, Height - 1, Length - 1) * PHeuristic;
        for (int i = 0; i < Length * Height * 100; i++)
        {
            int sr, sc, gr, gc;
            if (!RandomFree(grid, rng, out sr, out sc) || !RandomFree(grid, rng, out gr, out gc)) break;
            if (Heuristic(sr, sc, gr, gc) >= target)
            {
                start = new[] { sr, sc };
                goal = new[] { gr, gc };
                return true;
            }
        }
        start = goal = null;
        return false;
    }

    static List<int[]> Search(int[,] grid, int[] start, int[] goal)
    {
        int n = Length * Height;
        var g = new double[n];
        var parent = new int[n];
        var closed = new bool[n];
        for (int i = 0; i < n; i++) { g[i] = double.PositiveInfinity; parent[i] = -1; }

        int sk = start[0] * Length + start[1], gk = goal[0] * Length + goal[1];
        g[sk] = 0;
        var open = new MinHeap();
        open.Push(Heuristic(start[0], start[1], goal[0], goal[1]), sk);

        while (open.Count > 0)
        {
            int cur = open.Pop();
            if (closed[cur]) continue; // stale heap entry
            if (cur == gk)
            {
                var path = new List<int[]>();
                for (int k = cur; k != -1; k = parent[k]) path.Add(new[] { k / Length, k % Length });
                path.Reverse();
                return path;
            }
            closed[cur] = true;

            int r = cur / Length, c = cur % Length;
            foreach (var m in Moves)
            {
                int nr = r + m[0], nc = c + m[1];
                if (nr < 0 || nr >= Height || nc < 0 || nc >= Length || grid[nr, nc] != Free) continue;
                int nk = nr * Length + nc;
                if (closed[nk]) continue;
                double t = g[cur] + (m[0] != 0 && m[1] != 0 ? Math.Sqrt(2) : 1.0);
                if (t < g[nk])
                {
                    g[nk] = t;
                    parent[nk] = cur;
                    open.Push(t + Heuristic(nr, nc, goal[0], goal[1]), nk);
                }
            }
        }
        return null;
    }

    static void PrintGrid(int[,] grid)
    {
        var sb = new StringBuilder();
        for (int r = 0; r < Height; r++)
        {
            for (int c = 0; c < Length; c++)
            {
                switch (grid[r, c])
                {
                    case Wall: sb.Append("\u001b[31m█\u001b[0m"); break;
                    case Path: sb.Append("\u001b[34m¤\u001b[0m"); break;
                    case Finish: sb.Append("\u001b[32mx\u001b[0m"); break;
                    default: sb.Append(' '); break;
                }
            }
            sb.Append('\n');
        }
        Console.Write(sb.ToString());
    }

    static int Main(string[] args)
    {
        Console.OutputEncoding = new UTF8Encoding(false);
        int seed;
        if (args.Length == 0 || !int.TryParse(args[0], out seed)) seed = Environment.TickCount & int.MaxValue;
        var rng = new Random(seed);

        var grid = MakeWorld(rng);
        PrintGrid(grid);

        int[] start, goal;
        if (!StartGoal(grid, rng, out start, out goal))
        {
            Console.WriteLine("\u001b[31mCouldn't find start and goal respecting the constraints.\u001b[0m");
            return 0;
        }
        Console.WriteLine("seed {0}  start [{1}, {2}]  goal [{3}, {4}]", seed, start[0], start[1], goal[0], goal[1]);

        var sw = Stopwatch.StartNew();
        var path = Search(grid, start, goal);
        sw.Stop();

        if (path == null)
        {
            Console.WriteLine("\u001b[31mPath not found\u001b[0m");
        }
        else
        {
            Console.WriteLine("\u001b[32mFound path.\u001b[0m {0} cells", path.Count);
            for (int i = 0; i < path.Count; i++)
                grid[path[i][0], path[i][1]] = (i == 0 || i == path.Count - 1) ? Finish : Path;
        }
        Console.WriteLine("Search() Execution Time : {0:F6} seconds", sw.Elapsed.TotalSeconds);
        PrintGrid(grid);
        return 0;
    }
}
