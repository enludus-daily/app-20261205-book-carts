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

func (r *Room) solveCount(p int, cs []Cart) (int, int) {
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
				return int(dd) + 1, len(dist)
			}
			k := key(np, nc)
			if _, s := dist[k]; s {
				continue
			}
			dist[k] = dd + 1
			q = append(q, node{np, nc})
		}
	}
	return -1, len(dist)
}

func stats() {
	sc := bufio.NewScanner(os.Stdin)
	sc.Buffer(make([]byte, 1<<20), 1<<20)
	for sc.Scan() {
		var r rec
		json.Unmarshal(sc.Bytes(), &r)
		room := fromRec(r)
		opt, n := room.solveCount(room.Player, room.Carts)
		fmt.Println(r.Seed, opt, n)
	}
}
