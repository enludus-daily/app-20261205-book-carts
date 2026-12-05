package main

import (
	"encoding/json"
	"fmt"
	"math/bits"
	"math/rand"
	"os"
	"sort"
	"strconv"
	"time"
)

var DX = [4]int{0, 1, 0, -1}
var DY = [4]int{-1, 0, 1, 0}

type Cart struct {
	Pos  int
	Mask uint8
}

type Room struct {
	W, H   int
	Wall   []bool
	Goal   []uint8
	Player int
	Carts  []Cart
}

func pop(m uint8) int { return bits.OnesCount8(m) }

// step: 1 手。戻り値 新しい player, carts, 押した台車の番号(-1), ok
func (r *Room) step(p int, cs []Cart, d int) (int, []Cart, int, bool) {
	w := r.W
	n := p + DY[d]*w + DX[d]
	if r.Wall[n] {
		return 0, nil, -1, false
	}
	ci := -1
	for i, c := range cs {
		if c.Pos == n {
			ci = i
		}
	}
	if ci < 0 {
		return n, cs, -1, true
	}
	occ := func(t int) bool {
		for _, c := range cs {
			if c.Pos == t {
				return true
			}
		}
		return false
	}
	c := cs[ci]
	heavy := pop(c.Mask) >= 2
	cur := n
	moved := 0
	for {
		t := cur + DY[d]*w + DX[d]
		if r.Wall[t] || occ(t) {
			break
		}
		cur = t
		moved++
		if !heavy {
			break
		}
	}
	if moved == 0 {
		return 0, nil, -1, false
	}
	m := c.Mask
	if g := r.Goal[cur]; g != 0 && m&g != 0 {
		m &^= g
	}
	out := make([]Cart, 0, len(cs))
	for i, x := range cs {
		if i == ci {
			if m != 0 {
				out = append(out, Cart{cur, m})
			}
		} else {
			out = append(out, x)
		}
	}
	return n, out, ci, true
}

func key(p int, cs []Cart) uint64 {
	ks := make([]int, len(cs))
	for i, c := range cs {
		ks[i] = c.Pos<<4 | int(c.Mask)
	}
	sort.Ints(ks)
	k := uint64(p)
	for _, x := range ks {
		k = k<<11 | uint64(x)
	}
	k = k<<3 | uint64(len(cs))
	return k
}

type node struct {
	p  int
	cs []Cart
}

// 最短の手数（歩き＋押し）。0 以下は解けない(-1)・上限(-2)
func (r *Room) solve(p int, cs []Cart, cap int) int {
	if len(cs) == 0 {
		return 0
	}
	dist := map[uint64]int32{key(p, cs): 0}
	q := []node{{p, cs}}
	for h := 0; h < len(q); h++ {
		cur := q[h]
		dd := dist[key(cur.p, cur.cs)]
		for d := 0; d < 4; d++ {
			np, nc, _, ok := r.step(cur.p, cur.cs, d)
			if !ok {
				continue
			}
			if len(nc) == 0 {
				return int(dd) + 1
			}
			k := key(np, nc)
			if _, s := dist[k]; s {
				continue
			}
			dist[k] = dd + 1
			if len(dist) > cap {
				return -2
			}
			q = append(q, node{np, nc})
		}
	}
	return -1
}

func (r *Room) reach(p int, cs []Cart) ([]bool, int) {
	seen := make([]bool, r.W*r.H)
	occ := make([]bool, r.W*r.H)
	for _, c := range cs {
		occ[c.Pos] = true
	}
	st := []int{p}
	seen[p] = true
	mn := p
	for len(st) > 0 {
		x := st[len(st)-1]
		st = st[:len(st)-1]
		for d := 0; d < 4; d++ {
			y := x + DY[d]*r.W + DX[d]
			if r.Wall[y] || occ[y] || seen[y] {
				continue
			}
			seen[y] = true
			if y < mn {
				mn = y
			}
			st = append(st, y)
		}
	}
	return seen, mn
}

// 押しの単位で解けるか。上限に当たったら true（詰みとは言わない）
func (r *Room) solvable(p int, cs []Cart, cap int) bool {
	if len(cs) == 0 {
		return true
	}
	_, mn := r.reach(p, cs)
	seen := map[uint64]bool{key(mn, cs): true}
	st := []node{{p, cs}}
	for len(st) > 0 {
		cur := st[len(st)-1]
		st = st[:len(st)-1]
		rc, _ := r.reach(cur.p, cur.cs)
		for _, c := range cur.cs {
			for d := 0; d < 4; d++ {
				stand := c.Pos - DY[d]*r.W - DX[d]
				if stand < 0 || stand >= len(rc) || !rc[stand] {
					continue
				}
				np, nc, _, ok := r.step(stand, cur.cs, d)
				if !ok {
					continue
				}
				if len(nc) == 0 {
					return true
				}
				_, m2 := r.reach(np, nc)
				k := key(m2, nc)
				if seen[k] {
					continue
				}
				seen[k] = true
				if len(seen) > cap {
					return true
				}
				st = append(st, node{np, nc})
			}
		}
	}
	return false
}

func manh(r *Room, a, b int) int {
	ax, ay, bx, by := a%r.W, a/r.W, b%r.W, b/r.W
	dx, dy := ax-bx, ay-by
	if dx < 0 {
		dx = -dx
	}
	if dy < 0 {
		dy = -dy
	}
	return dx + dy
}

type gnode struct {
	p  int
	cs []Cart
	d  int
	ti int
}

// 1 つずつ下ろす解き手。order 0: 重い順, 1: 近い順。-1 は失敗
func (r *Room) greedy(order int) int {
	p, cs := r.Player, r.Carts
	total := 0
	for it := 0; it < 16; it++ {
		if len(cs) == 0 {
			return total
		}
		idx := make([]int, len(cs))
		for i := range idx {
			idx[i] = i
		}
		pp := p
		sort.SliceStable(idx, func(a, b int) bool {
			ca, cb := cs[idx[a]], cs[idx[b]]
			ha, hb := pop(ca.Mask), pop(cb.Mask)
			da, db := manh(r, ca.Pos, pp), manh(r, cb.Pos, pp)
			if order == 0 {
				if ha != hb {
					return ha > hb
				}
				return da < db
			}
			if da != db {
				return da < db
			}
			return ha > hb
		})
		tgt := idx[0]
		seen := map[uint64]bool{}
		k0 := key(p, cs)<<3 | uint64(tgt)
		seen[k0] = true
		q := []gnode{{p, cs, 0, tgt}}
		found := false
		for h := 0; h < len(q) && !found; h++ {
			cur := q[h]
			if cur.d > 120 || len(seen) > 400000 {
				break
			}
			for d := 0; d < 4; d++ {
				np, nc, pi, ok := r.step(cur.p, cur.cs, d)
				if !ok {
					continue
				}
				ni := cur.ti
				done := false
				if pi == cur.ti {
					if len(nc) < len(cur.cs) || nc[cur.ti].Mask != cur.cs[cur.ti].Mask {
						done = true
					}
				} else if pi != -1 && len(nc) < len(cur.cs) && pi < cur.ti {
					ni = cur.ti - 1
				}
				if done {
					if len(nc) > 0 && !r.solvable(np, nc, 60000) {
						continue
					}
					p, cs = np, nc
					total += cur.d + 1
					found = true
					break
				}
				k := key(np, nc)<<3 | uint64(ni)
				if seen[k] {
					continue
				}
				seen[k] = true
				q = append(q, gnode{np, nc, cur.d + 1, ni})
			}
		}
		if !found {
			return -1
		}
	}
	if len(cs) == 0 {
		return total
	}
	return -1
}

func (r *Room) randomStuck(trials, moves int, seed int64) float64 {
	rng := rand.New(rand.NewSource(seed))
	stuck := 0
	memo := map[uint64]bool{}
	for t := 0; t < trials; t++ {
		p, cs := r.Player, r.Carts
		for m := 0; m < moves; m++ {
			np, nc, pi, ok := r.step(p, cs, rng.Intn(4))
			if !ok {
				continue
			}
			p, cs = np, nc
			if len(cs) == 0 {
				break
			}
			if pi == -1 {
				continue
			}
			_, mn := r.reach(p, cs)
			k := key(mn, cs)
			ok2, hit := memo[k]
			if !hit {
				ok2 = r.solvable(p, cs, 100000)
				memo[k] = ok2
			}
			if !ok2 {
				stuck++
				break
			}
		}
	}
	return float64(stuck) / float64(trials)
}

func (r *Room) heavyFirstStuck() bool {
	rc, _ := r.reach(r.Player, r.Carts)
	for _, c := range r.Carts {
		if pop(c.Mask) < 2 {
			continue
		}
		for d := 0; d < 4; d++ {
			stand := c.Pos - DY[d]*r.W - DX[d]
			if !rc[stand] {
				continue
			}
			np, nc, _, ok := r.step(stand, r.Carts, d)
			if ok && len(nc) > 0 && !r.solvable(np, nc, 200000) {
				return true
			}
		}
	}
	return false
}

func make_(seed int64, level int) *Room {
	rng := rand.New(rand.NewSource(seed))
	pick := func(xs ...int) int { return xs[rng.Intn(len(xs))] }
	var iw, ih int
	switch level {
	case 0:
		iw, ih = pick(5, 6), pick(5, 6)
	case 1:
		iw, ih = pick(6, 7), pick(6, 7)
	default:
		iw, ih = 7, pick(7, 8)
	}
	w, h := iw+2, ih+2
	wall := make([]bool, w*h)
	for x := 0; x < w; x++ {
		wall[x] = true
		wall[(h-1)*w+x] = true
	}
	for y := 0; y < h; y++ {
		wall[y*w] = true
		wall[y*w+w-1] = true
	}
	nb := 1 + rng.Intn(3+level*2)
	for i := 0; i < nb; i++ {
		x, y := 1+rng.Intn(iw), 2+rng.Intn(ih-1)
		wall[y*w+x] = true
		if rng.Float64() < 0.5 && x < iw {
			wall[y*w+x+1] = true
		}
	}
	var floor []int
	for i := range wall {
		if !wall[i] {
			floor = append(floor, i)
		}
	}
	// つながり
	seen := map[int]bool{floor[0]: true}
	st := []int{floor[0]}
	for len(st) > 0 {
		x := st[len(st)-1]
		st = st[:len(st)-1]
		for d := 0; d < 4; d++ {
			y := x + DY[d]*w + DX[d]
			if !wall[y] && !seen[y] {
				seen[y] = true
				st = append(st, y)
			}
		}
	}
	if len(seen) != len(floor) {
		return nil
	}
	ncol := []int{2, 3, 3, 4, 4}[level+rng.Intn(2)]
	cols := rng.Perm(4)[:ncol]
	var gc []int
	for _, i := range floor {
		if wall[i-w] {
			gc = append(gc, i)
		}
	}
	if len(gc) < ncol {
		return nil
	}
	rng.Shuffle(len(gc), func(a, b int) { gc[a], gc[b] = gc[b], gc[a] })
	goal := make([]uint8, w*h)
	for i := 0; i < ncol; i++ {
		goal[gc[i]] = 1 << cols[i]
	}
	var loads []uint8
	nheavy := 1
	if level > 0 {
		nheavy = 1 + rng.Intn(2)
	}
	var cov uint8
	for i := 0; i < nheavy; i++ {
		ab := rng.Perm(ncol)[:2]
		m := uint8(1<<cols[ab[0]] | 1<<cols[ab[1]])
		loads = append(loads, m)
		cov |= m
	}
	for _, c := range cols {
		if cov&(1<<c) == 0 {
			loads = append(loads, 1<<c)
		}
	}
	if level >= 1 && rng.Float64() < 0.5 {
		loads = append(loads, 1<<cols[rng.Intn(ncol)])
	}
	if len(loads) < 2 || len(loads) > 4 {
		return nil
	}
	corner := func(i int) bool {
		return (wall[i-w] || wall[i+w]) && (wall[i-1] || wall[i+1])
	}
	var cand []int
	for _, i := range floor {
		if goal[i] == 0 && !corner(i) {
			cand = append(cand, i)
		}
	}
	if len(cand) < len(loads)+1 {
		return nil
	}
	rng.Shuffle(len(cand), func(a, b int) { cand[a], cand[b] = cand[b], cand[a] })
	r := &Room{W: w, H: h, Wall: wall, Goal: goal}
	used := map[int]bool{}
	for i, m := range loads {
		r.Carts = append(r.Carts, Cart{cand[i], m})
		used[cand[i]] = true
	}
	var pf []int
	for _, i := range floor {
		if !used[i] {
			pf = append(pf, i)
		}
	}
	r.Player = pf[rng.Intn(len(pf))]
	return r
}

func (r *Room) rows() []string {
	var out []string
	for y := 0; y < r.H; y++ {
		s := ""
		for x := 0; x < r.W; x++ {
			i := y*r.W + x
			ch := "."
			if r.Wall[i] {
				ch = "#"
			} else if g := r.Goal[i]; g != 0 {
				ch = string("RGYB"[bits.TrailingZeros8(g)])
			}
			s += ch
		}
		out = append(out, s)
	}
	return out
}

func main() {
	if os.Args[1] == "stats" {
		stats()
		return
	}
	start, _ := strconv.Atoi(os.Args[1])
	step, _ := strconv.Atoi(os.Args[2])
	count, _ := strconv.Atoi(os.Args[3])
	enc := json.NewEncoder(os.Stdout)
	for s := start; s < start+step*count; s += step {
		level := s % 3
		r := make_(int64(s)*7919+13, level)
		if r == nil {
			continue
		}
		t0 := time.Now()
		if !r.solvable(r.Player, r.Carts, 400000) {
			tUns += time.Since(t0)
			continue
		}
		t1 := time.Now()
		opt := r.solve(r.Player, r.Carts, 3000000)
		tOpt += time.Since(t1)
		if opt < 12 || opt > 90 {
			continue
		}
		t2 := time.Now()
		gh, gn := r.greedy(0), r.greedy(1)
		tGr += time.Since(t2)
		var carts [][2]int
		for _, c := range r.Carts {
			carts = append(carts, [2]int{c.Pos, int(c.Mask)})
		}
		enc.Encode(map[string]any{"seed": s, "level": level, "w": r.W, "h": r.H, "rows": r.rows(), "player": r.Player, "carts": carts,
			"opt": opt, "gh": gh, "gn": gn, "hfs": r.heavyFirstStuck(), "rnd": r.randomStuck(100, 30, int64(s))})
	}
	fmt.Fprintln(os.Stderr, "uns", tUns, "opt", tOpt, "greedy", tGr)
}
var tUns, tOpt, tGr time.Duration
