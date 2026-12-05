package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"os"
)

type rec struct {
	Seed   int      `json:"seed"`
	Rows   []string `json:"rows"`
	Player int      `json:"player"`
	Carts  [][2]int `json:"carts"`
	Opt    int      `json:"opt"`
}

func fromRec(r rec) *Room {
	h := len(r.Rows)
	w := len(r.Rows[0])
	room := &Room{W: w, H: h, Wall: make([]bool, w*h), Goal: make([]uint8, w*h), Player: r.Player}
	for y, row := range r.Rows {
		for x, ch := range row {
			i := y*w + x
			switch ch {
			case '#':
				room.Wall[i] = true
			case 'R':
				room.Goal[i] = 1
			case 'G':
				room.Goal[i] = 2
			case 'Y':
				room.Goal[i] = 4
			case 'B':
				room.Goal[i] = 8
			}
		}
	}
	for _, c := range r.Carts {
		room.Carts = append(room.Carts, Cart{c[0], uint8(c[1])})
	}
	return room
}

type pnode struct {
	p      int
	cs     []Cart
	parent int
	d      byte
}

// 最短の道（U R D L の並び）と、たどった状態の数
func (r *Room) solvePath(p int, cs []Cart) (string, int) {
	seen := map[uint64]bool{key(p, cs): true}
	q := []pnode{{p, cs, -1, 0}}
	for h := 0; h < len(q); h++ {
		cur := q[h]
		for d := 0; d < 4; d++ {
			np, nc, _, ok := r.step(cur.p, cur.cs, d)
			if !ok {
				continue
			}
			if len(nc) == 0 {
				path := []byte{"URDL"[d]}
				for i := h; q[i].parent >= 0; i = q[i].parent {
					path = append(path, q[i].d)
				}
				for i, j := 0, len(path)-1; i < j; i, j = i+1, j-1 {
					path[i], path[j] = path[j], path[i]
				}
				return string(path), len(seen)
			}
			k := key(np, nc)
			if seen[k] {
				continue
			}
			seen[k] = true
			q = append(q, pnode{np, nc, h, "URDL"[d]})
		}
	}
	return "", len(seen)
}

func stats() {
	sc := bufio.NewScanner(os.Stdin)
	sc.Buffer(make([]byte, 1<<20), 1<<20)
	for sc.Scan() {
		var r rec
		json.Unmarshal(sc.Bytes(), &r)
		room := fromRec(r)
		path, n := room.solvePath(room.Player, room.Carts)
		fmt.Println(r.Seed, len(path), n, path)
	}
}
