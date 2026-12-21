class_name ChessEngine
extends RefCounted
## Full FIDE chess rules engine, independent of rendering.
## Board: Array[64], index = rank*8+file, rank 0 = rank1 (White home).
## Pieces: signed ints, abs: 1 pawn 2 knight 3 bishop 4 rook 5 queen 6 king. + white, - black.

var board: Array = []
var turn = 1 # 1 white, -1 black
var castling = {"K": true, "Q": true, "k": true, "q": true}
var ep_square = -1
var halfmove = 0
var fullmove = 1
var history: Array = [] # {move, san, fen_before}
var position_counts = {}

const VALUES := {1: 100, 2: 320, 3: 330, 4: 500, 5: 900, 6: 20000}
const PST_PAWN := [0,0,0,0,0,0,0,0, 5,10,10,-20,-20,10,10,5, 5,-5,-10,0,0,-10,-5,5, 0,0,0,20,20,0,0,0, 5,5,10,25,25,10,5,5, 10,10,20,30,30,20,10,10, 50,50,50,50,50,50,50,50, 0,0,0,0,0,0,0,0]
const PST_KNIGHT := [-50,-40,-30,-30,-30,-30,-40,-50, -40,-20,0,5,5,0,-20,-40, -30,5,10,15,15,10,5,-30, -30,0,15,20,20,15,0,-30, -30,5,15,20,20,15,5,-30, -30,0,10,15,15,10,0,-30, -40,-20,0,0,0,0,-20,-40, -50,-40,-30,-30,-30,-30,-40,-50]
const PST_BISHOP := [-20,-10,-10,-10,-10,-10,-10,-20, -10,5,0,0,0,0,5,-10, -10,10,10,10,10,10,10,-10, -10,0,10,10,10,10,0,-10, -10,5,5,10,10,5,5,-10, -10,0,5,10,10,5,0,-10, -10,0,0,0,0,0,0,-10, -20,-10,-10,-10,-10,-10,-10,-20]
const PST_ROOK := [0,0,5,10,10,5,0,0, -5,0,0,0,0,0,0,-5, -5,0,0,0,0,0,0,-5, -5,0,0,0,0,0,0,-5, -5,0,0,0,0,0,0,-5, -5,0,0,0,0,0,0,-5, 5,10,10,10,10,10,10,5, 0,0,5,10,10,5,0,0]
const PST_QUEEN := [-20,-10,-10,-5,-5,-10,-10,-20, -10,0,5,0,0,5,0,-10, -10,5,5,5,5,5,5,-10, -5,0,5,5,5,5,0,-5, 0,0,5,5,5,5,0,-5, -10,0,5,5,5,5,0,-10, -10,0,0,0,0,0,0,-10, -20,-10,-10,-5,-5,-10,-10,-20]
const PST_KING := [20,30,10,0,0,10,30,20, 20,20,0,0,0,0,20,20, -10,-20,-20,-20,-20,-20,-20,-10, -20,-30,-30,-40,-40,-30,-30,-20, -30,-40,-40,-50,-50,-40,-40,-30, -30,-40,-40,-50,-50,-40,-40,-30, -30,-40,-40,-50,-50,-40,-40,-30, -30,-40,-40,-50,-50,-40,-40,-30]

func _init() -> void:
	reset()

func reset() -> void:
	board = []
	board.resize(64)
	board.fill(0)
	var back = [4, 2, 3, 5, 6, 3, 2, 4]
	for f in 8:
		board[f] = back[f]
		board[8 + f] = 1
		board[48 + f] = -1
		board[56 + f] = -back[f]
	turn = 1
	castling = {"K": true, "Q": true, "k": true, "q": true}
	ep_square = -1
	halfmove = 0
	fullmove = 1
	history.clear()
	position_counts = {_position_key(): 1}

static func file_of(sq: int) -> int: return sq % 8
static func rank_of(sq: int) -> int: return sq / 8
static func sq_name(sq: int) -> String: return "abcdefgh"[file_of(sq)] + str(rank_of(sq) + 1)

func _position_key() -> String:
	var s = ""
	for p in board: s += str(p) + ","
	s += str(turn) + str(castling) + str(ep_square)
	return s

func is_attacked(sq: int, by: int) -> bool:
	var f = file_of(sq); var r = rank_of(sq)
	# pawns
	var pr = r - by
	if pr >= 0 and pr < 8:
		for df in [-1, 1]:
			var pf = f + df
			if pf >= 0 and pf < 8 and board[pr * 8 + pf] == by * 1:
				return true
	# knights
	for d in [[1,2],[2,1],[-1,2],[-2,1],[1,-2],[2,-1],[-1,-2],[-2,-1]]:
		var nf: int = f + d[0]; var nr: int = r + d[1]
		if nf >= 0 and nf < 8 and nr >= 0 and nr < 8 and board[nr * 8 + nf] == by * 2:
			return true
	# king
	for df in [-1, 0, 1]:
		for dr in [-1, 0, 1]:
			if df == 0 and dr == 0: continue
			var nf = f + df; var nr = r + dr
			if nf >= 0 and nf < 8 and nr >= 0 and nr < 8 and board[nr * 8 + nf] == by * 6:
				return true
	# sliders
	for d in [[1,0],[-1,0],[0,1],[0,-1]]:
		var nf = f; var nr = r
		while true:
			nf += d[0]; nr += d[1]
			if nf < 0 or nf > 7 or nr < 0 or nr > 7: break
			var p: int = board[nr * 8 + nf]
			if p != 0:
				if p == by * 4 or p == by * 5: return true
				break
	for d in [[1,1],[1,-1],[-1,1],[-1,-1]]:
		var nf = f; var nr = r
		while true:
			nf += d[0]; nr += d[1]
			if nf < 0 or nf > 7 or nr < 0 or nr > 7: break
			var p: int = board[nr * 8 + nf]
			if p != 0:
				if p == by * 3 or p == by * 5: return true
				break
	return false

func king_square(color: int) -> int:
	for i in 64:
		if board[i] == color * 6: return i
	return -1

func in_check(color: int) -> bool:
	return is_attacked(king_square(color), -color)

func pseudo_moves(color: int) -> Array:
	var moves = []
	for sq in 64:
		var p: int = board[sq]
		if p == 0 or sign(p) != color: continue
		var t = absi(p); var f = file_of(sq); var r = rank_of(sq)
		if t == 1:
			var dir = color
			var start_rank = 1 if color == 1 else 6
			var promo_rank = 7 if color == 1 else 0
			var one = sq + dir * 8
			if one >= 0 and one < 64 and board[one] == 0:
				_add_pawn_move(moves, sq, one, promo_rank)
				var two = sq + dir * 16
				if r == start_rank and board[two] == 0:
					moves.append({"from": sq, "to": two, "piece": p, "capture": 0, "promo": 0, "ep": false, "castle": "", "double": true})
			for df in [-1, 1]:
				var nf = f + df; var nr = r + dir
				if nf < 0 or nf > 7 or nr < 0 or nr > 7: continue
				var to = nr * 8 + nf
				if board[to] != 0 and sign(board[to]) == -color:
					_add_pawn_move(moves, sq, to, promo_rank)
				elif to == ep_square:
					moves.append({"from": sq, "to": to, "piece": p, "capture": -color, "promo": 0, "ep": true, "castle": "", "double": false})
		elif t == 2 or t == 6:
			var deltas: Array = [[1,2],[2,1],[-1,2],[-2,1],[1,-2],[2,-1],[-1,-2],[-2,-1]] if t == 2 else [[1,0],[-1,0],[0,1],[0,-1],[1,1],[1,-1],[-1,1],[-1,-1]]
			for d in deltas:
				var nf: int = f + d[0]; var nr: int = r + d[1]
				if nf < 0 or nf > 7 or nr < 0 or nr > 7: continue
				var to = nr * 8 + nf
				if board[to] == 0 or sign(board[to]) == -color:
					moves.append({"from": sq, "to": to, "piece": p, "capture": board[to], "promo": 0, "ep": false, "castle": "", "double": false})
			if t == 6:
				_add_castles(moves, color)
		else:
			var dirs: Array = []
			if t == 3 or t == 5: dirs += [[1,1],[1,-1],[-1,1],[-1,-1]]
			if t == 4 or t == 5: dirs += [[1,0],[-1,0],[0,1],[0,-1]]
			for d in dirs:
				var nf = f; var nr = r
				while true:
					nf += d[0]; nr += d[1]
					if nf < 0 or nf > 7 or nr < 0 or nr > 7: break
					var to = nr * 8 + nf
					if board[to] == 0:
						moves.append({"from": sq, "to": to, "piece": p, "capture": 0, "promo": 0, "ep": false, "castle": "", "double": false})
					else:
						if sign(board[to]) == -color:
							moves.append({"from": sq, "to": to, "piece": p, "capture": board[to], "promo": 0, "ep": false, "castle": "", "double": false})
						break
	return moves

func _add_pawn_move(moves: Array, from_sq: int, to: int, promo_rank: int) -> void:
	if rank_of(to) == promo_rank:
		for promo in [5, 4, 3, 2]:
			moves.append({"from": from_sq, "to": to, "piece": board[from_sq], "capture": board[to], "promo": promo, "ep": false, "castle": "", "double": false})
	else:
		moves.append({"from": from_sq, "to": to, "piece": board[from_sq], "capture": board[to], "promo": 0, "ep": false, "castle": "", "double": false})

func _add_castles(moves: Array, color: int) -> void:
	var home = 0 if color == 1 else 56
	if board[home + 4] != color * 6 or in_check(color): return
	var ks = "K" if color == 1 else "k"
	var qs = "Q" if color == 1 else "q"
	if castling[ks] and board[home + 7] == color * 4 and board[home + 5] == 0 and board[home + 6] == 0 \
			and not is_attacked(home + 5, -color) and not is_attacked(home + 6, -color):
		moves.append({"from": home + 4, "to": home + 6, "piece": color * 6, "capture": 0, "promo": 0, "ep": false, "castle": ks, "double": false})
	if castling[qs] and board[home + 0] == color * 4 and board[home + 1] == 0 and board[home + 2] == 0 and board[home + 3] == 0 \
			and not is_attacked(home + 3, -color) and not is_attacked(home + 2, -color):
		moves.append({"from": home + 4, "to": home + 2, "piece": color * 6, "capture": 0, "promo": 0, "ep": false, "castle": qs, "double": false})

func legal_moves(color: int = 0) -> Array:
	if color == 0: color = turn
	var result = []
	for m in pseudo_moves(color):
		var undo = _apply(m)
		if not in_check(color):
			result.append(m)
		_unapply(m, undo)
	return result

func _apply(m: Dictionary) -> Dictionary:
	var undo = {"castling": castling.duplicate(), "ep": ep_square, "half": halfmove, "captured_sq": m.to, "captured": board[m.to]}
	var color: int = sign(m.piece)
	board[m.from] = 0
	if m.ep:
		var cap_sq: int = m.to - color * 8
		undo.captured_sq = cap_sq
		undo.captured = board[cap_sq]
		board[cap_sq] = 0
	board[m.to] = color * m.promo if m.promo != 0 else m.piece
	if m.castle != "":
		var home = 0 if color == 1 else 56
		if m.to == home + 6:
			board[home + 5] = board[home + 7]; board[home + 7] = 0
		else:
			board[home + 3] = board[home + 0]; board[home + 0] = 0
	# castling rights
	if absi(m.piece) == 6:
		if color == 1: castling["K"] = false; castling["Q"] = false
		else: castling["k"] = false; castling["q"] = false
	for sq_key in [[0, "Q"], [7, "K"], [56, "q"], [63, "k"]]:
		if m.from == sq_key[0] or m.to == sq_key[0]:
			castling[sq_key[1]] = false
	ep_square = (m.from + m.to) / 2 if m.double else -1
	halfmove = 0 if absi(m.piece) == 1 or undo.captured != 0 else halfmove + 1
	return undo

func _unapply(m: Dictionary, undo: Dictionary) -> void:
	var color: int = sign(m.piece)
	board[m.from] = m.piece
	board[m.to] = 0
	if undo.captured != 0:
		board[undo.captured_sq] = undo.captured
	if m.castle != "":
		var home = 0 if color == 1 else 56
		if m.to == home + 6:
			board[home + 7] = board[home + 5]; board[home + 5] = 0
		else:
			board[home + 0] = board[home + 3]; board[home + 3] = 0
	castling = undo.castling
	ep_square = undo.ep
	halfmove = undo.half

func make_move(m: Dictionary) -> String:
	var san = to_san(m)
	var fen_before = to_fen()
	_apply(m)
	if turn == -1: fullmove += 1
	turn = -turn
	history.append({"move": m, "san": san, "fen_before": fen_before})
	var key = _position_key()
	position_counts[key] = position_counts.get(key, 0) + 1
	return san

func to_san(m: Dictionary) -> String:
	if m.castle != "":
		var base = "O-O" if m.castle in ["K", "k"] else "O-O-O"
		return base + _check_suffix(m)
	var t = absi(m.piece)
	var s = ""
	if t == 1:
		if m.capture != 0 or m.ep:
			s += "abcdefgh"[file_of(m.from)] + "x"
		s += sq_name(m.to)
		if m.promo != 0:
			s += "=" + " NBRQ"[m.promo - 1] if m.promo < 5 else "=Q"
	else:
		s += " NBRQK"[t - 1]
		# disambiguation
		var others = []
		for om in legal_moves(turn):
			if om.to == m.to and om.from != m.from and absi(om.piece) == t:
				others.append(om)
		if others.size() > 0:
			var same_file = false; var same_rank = false
			for om in others:
				if file_of(om.from) == file_of(m.from): same_file = true
				if rank_of(om.from) == rank_of(m.from): same_rank = true
			if not same_file:
				s += "abcdefgh"[file_of(m.from)]
			elif not same_rank:
				s += str(rank_of(m.from) + 1)
			else:
				s += sq_name(m.from)
		if m.capture != 0: s += "x"
		s += sq_name(m.to)
	return s + _check_suffix(m)

func _check_suffix(m: Dictionary) -> String:
	var color: int = sign(m.piece)
	var undo = _apply(m)
	var suffix = ""
	if in_check(-color):
		suffix = "#" if legal_moves(-color).is_empty() else "+"
	_unapply(m, undo)
	return suffix

func game_status() -> Dictionary:
	var moves = legal_moves(turn)
	if moves.is_empty():
		if in_check(turn):
			return {"over": true, "result": "0-1" if turn == 1 else "1-0", "reason": "checkmate"}
		return {"over": true, "result": "1/2-1/2", "reason": "stalemate"}
	if halfmove >= 100:
		return {"over": true, "result": "1/2-1/2", "reason": "fifty-move"}
	if position_counts.get(_position_key(), 0) >= 3:
		return {"over": true, "result": "1/2-1/2", "reason": "threefold"}
	if _insufficient_material():
		return {"over": true, "result": "1/2-1/2", "reason": "insufficient-material"}
	return {"over": false, "result": "*", "reason": ""}

func _insufficient_material() -> bool:
	var minors = []
	for i in 64:
		var t = absi(board[i])
		if t == 1 or t == 4 or t == 5: return false
		if t == 2 or t == 3: minors.append([t, i])
	if minors.size() <= 1: return true
	if minors.size() == 2 and minors[0][0] == 3 and minors[1][0] == 3:
		return (file_of(minors[0][1]) + rank_of(minors[0][1])) % 2 == (file_of(minors[1][1]) + rank_of(minors[1][1])) % 2
	return false

func to_fen() -> String:
	var rows = []
	for r in range(7, -1, -1):
		var row = ""; var empty = 0
		for f in 8:
			var p: int = board[r * 8 + f]
			if p == 0:
				empty += 1
			else:
				if empty > 0: row += str(empty); empty = 0
				var ch: String = " PNBRQK"[absi(p)]
				row += ch if p > 0 else ch.to_lower()
		if empty > 0: row += str(empty)
		rows.append(row)
	var castle = ""
	for k in ["K", "Q", "k", "q"]:
		if castling[k]: castle += k
	if castle == "": castle = "-"
	return "/".join(rows) + (" w " if turn == 1 else " b ") + castle + " " + (sq_name(ep_square) if ep_square >= 0 else "-") + " " + str(halfmove) + " " + str(fullmove)

func evaluate() -> int:
	var score = 0
	for i in 64:
		var p: int = board[i]
		if p == 0: continue
		var t = absi(p)
		var pst: Array = [PST_PAWN, PST_KNIGHT, PST_BISHOP, PST_ROOK, PST_QUEEN, PST_KING][t - 1]
		var idx = i if p > 0 else (7 - rank_of(i)) * 8 + file_of(i)
		score += sign(p) * (VALUES[t] + pst[idx])
	return score

func _ordered(moves: Array) -> Array:
	moves.sort_custom(func(a, b):
		var sa: int = (10 * VALUES.get(absi(a.capture), 0) - VALUES.get(absi(a.piece), 0) / 10) if a.capture != 0 else 0
		var sb: int = (10 * VALUES.get(absi(b.capture), 0) - VALUES.get(absi(b.piece), 0) / 10) if b.capture != 0 else 0
		return sa > sb)
	return moves

func _search(depth: int, alpha: int, beta: int, color: int) -> int:
	if depth == 0:
		return color * evaluate()
	var moves = legal_moves(color)
	if moves.is_empty():
		return -100000 - depth if in_check(color) else 0
	if halfmove >= 100:
		return 0
	var best = -200000
	for m in _ordered(moves):
		var undo = _apply(m)
		var prev_turn = turn; turn = -color
		var score = -_search(depth - 1, -beta, -alpha, -color)
		turn = prev_turn
		_unapply(m, undo)
		best = maxi(best, score)
		alpha = maxi(alpha, score)
		if alpha >= beta: break
	return best

## difficulty: 1 depth1+blunders, 2 depth2, 3 depth3, 4 depth4
func best_move(difficulty: int) -> Dictionary:
	var moves = legal_moves(turn)
	if moves.is_empty(): return {}
	var depth: int = [1, 2, 3, 4][clampi(difficulty, 1, 4) - 1]
	var scored = []
	for m in _ordered(moves):
		var undo = _apply(m)
		var prev_turn = turn; turn = -turn
		var score = -_search(depth - 1, -200000, 200000, -prev_turn)
		turn = prev_turn
		_unapply(m, undo)
		scored.append([score, m])
	scored.sort_custom(func(a, b): return a[0] > b[0])
	if difficulty == 1 and scored.size() > 3:
		return scored[randi() % mini(4, scored.size())][1]
	if difficulty == 2 and scored.size() > 2 and randf() < 0.25:
		return scored[randi() % mini(3, scored.size())][1]
	return scored[0][1]

func perft(depth: int) -> int:
	if depth == 0: return 1
	var nodes = 0
	for m in legal_moves(turn):
		var undo = _apply(m)
		turn = -turn
		nodes += perft(depth - 1)
		turn = -turn
		_unapply(m, undo)
	return nodes
