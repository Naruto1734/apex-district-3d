extends Node
## Player codes and the developer code.
##
## Player codes give cash and can be claimed once. The developer code is exact
## and separate: it unlocks the Developer panel in Options.

const DEVELOPER_CODE := "B@@@2908200920090829@@@@"

const PLAYER_CODES := {
	"APEX2026": {"cash": 2500, "text": "+$2,500"},
	"DRIFTKING": {"cash": 5000, "text": "+$5,000"},
	"GOLDENRUN": {"cash": 1000, "text": "+$1,000"},
	"TUNER10": {"cash": 10000, "text": "+$10,000"},
}


## Try to use a player code. Returns {ok, message}.
func redeem(raw_code: String) -> Dictionary:
	var code := raw_code.strip_edges().to_upper()
	if code == "":
		return {"ok": false, "message": "Type a code first."}
	if not PLAYER_CODES.has(code):
		return {"ok": false, "message": "That code is not valid."}
	if Settings.claimed_codes.has(code):
		return {"ok": false, "message": "You already used this code."}
	Settings.claim_code(code)
	var entry: Dictionary = PLAYER_CODES[code]
	GameState.add_cash(int(entry.cash))
	return {"ok": true, "message": "Code accepted.  %s" % String(entry.text)}


## Check the developer code. It is case sensitive and must match exactly.
func is_developer_code(raw_code: String) -> bool:
	return raw_code.strip_edges() == DEVELOPER_CODE
