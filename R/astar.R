#!/usr/bin/env Rscript
# A* on a random grid, in R. Base R only, no packages.
# Run: Rscript R/astar.R [seed]
# Coordinates are (row, col), like the Python version (1-based here, as R is).

DIAGONALS   <- TRUE
HEURISTIC   <- "euclidean"   # or "manhattan"
LENGTH      <- 70L
HEIGHT      <- 20L
P_WALLS     <- 0.2
P_HEURISTIC <- 0.8           # start and goal at least 80% of the grid diagonal apart

FREE <- 0L; WALL <- 1L; PATH <- 2L; END <- 3L

MOVES <- rbind(c(-1, 0, 1), c(0, -1, 1), c(1, 0, 1), c(0, 1, 1))
if (DIAGONALS) {
  MOVES <- rbind(MOVES, c(-1, -1, sqrt(2)), c(-1, 1, sqrt(2)),
                        c(1, -1, sqrt(2)),  c(1, 1, sqrt(2)))
}

heuristic <- function(a, b) {
  d <- a - b
  if (HEURISTIC == "manhattan") sum(abs(d)) else sqrt(sum(d * d))
}

make_world <- function(length, height, p_walls) {
  grid <- matrix(ifelse(runif(length * height) < p_walls, WALL, FREE),
                 nrow = height, ncol = length)
  grid[c(1, height), ] <- WALL
  grid[, c(1, length)] <- WALL
  grid
}

random_free_position <- function(grid) {
  free <- which(grid == FREE, arr.ind = TRUE)
  if (nrow(free) == 0) return(NULL)
  free[sample.int(nrow(free), 1), , drop = TRUE]
}

# Draw start and goal until they are at least p_heuristic * diagonal apart.
start_goal <- function(grid, p_heuristic) {
  target <- heuristic(c(1, 1), dim(grid)) * p_heuristic
  for (i in seq_len(length(grid) * 100)) {
    s <- random_free_position(grid)
    g <- random_free_position(grid)
    if (is.null(s) || is.null(g)) return(NULL)
    if (heuristic(s, g) >= target) return(list(start = unname(s), goal = unname(g)))
  }
  NULL
}

print_world <- function(grid) {
  esc <- "\033"
  glyph <- c(" ", paste0(esc, "[31m", "\u2588", esc, "[0m"),
             paste0(esc, "[34m", "\u00a4", esc, "[0m"), paste0(esc, "[32mx", esc, "[0m"))
  for (r in seq_len(nrow(grid))) cat(glyph[grid[r, ] + 1L], "\n", sep = "")
}

# Binary min-heap on f-cost, kept in two growable vectors (f, cell index).
heap_new <- function() {
  e <- new.env()
  e$f <- numeric(64); e$k <- integer(64); e$n <- 0L
  e
}
heap_push <- function(h, f, k) {
  if (h$n == length(h$f)) { length(h$f) <- 2 * h$n; length(h$k) <- 2 * h$n }
  h$n <- h$n + 1L
  i <- h$n
  h$f[i] <- f; h$k[i] <- k
  while (i > 1L) {
    p <- i %/% 2L
    if (h$f[p] <= h$f[i]) break
    tf <- h$f[p]; h$f[p] <- h$f[i]; h$f[i] <- tf
    tk <- h$k[p]; h$k[p] <- h$k[i]; h$k[i] <- tk
    i <- p
  }
}
heap_pop <- function(h) {
  top <- h$k[1]
  h$f[1] <- h$f[h$n]; h$k[1] <- h$k[h$n]
  h$n <- h$n - 1L
  i <- 1L
  repeat {
    l <- 2L * i; r <- l + 1L; m <- i
    if (l <= h$n && h$f[l] < h$f[m]) m <- l
    if (r <= h$n && h$f[r] < h$f[m]) m <- r
    if (m == i) break
    tf <- h$f[m]; h$f[m] <- h$f[i]; h$f[i] <- tf
    tk <- h$k[m]; h$k[m] <- h$k[i]; h$k[i] <- tk
    i <- m
  }
  top
}

# Returns the path as a 2-column (row, col) matrix, or NULL.
search <- function(grid, start, goal) {
  height <- nrow(grid); length <- ncol(grid)
  key <- function(r, c) (c - 1L) * height + r          # R's column-major index
  rc  <- function(k) c((k - 1L) %% height + 1L, (k - 1L) %/% height + 1L)

  g      <- rep(Inf, height * length)
  parent <- integer(height * length)
  closed <- logical(height * length)
  open   <- heap_new()

  s <- key(start[1], start[2]); goal_key <- key(goal[1], goal[2])
  g[s] <- 0
  heap_push(open, heuristic(start, goal), s)

  while (open$n > 0L) {
    current <- heap_pop(open)
    if (closed[current]) next                           # stale heap entry
    if (current == goal_key) {
      path <- integer(0)
      k <- current
      while (k != 0L) { path <- c(k, path); k <- parent[k] }
      return(t(vapply(path, rc, numeric(2))))
    }
    closed[current] <- TRUE

    p <- rc(current)
    for (m in seq_len(nrow(MOVES))) {
      nr <- p[1] + MOVES[m, 1]; nc <- p[2] + MOVES[m, 2]
      if (nr < 1 || nr > height || nc < 1 || nc > length) next
      if (grid[nr, nc] != FREE) next
      nxt <- key(nr, nc)
      if (closed[nxt]) next
      tentative <- g[current] + MOVES[m, 3]
      if (tentative < g[nxt]) {
        g[nxt] <- tentative
        parent[nxt] <- current
        heap_push(open, tentative + heuristic(c(nr, nc), goal), nxt)
      }
    }
  }
  NULL
}

main <- function() {
  args <- commandArgs(trailingOnly = TRUE)
  seed <- if (length(args) >= 1 && grepl("^[0-9]+$", args[1])) as.integer(args[1]) else
    as.integer(as.numeric(Sys.time()) %% .Machine$integer.max)
  set.seed(seed)

  grid <- make_world(LENGTH, HEIGHT, P_WALLS)
  print_world(grid)

  ends <- start_goal(grid, P_HEURISTIC)
  if (is.null(ends)) {
    cat("\033[31mCouldn't find start and goal respecting the constraints.\033[0m\n")
    return(invisible())
  }
  cat(sprintf("seed %d  start [%d,%d]  goal [%d,%d]\n", seed,
              ends$start[1], ends$start[2], ends$goal[1], ends$goal[2]))

  t0 <- proc.time()[["elapsed"]]
  path <- search(grid, ends$start, ends$goal)
  elapsed <- proc.time()[["elapsed"]] - t0

  if (is.null(path)) {
    cat("\033[31mPath not found\033[0m\n")
  } else {
    cat(sprintf("\033[32mFound path.\033[0m %d cells\n", nrow(path)))
    grid[path] <- PATH
    grid[path[c(1, nrow(path)), , drop = FALSE]] <- END
  }
  cat(sprintf("Search() Execution Time : %.6f seconds\n", elapsed))
  print_world(grid)
}

main()
