extends SceneTree
## Automated chess rules tests: perft, castling, en passant, promotion, mate, SAN/FEN, AI.

const ChessEngine = preload("res://chess_engine.gd")
var passed := 0
var failed := 0

func check(name: String, cond: bool) -> void:
	if cond:
		passed += 1
		print("PASS ", name)
	else:
		failed += 1
		print("FAIL ", name)

func play(engine, uci: String) -> bool:
	for m in engine.legal_moves():
		var s := ChessEngine.sq_name(m.from) + ChessEngine.sq_name(m.to)
		if m.promo != 0:
			s += " nbrq"[m.promo - 1] if m.promo < 5 else "q"
		if s == uci:
			engine.make_move(m)
			return true
	return false

func _init() -> void:
	var e := ChessEngine.new()
	check("perft1=20", e.perft(1) == 20)
	check("perft2=400", e.perft(2) == 400)
	check("perft3=8902", e.perft(3) == 8902)
	check("start FEN", e.to_fen() == "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")
	# Fool's mate
	var f := ChessEngine.new()
	for u in ["f2f3", "e7e5", "g2g4", "d8h4"]:
		check("fools " + u, play(f, u))
	var st := f.game_status()
	check("fools mate black wins", st.over and st.result == "0-1" and st.reason == "checkmate")
	check("fools SAN Qh4#", f.history[-1].san == "Qh4#")
	# Castling both sides
	var c := ChessEngine.new()
	for u in ["e2e4", "e7e5", "g1f3", "b8c6", "f1c4", "f8c5", "e1g1", "g8f6", "d2d3", "e8g8"]:
		check("castle line " + u, play(c, u))
	check("white king g1", c.board[6] == 6 and c.board[5] == 4)
	check("black king g8", c.board[62] == -6 and c.board[61] == -4)
	check("castle SAN", c.history[6].san == "O-O")
	# En passant
	var ep := ChessEngine.new()
	for u in ["e2e4", "a7a6", "e4e5", "d7d5", "e5d6"]:
		check("ep line " + u, play(ep, u))
	check("ep captured pawn gone", ep.board[35] == 0 and ep.board[43] == 1)
	# Promotion + SAN
	var pr := ChessEngine.new()
	for u in ["a2a4", "b7b5", "a4b5", "a7a6", "b5a6", "c7c6", "a6a7", "d7d6", "a7b8q"]:
		check("promo line " + u, play(pr, u))
	check("promoted queen", pr.board[57] == 5)
	check("promo SAN", pr.history[-1].san.begins_with("axb8=Q"))
	# Illegal move rejected
	var il := ChessEngine.new()
	check("illegal e2e5 rejected", not play(il, "e2e5"))
	check("illegal king capture path", not play(il, "e1e2"))
	# AI finds mate in 1 (Qh4# pattern position via fools setup)
	var ai := ChessEngine.new()
	for u in ["f2f3", "e7e5", "g2g4"]:
		play(ai, u)
	var bm := ai.best_move(3)
	check("AI mates in 1", ChessEngine.sq_name(bm.from) + ChessEngine.sq_name(bm.to) == "d8h4")
	# AI wins free queen
	var aq := ChessEngine.new()
	for u in ["e2e4", "d7d5", "e4d5", "d8d5", "b1c3"]:
		play(aq, u)
	var bm2 := aq.best_move(3)
	check("AI saves queen", ChessEngine.sq_name(bm2.from) == "d5")
	# Stalemate detection via known line is long; test insufficient material
	var im := ChessEngine.new()
	im.board.fill(0)
	im.board[4] = 6
	im.board[60] = -6
	im.turn = 1
	check("K vs K draw", im.game_status().reason == "insufficient-material")
	print("RESULT passed=", passed, " failed=", failed)
	quit(1 if failed > 0 else 0)
