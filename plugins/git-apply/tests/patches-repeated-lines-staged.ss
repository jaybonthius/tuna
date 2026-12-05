(import (tuna) (test) (diff) (git) (git-apply-test patches))

(test "near repeated lines a patch keeps git's start on the side it applies to, so the hunk's own place is patched: staged"
  (check-equal? '(trials 118 failures ()) (git-apply-test/patches:run-edges! '(repeated-lines-staged)))
  (let-values ([(d setup repo) (git-apply-test/patches:fresh-edge 'repeated-lines-staged)])
    (let ([f (car (git:diff repo '("--cached")))])
      (check-equal? '("@@ -1,4 +1,14 @@" "@@ -19,7 +29,6 @@ x") (map (lambda (h) (utf8->string (diff:hunk-heading h))) (diff:file-hunks f)))
      (check-equal? "diff --git a/r.txt b/r.txt\n--- a/r.txt\n+++ b/r.txt\n@@ -29,7 +29,6 @@ x\n x\n x\n x\n-DEL\n x\n x\n x\n"
                    (utf8->string (diff:reverse-hunks-patch f (list (cadr (diff:file-hunks f)))))))))
