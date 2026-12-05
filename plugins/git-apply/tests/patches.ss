(import (tuna) (test) (git-apply-test patches))

(test "bytes that are not UTF-8 stay as they were, and a user's apply.whitespace neither fixes nor refuses the selection"
  (check-equal? '(trials 52 failures ()) (git-apply-test/patches:run-edges! '(latin1 latin1-staged whitespace-fix))))

(test "neither a user's diff prefixes nor a textconv driver changes the patch, and apply.whitespace error refuses nothing"
  (check-equal? '(trials 42 failures ()) (git-apply-test/patches:run-edges! '(whitespace-error other-prefixes textconv))))
