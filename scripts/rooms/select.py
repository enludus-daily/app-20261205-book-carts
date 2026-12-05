#!/usr/bin/env python3
"""部屋を選んで App/Sources/Model/RoomData.swift を書く。
使い方: cd scripts/rooms && go build -o gen . && ./gen 1000 4 100000 > all.jsonl（好きなだけ回して止める）
        ./gen stats < all.jsonl > stats.txt && python3 select.py all.jsonl stats.txt
- 本館 40（やさしい 13・ふつう 14・むずかしい 13）。むずかしいは「順番で手数が変わる」部屋だけ（毎夜 1 部屋は必ず入る）
- Pro の 3 館に 20 ずつ
- 解き手の状態の数が 30 万以下の部屋だけ（テストで全部の最短手数を確かめるため）
"""
import json, sys, random
from pathlib import Path

recs = [json.loads(l) for l in open(sys.argv[1])]
states = {}
for line in open(sys.argv[2]):
    f = line.split()
    states[int(f[0])] = (int(f[1]), int(f[2]), f[3] if len(f) > 3 else '')

def order_matters(r):
    if r['gh'] < 0 or r['gn'] < 0: return True
    return max(r['gh'], r['gn']) / r['opt'] >= 1.3 or abs(r['gh'] - r['gn']) / min(r['gh'], r['gn']) >= 0.3

seen_rows = set()
ok = []
for r in recs:
    opt, n, path = states[r['seed']]
    r['path'] = path
    assert opt == r['opt'], r['seed']
    if n > 300000: continue
    k = '/'.join(r['rows']) + str(r['carts'])
    if k in seen_rows: continue
    seen_rows.add(k)
    r['om'] = order_matters(r)
    ok.append(r)

used = set()
def take(pred, n, key):
    pool = sorted([r for r in ok if r['seed'] not in used and pred(r)], key=key)
    got = pool[:n]
    assert len(got) == n, (n, len(pool))
    for r in got: used.add(r['seed'])
    return got

hi = lambda r: (-r['rnd'], r['seed'])
main = []
main += [dict(r, tier=2) for r in take(lambda r: r['om'] and r['level'] >= 1 and r['hfs'], 13, hi)]
main += [dict(r, tier=0) for r in take(lambda r: r['level'] == 0 and r['hfs'], 13, hi)]
main += [dict(r, tier=1) for r in take(lambda r: r['level'] == 1 and r['hfs'], 14, hi)]
libs = {0: main}
rng = random.Random(5)
for lib in (1, 2, 3):
    rooms = []
    rooms += [dict(r, tier=0) for r in take(lambda r: r['level'] == 0, 6, lambda r: rng.random())]
    rooms += [dict(r, tier=1) for r in take(lambda r: r['level'] == 1, 7, lambda r: rng.random())]
    rooms += [dict(r, tier=2) for r in take(lambda r: r['level'] == 2 or r['om'], 7, lambda r: rng.random())]
    libs[lib] = rooms

lines = []
summary = []
for lib, rooms in libs.items():
    rooms.sort(key=lambda r: (r['tier'], r['opt']))
    for num, r in enumerate(rooms):
        carts = ','.join(f'{p}:{m}' for p, m in r['carts'])
        lines.append(f'    "{lib}|{num}|{r["tier"]}|{r["opt"]}|{r["player"]}|{carts}|{"/".join(r["rows"])}|{r["path"]}",')
        summary.append((lib, r))

out = Path(__file__).resolve().parents[2] / 'App/Sources/Model/RoomData.swift'
out.write_text('''import Foundation

// 部屋のデータ（scripts/rooms/select.py が書く。手で直さない）。
// 館|番号|段階|最短手数|司書の位置|台車（位置:ジャンルのビット）|部屋（# 壁・. 床・R G Y B 棚の前）
enum RoomData {
    static let all: [Room] = source.compactMap(parse)

    static func rooms(library: Int) -> [Room] { byLibrary[library] ?? [] }

    private static let byLibrary: [Int: [Room]] = Dictionary(grouping: all, by: \\.library)

    static func parse(_ line: String) -> Room? {
        let f = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard f.count >= 7, let lib = Int(f[0]), let num = Int(f[1]), let tier = Int(f[2]), let par = Int(f[3]), let player = Int(f[4]) else { return nil }
        let carts: [(Int, UInt8)] = f[5].split(separator: ",").compactMap { part in
            let pm = part.split(separator: ":")
            guard pm.count == 2, let p = Int(pm[0]), let m = UInt8(pm[1]) else { return nil }
            return (p, m)
        }
        let rows = f[6].split(separator: "/").map(String.init)
        let path = f.count > 7 ? f[7] : ""
        return Room(number: num, library: lib, rows: rows, player: player, carts: carts, par: par, tier: tier, path: path)
    }

    private static let source: [String] = [
''' + '\n'.join(lines) + '''
    ]
}
''')
import statistics as st
m = libs[0]
print('main rnd mean', round(st.mean(r['rnd'] for r in m), 3), 'om', sum(r['om'] for r in m), 'hfs', sum(r['hfs'] for r in m))
for t in range(3):
    print(' tier', t, 'rnd', round(st.mean(r['rnd'] for r in m if r['tier'] == t), 3), 'opt', [r['opt'] for r in m if r['tier'] == t])
dif = [abs(r['gh'] - r['gn']) / min(r['gh'], r['gn']) for r in m if r['gh'] > 0 and r['gn'] > 0]
print('main heavy-vs-near diff>=30%:', sum(d >= 0.3 for d in dif), '/', len(dif), 'greedy fails', sum(1 for r in m if r['gh'] < 0 or r['gn'] < 0))
print('all rnd mean', round(st.mean(r['rnd'] for _, r in summary), 3), 'rooms', len(summary))
