#!/usr/bin/env bash
# A* on a random grid, in pure Bash (4+). No external commands.
# Run: bash Bash/astar.sh [seed]
#
# Bash has no floats, so costs are integers scaled by 1000:
# a straight step costs 1000, a diagonal 1414 (sqrt(2) * 1000).
# The heuristic is octile distance on the same scale, the exact cost of the
# best obstacle-free path on an 8-connected grid (admissible and consistent),
# so the path found is optimal for those step costs.
set -euo pipefail

DIAGONALS=1
LENGTH=70
HEIGHT=20
P_WALLS=20       # percent
P_HEURISTIC=80   # start and goal at least 80% of the grid diagonal apart

FREE=0 WALL=1 PATH=2 FINISH=3
STRAIGHT=1000 DIAG=1414

seed=${1:-$$}
[[ $seed =~ ^[0-9]+$ ]] || { echo "seed must be a number" >&2; exit 1; }
RANDOM=$seed

MOVES=(-1,0 0,-1 1,0 0,1)
((DIAGONALS)) && MOVES+=(-1,-1 -1,1 1,-1 1,1)

# heuristic r1 c1 r2 c2 -> sets H
heuristic() {
  local dr=$(($1 - $3)) dc=$(($2 - $4))
  ((dr < 0)) && dr=$((-dr))
  ((dc < 0)) && dc=$((-dc))
  if ((DIAGONALS)); then
    local lo=$dr hi=$dc
    ((dr > dc)) && lo=$dc hi=$dr
    H=$((DIAG * lo + STRAIGHT * (hi - lo)))
  else
    H=$((STRAIGHT * (dr + dc)))
  fi
}

# World: one flat array, index = row * LENGTH + col.
declare -a grid
for ((r = 0; r < HEIGHT; r++)); do
  for ((c = 0; c < LENGTH; c++)); do
    if ((r == 0 || r == HEIGHT - 1 || c == 0 || c == LENGTH - 1 || RANDOM % 100 < P_WALLS)); then
      grid[r * LENGTH + c]=$WALL
    else
      grid[r * LENGTH + c]=$FREE
    fi
  done
done

print_grid() {
  local r c line
  for ((r = 0; r < HEIGHT; r++)); do
    line=""
    for ((c = 0; c < LENGTH; c++)); do
      case ${grid[r * LENGTH + c]} in
        "$WALL") line+=$'\e[31m█\e[0m' ;;
        "$PATH") line+=$'\e[34m¤\e[0m' ;;
        "$FINISH") line+=$'\e[32mx\e[0m' ;;
        *) line+=" " ;;
      esac
    done
    printf '%s\n' "$line"
  done
}

# random_free -> sets RR RC, returns 1 if none found
random_free() {
  local i
  for ((i = 0; i < LENGTH * HEIGHT * 100; i++)); do
    RR=$((RANDOM % HEIGHT)) RC=$((RANDOM % LENGTH))
    ((grid[RR * LENGTH + RC] == FREE)) && return 0
  done
  return 1
}

# Draw start and goal until they are at least P_HEURISTIC% of the diagonal apart.
start_goal() {
  local i target
  heuristic 0 0 $((HEIGHT - 1)) $((LENGTH - 1))
  target=$((H * P_HEURISTIC / 100))
  for ((i = 0; i < LENGTH * HEIGHT * 100; i++)); do
    random_free || return 1
    SR=$RR SC=$RC
    random_free || return 1
    GR=$RR GC=$RC
    heuristic "$SR" "$SC" "$GR" "$GC"
    ((H >= target)) && return 0
  done
  return 1
}

# Binary min-heap: parallel arrays of f and node index.
declare -a heap_f heap_k
heap_n=0

heap_push() { # f key
  local i=$heap_n p tf tk
  heap_f[i]=$1 heap_k[i]=$2
  heap_n=$((heap_n + 1))
  while ((i > 0)); do
    p=$(((i - 1) / 2))
    ((heap_f[p] <= heap_f[i])) && break
    tf=${heap_f[p]} tk=${heap_k[p]}
    heap_f[p]=${heap_f[i]} heap_k[p]=${heap_k[i]}
    heap_f[i]=$tf heap_k[i]=$tk
    i=$p
  done
}

heap_pop() { # -> sets POP
  local i=0 l r m tf tk last=$((heap_n - 1))
  POP=${heap_k[0]}
  heap_f[0]=${heap_f[last]} heap_k[0]=${heap_k[last]}
  unset 'heap_f[last]' 'heap_k[last]'
  heap_n=$last
  while :; do
    l=$((2 * i + 1)) r=$((2 * i + 2)) m=$i
    ((l < heap_n && heap_f[l] < heap_f[m])) && m=$l
    ((r < heap_n && heap_f[r] < heap_f[m])) && m=$r
    ((m == i)) && break
    tf=${heap_f[m]} tk=${heap_k[m]}
    heap_f[m]=${heap_f[i]} heap_k[m]=${heap_k[i]}
    heap_f[i]=$tf heap_k[i]=$tk
    i=$m
  done
}

# search -> fills PATH_NODES (start..goal), returns 1 if no path
search() {
  local -A g=() parent=() closed=()
  local sk=$((SR * LENGTH + SC)) gk=$((GR * LENGTH + GC))
  local cur r c mv dr dc nr nc nk step t
  g[$sk]=0
  heuristic "$SR" "$SC" "$GR" "$GC"
  heap_push "$H" "$sk"

  while ((heap_n > 0)); do
    heap_pop
    cur=$POP
    [[ -n ${closed[$cur]:-} ]] && continue # stale heap entry
    if ((cur == gk)); then
      PATH_NODES=()
      while :; do
        PATH_NODES=("$cur" "${PATH_NODES[@]}")
        [[ -n ${parent[$cur]:-} ]] || break
        cur=${parent[$cur]}
      done
      return 0
    fi
    closed[$cur]=1
    r=$((cur / LENGTH)) c=$((cur % LENGTH))
    for mv in "${MOVES[@]}"; do
      dr=${mv%,*} dc=${mv#*,}
      nr=$((r + dr)) nc=$((c + dc))
      ((nr < 0 || nr >= HEIGHT || nc < 0 || nc >= LENGTH)) && continue
      nk=$((nr * LENGTH + nc))
      ((grid[nk] == FREE)) || continue
      [[ -n ${closed[$nk]:-} ]] && continue
      if ((dr != 0 && dc != 0)); then step=$DIAG; else step=$STRAIGHT; fi
      t=$((g[$cur] + step))
      if [[ -z ${g[$nk]:-} ]] || ((t < g[$nk])); then
        g[$nk]=$t
        parent[$nk]=$cur
        heuristic "$nr" "$nc" "$GR" "$GC"
        heap_push $((t + H)) "$nk"
      fi
    done
  done
  return 1
}

print_grid
if ! start_goal; then
  printf '\e[31m%s\e[0m\n' "Couldn't find start and goal respecting the constraints."
  exit 0
fi
echo "seed $seed  start [$SR, $SC]  goal [$GR, $GC]"

t0=$EPOCHREALTIME
if search; then
  t1=$EPOCHREALTIME
  printf '\e[32mFound path.\e[0m %d cells\n' "${#PATH_NODES[@]}"
  last=$((${#PATH_NODES[@]} - 1))
  for i in "${!PATH_NODES[@]}"; do
    if ((i == 0 || i == last)); then grid[PATH_NODES[i]]=$FINISH; else grid[PATH_NODES[i]]=$PATH; fi
  done
else
  t1=$EPOCHREALTIME
  printf '\e[31mPath not found\e[0m\n'
fi
# EPOCHREALTIME is "seconds.micros"; subtract as integer microseconds.
us=$(( (10#${t1%.*} * 1000000 + 10#${t1#*.}) - (10#${t0%.*} * 1000000 + 10#${t0#*.}) ))
printf 'Search() Execution Time : %d.%06d seconds\n' $((us / 1000000)) $((us % 1000000))
print_grid
