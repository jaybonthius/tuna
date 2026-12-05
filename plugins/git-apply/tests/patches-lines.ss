(import (tuna) (test) (git-apply-test patches))

(test "every selection at a missing final newline leaves what a line model gives"
  (check-equal? '(trials 96 failures ())
    (git-apply-test/patches:run-edges! '(no-newline-append no-newline-change-last no-newline-added no-newline-removed no-newline-staged))))
