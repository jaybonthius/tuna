(import (tuna) (test) (git-apply-test patches))

(test "near repeated lines a patch keeps git's start on the side it applies to, so the hunk's own place is patched: unstaged"
  (check-equal? '(trials 118 failures ()) (git-apply-test/patches:run-edges! '(repeated-lines))))
