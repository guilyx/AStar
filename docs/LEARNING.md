# Learning notes: AStar

A* written again and again, once per language (C, C++, Go, Julia and Python have full versions; Java is a stub;
JavaScript and Matlab are empty files). It was a way to learn graph search and, at the same time,
how each language handles structs, pointers, maps and memory. The implementations are early work
and several have real bugs, which makes them good study material: after reading this you should
understand A\*, when it is optimal, how it relates to BFS and Dijkstra, and how to spot the bugs
below in your own code.

![A run of the Python version: a 70×20 random grid with walls, a start and goal marked x and the path found by A* drawn in blue, including one diagonal step squeezed between two walls near the left end](learning/python-run.png)

_A real run of `python3 Python/astar.py` (random grid, euclidean heuristic, 8 directions), rendered
from its terminal output. Next to the left `x` (row 4), the path steps diagonally between two wall
cells. That is the corner-cutting card below._

## Concept map

```mermaid
flowchart LR
  G[Grid as a graph<br/>4 or 8 neighbours] --> OL[Open list<br/>pick lowest f = g + h]
  OL --> CL[Closed set]
  H[Heuristic h<br/>Manhattan / Euclidean] --> OL
  H --> AD[Admissible + consistent<br/>= optimal path]
  OL --> PR[Parent pointers<br/>retrace the path]
  OL --> PQ[Priority queue<br/>vs linear scan]
  D[Dijkstra: h = 0<br/>BFS: unit costs] -.special cases.-> OL
```

- **Grid as a graph.** Move tables: [`Python/astar.py` L25–L41](../Python/astar.py#L25),
  [`C++/astar.cpp` L88–L100](../C++/astar.cpp#L88), [`Go/astar.go` L51](../Go/astar.go#L51).
- **The A\* loop.** [`Python` `search`](../Python/astar.py#L194),
  [`Go` `Search`](../Go/astar.go#L271), [`Julia` `search`](../Julia/astar.jl#L267),
  [`C` `search`](../C/astar.c#L223), [`C++` `AStar::search`](../C++/astar.cpp#L354).
- **Heuristics.** [`Python` `calculate_heuristic`](../Python/astar.py#L149),
  [`Go` `calculateHeuristic`](../Go/astar.go#L163).
- **Selecting the next node.** Every version scans all open nodes:
  [`Python` L197](../Python/astar.py#L197), [`Go` `findLowestFCost`](../Go/astar.go#L237).
- **Path reconstruction.** Parent pointers: [`Python` `retrace_path`](../Python/astar.py#L259),
  [`Go` `retrievePath`](../Go/astar.go#L197).
- **Representations per language.** Dict keyed by position (Python, Go, Julia), a full node grid
  (C), vectors of nodes (C++), a flattened 1D index (Julia: [`get_actions`](../Julia/astar.jl#L29)).

## Flashcards

<details>
<summary><b>Q:</b> What do g, h and f mean in A*?</summary>

**A:** `g` = cost of the best known path from the start to this node. `h` = heuristic estimate from
this node to the goal. `f = g + h` = estimated cost of the cheapest path **through** this node. A\*
always expands the open node with the lowest `f` (e.g. `self.g_cost + self.h_cost` in
[`Python` `Node`](../Python/astar.py#L147)).

</details>

<details>
<summary><b>Q:</b> Why must the heuristic be admissible?</summary>

**A:** Admissible = never overestimates the true remaining cost. Then the goal can't be popped with
a too-high `g` while a cheaper path still waits in the open list, so the first time A\* pops the
goal its path is optimal. Overestimate, and A\* may return a longer path (faster, but no longer
guaranteed shortest).

</details>

<details>
<summary><b>Q:</b> Spot the bug: Go and Julia use Manhattan distance with diagonal moves. What breaks?</summary>

**A:** With a diagonal step costing √2, the true cost to a cell at (+3, +3) is 3√2 ≈ 4.24, but
Manhattan says 6. It overestimates, so it is **not admissible** and paths can be suboptimal. Go has
`DIAGONALS = true`, `HEURISTIC = 0` = Manhattan ([L13–L14](../Go/astar.go#L13),
[L167](../Go/astar.go#L167)); Julia has `DIAGONALS = true`, `HEURISTIC = 1` = Manhattan
([L3–L4](../Julia/astar.jl#L3)). Use Euclidean or octile distance with 8 directions.

</details>

<details>
<summary><b>Q:</b> What is the octile distance, and why is it the right heuristic for 8-connected grids?</summary>

**A:** `max(dx, dy) + (√2 − 1)·min(dx, dy)`: go diagonally for the shorter axis, straight for the
rest. On an empty 8-connected grid with costs 1 and √2 it is **exact**, so it is admissible and
tighter than Euclidean, meaning fewer expanded nodes. None of the versions has it yet (exercise 2).

</details>

<details>
<summary><b>Q:</b> Dijkstra vs A* vs BFS: how are they related?</summary>

**A:** Same loop, different priority. **Dijkstra** is A\* with `h = 0` (priority = `g`). **BFS** is
Dijkstra when every edge costs 1 (a FIFO queue gives the same order). **Greedy best-first** uses
only `h`: fast, not optimal. A\* sits in between: it explores toward the goal but stays optimal with
an admissible `h`.

</details>

<details>
<summary><b>Q:</b> Complexity check: what does picking the next node cost here?</summary>

**A:** Every version scans all nodes to find the lowest `f` (Python
[L197](../Python/astar.py#L197), Go [`findLowestFCost`](../Go/astar.go#L237), C scans the whole grid
[L234–L245](../C/astar.c#L234)). That is O(N) per pop, O(N²) overall. A binary heap (`heapq`,
`container/heap`, `std::priority_queue`) makes it O(log N) per operation, O(N log N) overall.

</details>

<details>
<summary><b>Q:</b> With a binary heap, how do you handle "found a cheaper path to a node already in the open list"?</summary>

**A:** Most heaps have no decrease-key. The usual trick is **lazy deletion**: push the node again
with the better `f`, and when you pop an entry whose position is already closed (or whose `g` is
stale), skip it. The Python/Go versions replace the dict entry instead, which works because they
scan the dict, not a heap.

</details>

<details>
<summary><b>Q:</b> Spot the bug in the screenshot: why does the path slip diagonally between two walls?</summary>

**A:** [`get_successors`](../Python/astar.py#L231) only checks that the **target** cell is free. A
diagonal move from (r, c) to (r+1, c+1) should also require (r+1, c) and (r, c+1) to be free (or at
least one of them, depending on the rules), otherwise the agent "cuts the corner" through a wall
joint. Fine for a maze toy, wrong for a robot with a body.

</details>

<details>
<summary><b>Q:</b> C/C++ trap: what does <code>if (!((0 &lt;= posx &lt; len) &amp;&amp; ...))</code> really test?</summary>

**A:** `0 <= posx < len` parses as `(0 <= posx) < len`: a 0 or 1 compared with `len`, always true.
So the bounds check never fires ([`C++` L324](../C++/astar.cpp#L324), [`C` L255](../C/astar.c#L255)).
The border walls hide it, since a wall cell is never expanded. `gcc -Wall` warns: _"comparisons like
'X<=Y<=Z' do not have their mathematical meaning"_. Python is the language where chaining works.

</details>

<details>
<summary><b>Q:</b> C++ trap: what is wrong with <code>findNodeInVector</code> returning <code>&amp;mNode</code>?</summary>

**A:** `mNode` is a by-value parameter, so the function returns the address of a local copy that
dies on return (a dangling pointer), not the element it found
([L345–L353](../C++/astar.cpp#L345)). `g++ -Wall` warns _"address of local variable returned"_. On
top of that, the open list gets a duplicate push instead of an update
([L384–L387](../C++/astar.cpp#L384)), and `new Node(node)` leaks one node per neighbour
([L322](../C++/astar.cpp#L322)).

</details>

<details>
<summary><b>Q:</b> C++ trap: why is <code>while (!open.empty() || !m_reached)</code> dangerous?</summary>

**A:** `m_reached` is never set to `true`, so the condition stays true even when the open list is
empty, and the next line dereferences `m_openNodes.begin()` on an empty vector: undefined behaviour
when there is no path ([L355–L356](../C++/astar.cpp#L355)). It should be `&&`, plus an explicit "no
path" return (the function can also fall off its end without returning, another `-Wall` warning).

</details>

<details>
<summary><b>Q:</b> C trap: what is wrong with <code>lowestf</code> in <code>search</code>?</summary>

**A:** It is set once before the loop ([L226](../C/astar.c#L226)) and never reset. Each iteration
only accepts an open node with `f <= lowestf` from earlier iterations. As soon as every open node
has a higher `f` (which happens whenever the path must detour), the loop keeps "selecting" the
same, already closed node and never ends. Reset `lowestf` at the top of every iteration.

</details>

<details>
<summary><b>Q:</b> C trap: two <code>sizeof</code> mistakes in one file. Find them.</summary>

**A:** `addPath` loops `i < sizeof(path) * sizeof(Path)` ([L80](../C/astar.c#L80)): `sizeof` of a
pointer (8), not the path length, so it reads past the array. `malloc(i+1 * sizeof(Path *))`
([L194](../C/astar.c#L194)) is `i + 8` bytes by operator precedence, and `Path *` should be `Path`.
Both are undefined behaviour that happened not to crash in the run I tried.

</details>

<details>
<summary><b>Q:</b> Go trap: why can <code>FindAvailablePosition</code> hang or return a wall?</summary>

**A:** It draws a random `(x, y)` but tests `m.grid[h][l]`, one fixed cell, instead of
`m.grid[y][x]` ([L145–L160](../Go/astar.go#L145)). If that cell is free it returns whatever was
drawn, wall or not; if it is a wall the loop never ends.

</details>

<details>
<summary><b>Q:</b> LeetCode-style: which problems are this repo?</summary>

**A:**

- **LC 1091 Shortest Path in Binary Matrix**: 8-directional grid, 0 = free. BFS is enough (unit
  costs); A\* with Chebyshev distance is a known speed-up.
- **LC 743 Network Delay Time**: Dijkstra = A\* with `h = 0`.
- **LC 1631 Path With Minimum Effort** and **LC 778 Swim in Rising Water**: Dijkstra on a grid
  with a different cost.
- **LC 773 Sliding Puzzle**: the state graph is implicit; A\* with Manhattan distance over tiles
  is the classic heuristic.

</details>

<details>
<summary><b>Q:</b> Interview: "A* is fast on my grid but sometimes returns a longer path." First three things you check?</summary>

**A:** (1) Is `h` admissible for the move set (Manhattan with diagonals is not)? (2) When a cheaper
`g` is found for an open node, is the node updated (or re-pushed) and its parent changed? (3) Is
the goal tested when it is **popped**, not when it is first generated? Testing on generation can
return a non-optimal path.

</details>

## Try it yourself

1. **Fix the chained comparisons.** Rewrite the bounds checks in C and C++ as
   `0 <= x && x < len` and compile with `-Wall -Wextra` until it is clean.
   <details><summary>Hint</summary><code>gcc -Wall -o astar C/astar.c -lm</code> lists every
   line; also fix <code>lowestf</code> while you are in <code>search</code>.</details>

2. **Octile heuristic + no corner cutting** in the Python version.
   <details><summary>Hint</summary>Add a <code>HEURISTIC == 2</code> branch; in
   <code>get_successors</code>, for a diagonal move also check the two orthogonal cells.</details>

3. **Use a heap.** Replace the `min(...)` scan in Python with `heapq` and lazy deletion, then time
   it on a 500×500 grid.
   <details><summary>Hint</summary>Push <code>(f, counter, pos)</code> tuples; the counter breaks
   ties without comparing nodes. Skip popped entries whose <code>pos</code> is closed.</details>

4. **Compare the three searches.** Run BFS, Dijkstra and A\* on the same grid and print how many
   nodes each expands.
   <details><summary>Hint</summary>One function with a <code>priority(g, h)</code> parameter:
   <code>g</code> (Dijkstra), <code>g + h</code> (A\*), and a FIFO queue for BFS.</details>

5. **Finish a language.** Implement A\* in `Javascript/astar.js` (empty today) using the Python
   version as the spec, plus a small test that checks path length on a fixed grid.
   <details><summary>Hint</summary>Fix a hard-coded grid so the expected optimal cost is known;
   that turns the README's language list into something testable.</details>

## Go deeper

- Peter E. Hart, Nils J. Nilsson, Bertram Raphael, "A Formal Basis for the Heuristic Determination
  of Minimum Cost Paths", _IEEE Transactions on Systems Science and Cybernetics_ 4(2), 1968.
- Edsger W. Dijkstra, "A note on two problems in connexion with graphs", _Numerische Mathematik_ 1, 1959.
- Stuart Russell and Peter Norvig, _Artificial Intelligence: A Modern Approach_, chapter 3
  (informed search, admissibility and consistency).
- Amit Patel, "Amit's A\* Pages" (Red Blob Games), heuristics for grids and implementation notes.
- Steven M. LaValle, _Planning Algorithms_, Cambridge University Press, 2006, chapter 2 (discrete
  planning).
