(import (tuna) (test) (git-apply-test patches))

(test "random selections of lines and hunks, staged, unstaged and discarded over rounds of random edits to CRLF files, files without a final newline, renames, new and deleted files, leave what a line model gives: seed 909"
  (let ([r (git-apply-test/patches:run-random! "random" 909 2 40)])
    (check-equal? '(#t ()) (list (> (cadr r) 60) (cadddr r)))))
