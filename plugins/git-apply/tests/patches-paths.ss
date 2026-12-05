(import (tuna) (test) (test-runner) (git-test repositories) (git-apply-test patches))

(test "paths git quotes and paths holding spaces"
  (check-equal? '(trials 28 failures ()) (git-apply-test/patches:run-edges! '(quoted-tab quoted-quote-and-backslash)))
  (check-equal? '(trials 70 failures ())
    (git-apply-test/patches:run-edges! '(space-file space-folder-staged space-and-quote space-new-file space-deleted-file))))

;; APFS, macOS's file system, takes only UTF-8 names.
(if (git-test/repositories:any-bytes-names?)
    (test "a path that is not UTF-8"
      (check-equal? '(trials 14 failures ()) (git-apply-test/patches:run-edges! '(latin1-path))))
    (test-runner:skip-test "a path that is not UTF-8" "this file system takes only UTF-8 names"))
