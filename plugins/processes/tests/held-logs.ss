(import (tuna) (test) (test-runner) (options) (ask) (commands) (buffers) (timers) (processes)
        (processes-test holding) (processes-test fake-holder) (only (plugins files) runtime-folder string-prefix?))

;; The shell that waits for the Tuna says how it ended: dash "Killed",
;; macOS's sh "Killed: 9" with the command.
(define (said-killed? errors)
  (let ([n (string-length errors)])
    (let loop ([i 0])
      (and (<= (+ i 6) n) (or (string=? "Killed" (substring errors i (+ i 6))) (loop (+ i 1)))))))

(define (passes file home)
  (let-values ([(status errors) (test-runner:run-file file home)])
    (check-equal? 0 status)
    (check-equal? "" errors)))

(define (new-home name)
  (let ([home (string-append (getenv "HOME") "/" name)])
    (test-runner:make-home! home "held/init.ss")
    home))

(define (in-home home file) (string-append home "/" file))

(define asked '())

(options:set! ask:yes-or-no-reader (lambda (question) (set! asked (cons question asked)) #t))

(test "past processes:log-size with no Tuna attached, wait mode waits and loses nothing, drop mode loses the oldest and never waits"
  (let ([home (string-append (getenv "HOME") "/flooded")])
    (test-runner:make-home! home "held/flood-init.ss")
    (passes "held/flood.ss" home)
    (passes "held/flooded.ss" home)))

(test "a held program's output past 16 MiB reaches Tuna in pieces, so a log-size above 8 MiB loses nothing"
  (let ([home (string-append (getenv "HOME") "/big")])
    (test-runner:make-home! home "held/big-init.ss")
    (passes "held/big.ss" home)
    (timers:sleep 3)
    (passes "held/bigged.ss" home)))

(test "a program no loaded plugin started, and a holder of another version, keep running and are reported at the next start; stop-unclaimed ends them"
  (test-runner:make-home! (getenv "HOME") "held/report-init.ss")
  (passes "held/unclaimed.ss" (getenv "HOME"))
  (let* ([kept (processes-test/holding:kept (in-home (getenv "HOME") "unclaimed-program"))]
         [socket (processes-test/holding:socket-of (car kept))]
         [pids (list (cadr kept) (processes-test/holding:parent (cadr kept)))]
         [fake (processes-test/fake-holder:start (string-append (path-parent socket) "/0123456789abcdef"))])
    (let-values ([(status errors) (test-runner:run-file "held/reporting.ss" (getenv "HOME"))])
      (check-equal? 0 status)
      (check (processes-test/holding:contains? errors "held programs no loaded plugin started keep running: "))
      (check (processes-test/holding:contains? errors "sleep 600"))
      (check (processes-test/holding:contains? errors "fake-holder (of another Tuna version)"))
      (check (processes-test/holding:contains? errors "; processes:stop-unclaimed ends them")))
    (commands:run processes:stop-unclaimed)
    (check (processes-test/holding:ended-within? pids 3))
    (test-runner:wait-until (lambda () (processes-test/fake-holder:stopped? fake)))))

(test "stop-held asks once, naming the held programs, then ends them, attached or not"
  (passes "held/starting.ss" (getenv "HOME"))
  (let* ([started (processes-test/holding:kept (in-home (getenv "HOME") "started-program"))]
         [p (processes-test/holding:start (processes-test/holding:make-recorder) '("sleep" "601") 'wait)])
    (test-runner:wait-until (lambda () (processes:pid p)))
    (let ([pids (list (processes:pid p) (processes-test/holding:parent (processes:pid p)) (cadr started) (caddr started))])
      (set! asked '())
      (commands:run processes:stop-held)
      (check-equal? '("End 2 held programs: sleep 601, sleep 600? ") asked)
      (check (processes-test/holding:ended-within? pids 3)))))

(test "the holders of a data folder that is deleted end within 10 s"
  (let ([home (new-home "deleted")])
    (passes "held/deleted.ss" home)
    (let ([pids (processes-test/holding:kept (in-home home "deleted-program"))])
      (check (for-all processes-test/holding:running? pids))
      (processes-test/holding:remove-tree! (string-append home "/.local/share/tuna"))
      (check (processes-test/holding:ended-within? pids 12)))))
