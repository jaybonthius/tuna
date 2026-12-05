(import (tuna) (test) (git-apply-test patches))

(test "every selection in CRLF files and among blank lines, with diff.suppressBlankEmpty set, leaves what a line model gives"
  (check-equal? '(trials 52 failures ()) (git-apply-test/patches:run-edges! '(crlf crlf-staged blank-lines))))
