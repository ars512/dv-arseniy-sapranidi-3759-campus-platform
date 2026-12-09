"""CI gate: fail if a weak password passes the variant policy (min 14, symbol required)."""

import sys

from app.security import check_password

MIN_LENGTH = 14
WEAK = ["password", "Short1!", "Abcdefghij12345", "alllowercase!!!!!!", "ALLUPPERCASE123!!!"]
STRONG = ["Alumni-Mentors#2026", "Xk9!vQ2mPz7&Lw4t"]

failed = False
for pw in WEAK:
    if check_password(pw, MIN_LENGTH, True)["ok"]:
        print(f"FAIL: weak password accepted: {pw!r}")
        failed = True
for pw in STRONG:
    if not check_password(pw, MIN_LENGTH, True)["ok"]:
        print(f"FAIL: strong password rejected: {pw!r}")
        failed = True

if failed:
    sys.exit(1)
print("password policy OK: all weak examples rejected, all strong examples accepted")
