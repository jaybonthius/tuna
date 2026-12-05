(import (tuna) (test) (test-user) (test-runner) (options) (commands) (files) (buffers) (document) (views) (layout) (ui) (git) (git-mode) (git-status)
        (git-diff) (git-stash) (git-patches) (transient-test) (git-status-test) (git-test repositories))

(git-test/repositories:rewriting! "repo")

(define repo (git:find-repository (git-status-test:path "repo")))

(define root (git:repository-root repo))

(define (git! . arguments) (apply git-test/repositories:git! "repo" arguments))

(define (out . arguments) (apply git-status-test:git-out "repo" arguments))

(define (line . arguments) (let ([s (apply out arguments)]) (substring s 0 (- (string-length s) 1))))

(define (asked) (git-status-test:take-asked!))

(define (last-command) (git:command-arguments (car (reverse (git:commands repo)))))

(define (exists? name) (file-exists? (string-append root name)))

(define %files '())

(define %file-questions '())

(define (answer-file! . answers) (set! %files (append %files answers)))

(define (take-file-questions!) (let ([q (reverse %file-questions)]) (set! %file-questions '()) q))

(options:set! ask:file-name-reader
  (case-lambda
    [(question) (ask:file-name question "" #f)]
    [(question folder) (ask:file-name question folder #f)]
    [(question folder initial)
     (set! %file-questions (cons (list question folder initial) %file-questions))
     (let ([a (car %files)]) (set! %files (cdr %files)) a)]))

(define %choices '())

(define (choose! . keys) (set! %choices (append %choices keys)))

(define %chosen '())

(define (take-chosen!) (let ([q (reverse %chosen)]) (set! %chosen '()) q))

(options:set! ask:choice-reader
  (lambda (question choices)
    (set! %chosen (cons question %chosen))
    (let ([key (car %choices)]) (set! %choices (cdr %choices)) (cdr (assoc key choices)))))

(define (refresh!)
  (git-mode:refresh-repository repo)
  (git-status-test:settle!))

(define (status-line? text) (and (member text (git-status-test:status)) #t))

(git-status:show repo)

(git-status-test:settle!)

(test "w shows the menu that applies mailed patches, starting with --3way; its signing entries are at levels 5 and 6"
  (git-status-test:press! "w")
  (check-equal? '("Apply patches"
                  ("Arguments" ("- 3" "Fall back on 3way merge" "*--3way") ("- p" "Remove leading slashes from paths" "-p")
                   ("- c" "Remove text before scissors line" "--scissors") ("- k" "Inhibit removal of email cruft" "--keep")
                   ("- b" "Limit removal of email cruft" "--keep-non-patch") ("- d" "Use author date as committer date" "--committer-date-is-author-date")
                   ("- t" "Use current time as author date" "--ignore-date"))
                  ("Apply" ("m" "maildir") ("w" "patches") ("a" "plain patch")))
                (transient-test:menu))
  (git-status-test:press! "C-g"))

(test "w at level 6 shows the gpg signing and sign-off arguments"
  (choose! "6")
  (git-status-test:press! "w C-x l")
  (check-equal? '(("- S" "Sign using gpg" "--gpg-sign=") ("+ s" "Add Signed-off-by trailer" "--signoff"))
                (list-tail (cdr (cadr (transient-test:menu))) 7))
  (choose! "4")
  (git-status-test:press! "C-x l")
  (take-chosen!)
  (git-status-test:press! "C-g"))

(test "w w applies the patch file at point with git am, asking Apply patch (FILE): with the file filled in; the commit is made"
  (git! "format-patch" "-q" "-o" "../mail" "main~5..clean")
  (git-test/repositories:run! "" "cp" "mail/0001-Clean.patch" "repo/clean.patch")
  (refresh!)
  (git-status-test:go-to-in! "clean.patch" '(untracked . #f))
  (answer-file! (string-append root "clean.patch"))
  (git-status-test:press! "w w")
  (check-equal? (list (list "Apply patch (clean.patch): " root "clean.patch")) (take-file-questions!))
  (check-equal? (list "am" "--3way" "--" (string-append root "clean.patch")) (last-command))
  (check-equal? "Clean\n" (out "log" "-1" "--format=%s"))
  (git! "reset" "-q" "--hard" "main@{1}")
  (delete-file (string-append root "clean.patch"))
  (refresh!))

(test "w w with the region over file rows applies those patches, asking nothing"
  (let ([before (line "rev-parse" "HEAD")])
    (git! "checkout" "-q" "-b" "side")
    (git-test/repositories:write-file! "repo/s.txt" "s\n")
    (git! "add" "s.txt")
    (git! "commit" "-qm" "Side")
    (git! "checkout" "-q" "main")
    (git! "format-patch" "-q" "-1" "-o" "../side-mail" "side")
    (git-test/repositories:run! "" "cp" "mail/0001-Clean.patch" "repo/y-clean.patch")
    (git-test/repositories:run! "" "cp" "side-mail/0001-Side.patch" "repo/z-side.patch")
    (refresh!)
    (git-status-test:go-to-in! "y-clean.patch" '(untracked . #f))
    (views:set-mark! (git-status-test:view) (views:point (git-status-test:view)))
    (git-status-test:go-to-in! "z-side.patch" '(untracked . #f))
    (git-status-test:press! "w w")
    (views:set-mark! (git-status-test:view) #f)
    (check-equal? '() (take-file-questions!))
    (check-equal? (list "am" "--3way" "--" (string-append root "y-clean.patch") (string-append root "z-side.patch")) (last-command))
    (check-equal? "Side\nClean\n" (out "log" "-2" "--format=%s"))
    (git! "reset" "-q" "--hard" before)
    (git! "branch" "-q" "-D" "side")
    (delete-file (string-append root "y-clean.patch"))
    (delete-file (string-append root "z-side.patch"))
    (refresh!)))

(test "w m applies an mbox with git am"
  (answer-file! (git-status-test:path "mail/0001-Clean.patch"))
  (git-status-test:press! "w m")
  (check-equal? (list (list "Apply mbox or Maildir: " root #f)) (take-file-questions!))
  (check-equal? (list "am" "--3way" (git-status-test:path "mail/0001-Clean.patch")) (last-command))
  (check-equal? "Clean\n" (out "log" "-1" "--format=%s"))
  (git! "reset" "-q" "--hard" "main@{1}")
  (refresh!))

(test "with no git am stopped, continue, skip and abort raise Not applying any patches"
  (for-each
    (lambda (command)
      (check-equal? (list (list (car command) "Not applying any patches"))
                    (git-status-test:reports-during
                      (lambda () (views:call-with-view (git-status-test:view) (lambda () (commands:run (cdr command)))) (git-status-test:settle!)))))
    (list (cons 'git-patches:am-continue git-patches:am-continue) (cons 'git-patches:am-skip git-patches:am-skip)
          (cons 'git-patches:am-abort git-patches:am-abort))))

(test "while git am is stopped, w offers continue, skip and abort only; continue refuses with unstaged changes; abort asks nothing"
  (git! "format-patch" "-q" "-o" "../conflicting" "main~5..other")
  (git-status-test:take-said!)
  (take-file-questions!)
  (answer-file! (git-status-test:path "conflicting/0001-Other.patch"))
  (git-status-test:press! "w m")
  (check (git-status-test:contains? (car (git-status-test:take-said!)) "Git error"))
  (check-equal? 'am (git:sequence-kind (git:sequence-state repo)))
  (git-status-test:press! "w")
  (check-equal? '("Apply patches" ("Actions" ("w" "Continue") ("s" "Skip") ("a" "Abort"))) (transient-test:menu))
  (git-status-test:press! "C-g")
  (git-test/repositories:write-file! "repo/x.txt" "changed\n")
  (check-equal? '((git-patches:am-continue "Cannot continue due to unstaged changes")) (git-status-test:press-reporting! "w w"))
  (git! "checkout" "--" "x.txt")
  (git-status-test:press! "w a")
  (check-equal? '("am" "--abort") (last-command))
  (check-equal? '(#f ()) (list (git:sequence-state repo) (asked))))

(test "while git am is stopped, the w menu learns it from the git folder, without reading the patches git am has left"
  (let* ([reads 0] [count (lambda (next . arguments) (set! reads (+ reads 1)) (apply next arguments))])
    (answer-file! (git-status-test:path "conflicting/0001-Other.patch"))
    (git-status-test:press! "w m")
    (git-status-test:take-said!)
    (advice-add! git:sequence-state count)
    (git-status-test:press! "w")
    (advice-remove! git:sequence-state count)
    (check-equal? '("Apply patches" ("Actions" ("w" "Continue") ("s" "Skip") ("a" "Abort"))) (transient-test:menu))
    (check-equal? 0 reads)
    (git-status-test:press! "a")))

(test "w w continues a stopped git am once its conflict is resolved and staged"
  (answer-file! (git-status-test:path "conflicting/0001-Other.patch"))
  (git-status-test:press! "w m")
  (git-status-test:take-said!)
  (git-test/repositories:write-file! "repo/f.txt" "a\nB1\nc\n")
  (git-test/repositories:write-file! "repo/g.txt" "1\ntwo-other\n3\n4\nfive-other\n6\n")
  (git! "add" "f.txt" "g.txt")
  (refresh!)
  (git-status-test:press! "w w")
  (check-equal? '("am" "--continue") (last-command))
  (check-equal? '(#f "Other\n") (list (git:sequence-state repo) (out "log" "-1" "--format=%s")))
  (git! "reset" "-q" "--hard" "main@{1}")
  (refresh!))

(test "w s skips the patch git am stopped at"
  (answer-file! (git-status-test:path "conflicting/0001-Other.patch"))
  (git-status-test:press! "w m")
  (git-status-test:take-said!)
  (git-status-test:press! "w s")
  (check-equal? '("am" "--skip") (last-command))
  (check-equal? #f (git:sequence-state repo)))
