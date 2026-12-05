#!tuna
(import (test-runner) (test-user) (options) (ask) (buffers) (document) (views) (layout) (processes) (runs)
        (compilation-errors))

(define (home-path path) (string-append (getenv "HOME") "/" path))

(define (abbreviated path) (string-append "~/" path))

(define (write-file! path text)
  (let ([full (home-path path)])
    (when (file-exists? full) (delete-file full))
    (with-output-to-file full (lambda () (display text)))))

(define (build! name lines)
  (let ([b (runs:start name (cons "printf" (cons "%s\\n" lines)) (processes:options [directory "~/proj"])
             compilation-errors:mode)])
    (test-runner:wait-until (lambda () (runs:status b)))
    b))

(define (view-of b) (find (lambda (v) (eq? (views:buffer v) b)) (layout:views)))

(define (line-at view)
  (let* ([doc (buffers:document (views:buffer view))] [p (views:point view)]
         [line (document:line doc p)] [start (document:line-start doc line)])
    (let loop ([e start])
      (if (and (< e (- (document:length doc) 1)) (not (eqv? (document:token doc e) #\newline)))
          (loop (+ e 1))
          (buffers:text-between doc start e)))))

(define (place view)
  (let* ([doc (buffers:document (views:buffer view))] [p (views:point view)] [line (document:line doc p)])
    (list (buffers:name (views:buffer view)) line (- p (document:line-start doc line)))))

;; A visit pauses its command while a job reads the file, so the key's
;; batches can end before the place is reached.
(define (visited expected)
  (test-runner:wait-until (lambda () (equal? (place (layout:selected-view)) expected)))
  (place (layout:selected-view)))

;; The header quotes the command line, which holds the text too.
(define (find-text b text)
  (let* ([doc (buffers:document b)] [k (string-length text)])
    (let loop ([p (- (document:length doc) k)])
      (cond
        [(< p 0) #f]
        [(and (char? (document:token doc p)) (string=? (buffers:text-between doc p (+ p k)) text)) p]
        [else (loop (- p 1))]))))

(define (view-element v)
  (let ([id (number->string (views:id v))])
    (find (lambda (e) (equal? id (test-user:element-attribute e "data-view")))
          (test-user:elements-with (test-user:screen) "data-view"))))

(define (faced v)
  (test-user:settle)
  (map (lambda (e) (list (test-user:element-attribute e "data-face") (test-user:element-text e)))
       (test-user:elements-with (view-element v) "data-face")))

;; A run's end is said too; only the moves are the plugin's.
(define %said '())

(define (%end? text)
  (let ([n (string-length text)])
    (exists (lambda (word) (let ([k (string-length word)]) (and (>= n k) (string=? word (substring text (- n k) n)))))
            '(" finished" " stopped"))))

(define (said) (reverse (remp %end? %said)))

(define (take-said!) (let ([found (said)]) (set! %said '()) found))

;; ask's own writer reports each message as a warning, which would fail
;; the test file.
(options:set! ask:message-writer (lambda (text) (set! %said (cons text %said))))

(options:set! runs:shell '("/bin/sh" "-c"))
