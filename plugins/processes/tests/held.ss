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

(test "a held program outlives its Tuna's exit; the next Tuna of the data folder reattaches it, and what it wrote meanwhile arrives once, in order"
  (let ([home (new-home "exited")])
    (passes "held/first.ss" home)
    (let ([pid (caddr (processes-test/holding:kept (in-home home "held-program")))])
      (check (processes-test/holding:running? pid)))
    (passes "held/second.ss" home)))

;; A holder's socket is HELD/KEY/ID.new, KEY and ID 16 hexadecimal digits
;; each; macOS's limit, 103 bytes, is Linux's less 4.
(test "without XDG_RUNTIME_DIR or TUNA_TMPDIR, the longest socket path of a held program fits macOS's limit"
  (let ([runtime (getenv "XDG_RUNTIME_DIR")] [tmpdir (getenv "TUNA_TMPDIR")])
    (putenv "XDG_RUNTIME_DIR" "")
    (putenv "TUNA_TMPDIR" "")
    (let ([folder (runtime-folder)])
      (putenv "XDG_RUNTIME_DIR" (or runtime ""))
      (putenv "TUNA_TMPDIR" (or tmpdir ""))
      (check (string-prefix? "/tmp/tuna-" folder))
      (check (<= (string-length (string-append folder "/held/" (make-string 16 #\k) "/" (make-string 16 #\i) ".new"))
                 103)))))

;; macOS has no setsid program; one that fails stands in for it here.
(test "a held program needs no setsid program to outlive its Tuna"
  (let ([home (new-home "no-setsid")] [path (getenv "PATH")] [bin (string-append (getenv "HOME") "/failing-setsid")])
    (mkdir bin)
    (call-with-output-file (string-append bin "/setsid") (lambda (p) (put-string p "#!/bin/sh\nexit 1\n")))
    (chmod (string-append bin "/setsid") #o755)
    (putenv "PATH" (string-append bin ":" path))
    (let-values ([(status errors) (test-runner:run-file "held/first.ss" home)])
      (putenv "PATH" path)
      (check-equal? '(0 "") (list status errors)))
    (passes "held/second.ss" home)))

(test "a held program outlives a SIGKILL of its Tuna, and the next Tuna reattaches it as after an exit"
  (let ([home (new-home "killed")])
    (let-values ([(status errors) (test-runner:run-file "held/killed.ss" home)])
      (check-equal? 137 status)
      (check (said-killed? errors)))
    (passes "held/second.ss" home)))

(test "with processes:hold? off, a held start runs the program in Tuna, unheld"
  (options:set! processes:hold? #f)
  (let ([p (processes-test/holding:start (processes-test/holding:make-recorder) '("sleep" "600") 'wait)])
    (options:set! processes:hold? #t)
    (check-equal? #f (processes:held? p))
    (check-equal? #t (processes:query-on-exit? p))
    (processes:stop! p)))

(test "a held program is its holder's child, not Tuna's, and asks nothing at a quit"
  (let* ([r (processes-test/holding:make-recorder)]
         [p (processes-test/holding:start r '("sh" "-c" "echo $PPID; sleep 600") 'wait)])
    (processes-test/holding:wait-until-output r)
    (check (processes:held? p))
    (check-equal? #f (processes:query-on-exit? p))
    (let ([holder (processes-test/holding:parent (processes:pid p))])
      (check (not (= holder ((foreign-procedure "getpid" () int)))))
      (check-equal? (number->string holder)
                    (let ([t (processes-test/holding:text r)]) (substring t 0 (- (string-length t) 1)))))
    (processes:stop! p)
    (check-equal? -1 (processes-test/holding:wait-for-exit r))))

(test "a second Tuna of the data folder finds a program attached to the first and starts no duplicate"
  (let ([p (processes-test/holding:start (processes-test/holding:make-recorder) '("sleep" "600") 'wait)])
    (test-runner:wait-until (lambda () (processes:pid p)))
    (processes-test/holding:keep! (in-home (getenv "HOME") "attached-program") (list (processes:id p) (processes:pid p)))
    (passes "held/other.ss" (getenv "HOME"))
    (check-equal? #f (processes:status p))
    (processes:stop! p)))

(test "a holder that dies ends its program, which ends with status -1; its socket is deleted when next found"
  (let* ([r (processes-test/holding:make-recorder)]
         [p (processes-test/holding:start r '("sleep" "600") 'wait)])
    (test-runner:wait-until (lambda () (processes:pid p)))
    (let* ([pid (processes:pid p)] [holder (processes-test/holding:parent pid)]
           [socket (processes-test/holding:socket-of (processes:id p))])
      (processes-test/holding:kill! holder 9)
      (check-equal? -1 (processes-test/holding:wait-for-exit r))
      (check (processes-test/holding:ended-within? (list pid holder) 3))
      (check (file-exists? socket))
      (check-equal? '() (processes-test/holding:held))
      (check (not (file-exists? socket))))))

(test "killing a held program's buffer ends the program and its holder"
  (let* ([p (processes-test/holding:start (processes-test/holding:make-recorder) '("sleep" "600") 'wait)]
         [b (buffers:make "*held*" "")])
    (test-runner:wait-until (lambda () (processes:pid p)))
    (processes:set-buffer! p b)
    (let* ([pid (processes:pid p)] [holder (processes-test/holding:parent pid)])
      (buffers:kill! b)
      (check (processes-test/holding:ended-within? (list pid holder) 3)))))

(test "input past 16 MiB in one send reaches a held program whole"
  (let* ([r (processes-test/holding:make-recorder)]
         [p (processes-test/holding:start r '("sh" "-c" "head -c 17000000 | wc -c | tr -d ' '") 'wait)])
    (processes:send! p (make-bytevector 17000000 65))
    (check-equal? 0 (processes-test/holding:wait-for-exit r))
    (check-equal? "17000000\n" (processes-test/holding:text r))))

(test "without XDG_RUNTIME_DIR, every folder on the way to the sockets must be the user's alone, since others may write the one they are in"
  ;; A folder of the test's own in /tmp: one in the test's home would put
  ;; the sockets past macOS's limit on their path.
  (let* ([home (string-append (getenv "HOME") "/unsafe")]
         [uid (let-values ([(status out err) (processes:run "id" '("-u"))])
                (let ([s (utf8->string out)]) (substring s 0 (- (string-length s) 1))))]
         [base (let-values ([(status out err) (processes:run "mktemp" '("-d" "/tmp/tuna-unsafe-XXXXXX"))])
                 (let ([s (utf8->string out)]) (substring s 0 (- (string-length s) 1))))]
         [shared (string-append base "/tuna-" uid)])
    (test-runner:make-home! home)
    (mkdir shared #o755)
    (chmod shared #o755)
    (let-values ([(status out err)
                  (processes:run (car (command-line))
                    (list (string-append "--test-file=" (test-runner:plugins-folder) "/processes/tests/held/unsafe.ss"))
                    #f
                    (processes:options [directory home] [separate-stderr #t]
                      [environment (cons* '("XDG_RUNTIME_DIR" . #f) (cons "TUNA_TMPDIR" base)
                                          (test-runner:home-environment home))]))])
      (processes:run "rm" (list "-rf" base))
      (check-equal? 0 status)
      (check-equal? (string-append "! processes: " shared " is not the user's alone; held programs run unheld, and end with Tuna\n")
                    (utf8->string err)))))
