(import (tuna) (test) (test-runner) (test-user) (buffers) (document) (views) (layout) (layout-split) (files) (processes) (runs) (next-error)
        (compilation-errors) (compilation-errors-test))

(define T compilation-errors-test:take-said!)

(mkdir (compilation-errors-test:home-path "proj"))
(compilation-errors-test:write-file! "proj/a.c" "int a;\nint b = c;\nint d;\n")
(compilation-errors-test:write-file! "proj/b.c" "1\n2\n3\nfour\n")

(define a (files:visit "~/proj/a.c"))

(layout:switch-to-buffer a)

(define av (layout:selected-view))

(define build (compilation-errors-test:build! "*errors*" '("start" "a.c:2:9: error: one" "b.c:4:1: error: two" "end")))

(define place compilation-errors-test:place)

(define visited compilation-errors-test:visited)

(test "a build in compilation-errors:mode is the list M-g n moves in once it starts"
  (check-equal? build (next-error:last-buffer)))

(test "M-g n in a file buffer visits the first error in the selected view, shows the build with its point on the error, and says so"
  (test-user:press! "M-g n")
  (check-equal? '("a.c" 2 8) (visited '("a.c" 2 8)))
  (check (eq? av (layout:selected-view)))
  (let ([bv (compilation-errors-test:view-of build)])
    (check (and bv #t))
    (check-equal? "a.c:2:9: error: one" (compilation-errors-test:line-at bv)))
  (check-equal? '("Next locus from *errors*") (T)))

(test "M-g n again visits the next; past the last says Past last error; M-g p goes back"
  (test-user:press! "M-g n")
  (check-equal? '("b.c" 4 0) (visited '("b.c" 4 0)))
  (check-equal? '((compilation-errors:next-error-function "Past last error"))
                (test-runner:shown-reports-during (lambda () (test-user:press! "M-g n"))))
  (test-user:press! "M-g p")
  (check-equal? '("a.c" 2 8) (visited '("a.c" 2 8)))
  (T))

;; The previous test ends on a.c's error, so the move to b.c is waited for
;; first: a wait for a.c alone would end before either key had acted.
(test "C-u M-g n starts again at the first error, saying First"
  (test-user:press! "M-g n")
  (check-equal? '("b.c" 4 0) (visited '("b.c" 4 0)))
  (test-user:press! "C-u M-g n")
  (check-equal? '("a.c" 2 8) (visited '("a.c" 2 8)))
  (test-runner:wait-for-value '("Next locus from *errors*" "First locus from *errors*") compilation-errors-test:said)
  (T))

(test "M-g n counts from the build's current error, not from the point of its view: point moved to the end changes nothing"
  (let ([bv (compilation-errors-test:view-of build)])
    (views:set-point! bv (- (document:length (buffers:document build)) 1))
    (layout:select! av)
    (test-user:press! "M-g n")
    (check-equal? '("b.c" 4 0) (visited '("b.c" 4 0)))
    (check-equal? "b.c:4:1: error: two" (compilation-errors-test:line-at bv))
    (T)))

(test "a new run in the build's buffer starts again from its first error, wherever its view's point is"
  (runs:run-again build)
  (test-runner:wait-until (lambda () (runs:status build)))
  (let ([bv (compilation-errors-test:view-of build)])
    (views:set-point! bv (- (document:length (buffers:document build)) 1))
    (layout:select! av)
    (test-user:press! "M-g n")
    (check-equal? '("a.c" 2 8) (visited '("a.c" 2 8)))
    (T)))

(test "while the build runs, past the last error says No more errors yet"
  (let ([b (runs:start "*slow*" "printf 'a.c:1:1: error: x\\n'; sleep 30" (processes:options [directory "~/proj"])
             compilation-errors:mode)])
    (test-runner:wait-until (lambda () (compilation-errors-test:find-text b "\na.c:1:1: error")))
    (layout:select! av)
    (test-user:press! "M-g n")
    (check-equal? '((compilation-errors:next-error-function "No more errors yet"))
                  (test-runner:shown-reports-during (lambda () (test-user:press! "M-g n"))))
    (runs:stop b)
    (T)))
