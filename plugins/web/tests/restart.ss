(import (tuna) (test) (test-runner) (processes) (web-test http))

(define home (string-append (getenv "HOME") "/restarted"))

(define (home-file name) (string-append home "/" name))

(define (port-in name)
  (test-runner:wait-until (lambda () (file-exists? (home-file name))))
  (web-test/http:url-port (call-with-input-file (home-file name) read)))

(define (live? e) (and (pair? e) (not (equal? e '(script "location.reload()")))))

(define (live-event? expected e) (live? e))

(define (signal! name) (call-with-output-file (home-file name) (lambda (p) (void))))

(test "a page open across a restart is told to reload by the Tuna that starts again on the same port, and its reload is served as a new client of it"
  (test-runner:make-home! home "restart/page.ss")
  ;; Other test files' Tunas take the free ports from 7337 up, and one may
  ;; take this Tuna's while it restarts, so it is given a port of its own.
  (call-with-output-file (home-file "port") (lambda (p) (write (web-test/http:free-port) p)))
  (let* ([status #f]
         [child (processes:start (car (command-line)) '() (lambda (bytes end) (void)) (lambda (s) (set! status s))
                  (processes:options [directory home] [environment (test-runner:home-environment home)]))]
         [port (port-in "url")])
    (web-test/http:on-port port
      (lambda ()
        (let ([p (web-test/http:page)])
          (check-compare live-event? 'live (web-test/http:connect-and-next! p))
          (signal! "go")
          (check-equal? 'closed (web-test/http:next p 30))
          (check-equal? port (port-in "url-again"))
          (check-equal? '((script "location.reload()") closed)
            (let ([first (web-test/http:connect-and-next! p)]) (list first (web-test/http:next p))))
          (let ([reloaded (web-test/http:page)])
            (check (not (string=? (web-test/http:id p) (web-test/http:id reloaded))))
            (check-compare live-event? 'live (web-test/http:connect-and-next! reloaded))))))
    (signal! "done")
    (test-runner:wait-until (lambda () status))
    (check-equal? 0 status)))
