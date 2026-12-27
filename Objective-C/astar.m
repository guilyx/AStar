// A* on a random grid, in Objective-C (Foundation only).
// Manual retain/release (no ARC), so the same file builds with GCC + GNUstep and with clang.
// Build on macOS:  clang -framework Foundation Objective-C/astar.m -o astar
// Build on Linux:  gcc -std=gnu11 $(gnustep-config --objc-flags) Objective-C/astar.m $(gnustep-config --base-libs) -o astar
// Run:             ./astar [seed]
// Coordinates are (row, col), like the Python version.

#import <Foundation/Foundation.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static const BOOL DIAGONALS = YES;
static const BOOL MANHATTAN = NO; // NO = Euclidean
static const int LENGTH = 70;
static const int HEIGHT = 20;
static const double P_WALLS = 0.2;
static const double P_HEURISTIC = 0.8; // start and goal at least 80% of the grid diagonal apart

enum { FREE = 0, WALL = 1, PATH = 2, END = 3 };

typedef struct { int r, c; } Pos;

static double heuristic(Pos a, Pos b) {
    double dr = a.r - b.r, dc = a.c - b.c;
    return MANHATTAN ? fabs(dr) + fabs(dc) : sqrt(dr * dr + dc * dc);
}

// Small seedable PRNG (xorshift32) so a run can be reproduced on any platform.
@interface Rng : NSObject {
    uint32_t _s;
}
- (instancetype)initWithSeed:(uint32_t)seed;
- (double)next; // [0, 1)
@end

@implementation Rng
- (instancetype)initWithSeed:(uint32_t)seed {
    if ((self = [super init])) _s = seed ? seed : 0x9e3779b9u;
    return self;
}
- (double)next {
    _s ^= _s << 13; _s ^= _s >> 17; _s ^= _s << 5;
    return _s / 4294967296.0;
}
@end

@interface World : NSObject {
@public
    int length, height;
    unsigned char *grid; // height * length, row-major
    Rng *rng;
}
- (instancetype)initWithLength:(int)l height:(int)h walls:(double)p rng:(Rng *)r;
- (BOOL)randomFree:(Pos *)pos;
- (BOOL)startGoal:(double)p start:(Pos *)s goal:(Pos *)g;
- (void)addPath:(const Pos *)path count:(int)n;
- (void)print;
@end

@implementation World
- (instancetype)initWithLength:(int)l height:(int)h walls:(double)p rng:(Rng *)r {
    if ((self = [super init])) {
        length = l; height = h; rng = [r retain];
        grid = calloc((size_t)l * h, 1);
        for (int i = 0; i < h; i++)
            for (int j = 0; j < l; j++) {
                BOOL border = i == 0 || i == h - 1 || j == 0 || j == l - 1;
                grid[i * l + j] = (border || [rng next] < p) ? WALL : FREE;
            }
    }
    return self;
}
- (void)dealloc {
    free(grid);
    [rng release];
    [super dealloc];
}
- (BOOL)randomFree:(Pos *)pos {
    for (int i = 0; i < length * height * 100; i++) {
        int r = (int)([rng next] * height), c = (int)([rng next] * length);
        if (grid[r * length + c] == FREE) { *pos = (Pos){r, c}; return YES; }
    }
    return NO;
}
// Draw start and goal until they are at least p * diagonal apart.
- (BOOL)startGoal:(double)p start:(Pos *)s goal:(Pos *)g {
    double target = heuristic((Pos){0, 0}, (Pos){height - 1, length - 1}) * p;
    for (int i = 0; i < length * height * 100; i++) {
        if (![self randomFree:s] || ![self randomFree:g]) return NO;
        if (heuristic(*s, *g) >= target) return YES;
    }
    return NO;
}
- (void)addPath:(const Pos *)path count:(int)n {
    for (int i = 0; i < n; i++)
        grid[path[i].r * length + path[i].c] = (i == 0 || i == n - 1) ? END : PATH;
}
- (void)print {
    for (int i = 0; i < height; i++) {
        for (int j = 0; j < length; j++) {
            switch (grid[i * length + j]) {
                case WALL: fputs("\x1b[31m\u2588\x1b[0m", stdout); break;
                case PATH: fputs("\x1b[34m\u00a4\x1b[0m", stdout); break;
                case END:  fputs("\x1b[32mx\x1b[0m", stdout); break;
                default:   fputc(' ', stdout);
            }
        }
        fputc('\n', stdout);
    }
}
@end

// Binary min-heap on f-cost.
typedef struct { double f; int key; } Node;
typedef struct { Node *a; int n, cap; } Heap;

static void heapPush(Heap *h, double f, int key) {
    if (h->n == h->cap) { h->cap = h->cap ? h->cap * 2 : 64; h->a = realloc(h->a, sizeof(Node) * h->cap); }
    int i = h->n++;
    h->a[i] = (Node){f, key};
    while (i > 0) {
        int p = (i - 1) / 2;
        if (h->a[p].f <= h->a[i].f) break;
        Node t = h->a[p]; h->a[p] = h->a[i]; h->a[i] = t;
        i = p;
    }
}

static int heapPop(Heap *h) {
    int top = h->a[0].key;
    h->a[0] = h->a[--h->n];
    int i = 0;
    for (;;) {
        int l = 2 * i + 1, r = l + 1, m = i;
        if (l < h->n && h->a[l].f < h->a[m].f) m = l;
        if (r < h->n && h->a[r].f < h->a[m].f) m = r;
        if (m == i) break;
        Node t = h->a[m]; h->a[m] = h->a[i]; h->a[i] = t;
        i = m;
    }
    return top;
}

// Returns the path length (0 if none) and fills *outPath (caller frees).
static int search(World *w, Pos start, Pos goal, Pos **outPath) {
    static const int MOVES[8][2] = {{-1, 0}, {0, -1}, {1, 0}, {0, 1}, {-1, -1}, {-1, 1}, {1, -1}, {1, 1}};
    int nMoves = DIAGONALS ? 8 : 4, L = w->length, N = w->length * w->height;
    double *g = malloc(sizeof(double) * N);
    int *parent = malloc(sizeof(int) * N);
    unsigned char *closed = calloc(N, 1);
    for (int i = 0; i < N; i++) { g[i] = INFINITY; parent[i] = -1; }
    Heap open = {0};

    int s = start.r * L + start.c, goalKey = goal.r * L + goal.c, found = 0;
    g[s] = 0;
    heapPush(&open, heuristic(start, goal), s);

    while (open.n > 0) {
        int cur = heapPop(&open);
        if (closed[cur]) continue; // stale heap entry
        if (cur == goalKey) {
            for (int k = cur; k != -1; k = parent[k]) found++;
            *outPath = malloc(sizeof(Pos) * found);
            int i = found;
            for (int k = cur; k != -1; k = parent[k]) (*outPath)[--i] = (Pos){k / L, k % L};
            break;
        }
        closed[cur] = 1;
        int r = cur / L, c = cur % L;
        for (int m = 0; m < nMoves; m++) {
            int nr = r + MOVES[m][0], nc = c + MOVES[m][1];
            if (nr < 0 || nr >= w->height || nc < 0 || nc >= L) continue;
            int next = nr * L + nc;
            if (w->grid[next] != FREE || closed[next]) continue;
            double tentative = g[cur] + (m < 4 ? 1.0 : M_SQRT2);
            if (tentative < g[next]) {
                g[next] = tentative;
                parent[next] = cur;
                heapPush(&open, tentative + heuristic((Pos){nr, nc}, goal), next);
            }
        }
    }
    free(g); free(parent); free(closed); free(open.a);
    return found;
}

int main(int argc, const char *argv[]) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    {
        uint32_t seed = (uint32_t)time(NULL);
        if (argc > 1 && argv[1][0] && strspn(argv[1], "0123456789") == strlen(argv[1]))
            seed = (uint32_t)strtoul(argv[1], NULL, 10);

        Rng *rng = [[Rng alloc] initWithSeed:seed];
        World *world = [[World alloc] initWithLength:LENGTH height:HEIGHT walls:P_WALLS rng:rng];
        [world print];

        Pos start, goal;
        if (![world startGoal:P_HEURISTIC start:&start goal:&goal]) {
            puts("\x1b[31mCouldn't find start and goal respecting the constraints.\x1b[0m");
            [world release];
            [rng release];
            [pool drain];
            return 0;
        }
        printf("seed %u  start [%d,%d]  goal [%d,%d]\n", seed, start.r, start.c, goal.r, goal.c);

        Pos *path = NULL;
        NSDate *t0 = [NSDate date];
        int n = search(world, start, goal, &path);
        double secs = -[t0 timeIntervalSinceNow];

        if (n == 0) {
            puts("\x1b[31mPath not found\x1b[0m");
        } else {
            printf("\x1b[32mFound path.\x1b[0m %d cells\n", n);
            [world addPath:path count:n];
        }
        printf("Search() Execution Time : %.6f seconds\n", secs);
        [world print];
        free(path);
        [world release];
        [rng release];
    }
    [pool drain];
    return 0;
}
