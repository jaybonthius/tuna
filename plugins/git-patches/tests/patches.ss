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

(test "W shows the patch menu: create, apply mailed patches, apply a plain patch, save a diff, request a pull"
  (git-status-test:press! "W")
  (check-equal? '("Patch" ("Actions" ("c" "Create patches") ("w" "Apply patches") ("a" "Apply plain patch") ("s" "Save diff as patch")
                           ("r" "Request pull")))
                (transient-test:menu))
  (git-status-test:press! "C-g"))

(test "W c shows the format-patch menu: its mail arguments at level 6 and the interdiff, description and notes at level 5 are not drawn at the default level"
  (git-status-test:press! "W c")
  (check-equal? '("Create patches"
                  ("Patch arguments" ("C-m b" "Insert base commit" "--base=") ("C-m v" "Reroll count" "--reroll-count=")
                   ("C-m d r" "Insert range-diff" "--range-diff=") ("C-m p" "Subject Prefix" "--subject-prefix=")
                   ("C-m r" "RFC subject prefix" "--rfc") ("C-m l" "Add cover letter" "--cover-letter")
                   ("C-m o" "Output directory" "--output-directory="))
                  ("Diff arguments" ("- U" "Context lines" "-U") ("- M" "Detect renames" "--find-renames") ("- C" "Detect copies" "--find-copies")
                   ("- A" "Diff algorithm" "--diff-algorithm=") ("- -" "Limit to files" "-- "))
                  ("Actions" ("c" "Create patches")))
                (transient-test:menu))
  (git-status-test:press! "C-g"))

(test "W c at level 7 shows the mail arguments, the interdiff, the cover's description, the notes and the whitespace switches"
  (choose! "7")
  (git-status-test:press! "W c C-x l")
  (check-equal? '("Create patches"
                  ("Mail arguments" ("C-m C-r" "In reply to" "--in-reply-to=") ("C-m s" "Thread style" "--thread=") ("C-m C-f" "From" "--from=")
                   ("C-m C-t" "To" "--to=") ("C-m C-c" "CC" "--cc="))
                  ("Patch arguments" ("C-m b" "Insert base commit" "--base=") ("C-m v" "Reroll count" "--reroll-count=")
                   ("C-m d i" "Insert interdiff" "--interdiff=") ("C-m d r" "Insert range-diff" "--range-diff=")
                   ("C-m p" "Subject Prefix" "--subject-prefix=") ("C-m r" "RFC subject prefix" "--rfc") ("C-m l" "Add cover letter" "--cover-letter")
                   ("C-m D" "Use branch description" "--cover-from-description=") ("C-m n" "Insert commentary from notes" "--notes=")
                   ("C-m o" "Output directory" "--output-directory="))
                  ("Diff arguments" ("- U" "Context lines" "-U") ("- M" "Detect renames" "--find-renames") ("- C" "Detect copies" "--find-copies")
                   ("- A" "Diff algorithm" "--diff-algorithm=") ("- -" "Limit to files" "-- ") ("- b" "Ignore whitespace changes" "--ignore-space-change")
                   ("- w" "Ignore all whitespace" "--ignore-all-space"))
                  ("Actions" ("c" "Create patches")))
                (transient-test:menu))
  (choose! "4")
  (git-status-test:press! "C-x l")
  (take-chosen!)
  (git-status-test:press! "C-g"))

(test "in the format-patch menu, --rfc and --subject-prefix= exclude each other"
  (git-status-test:answer! "WIP")
  (git-status-test:press! "W c C-m p")
  (git-status-test:press! "C-m r")
  (let ([groups (cdr (transient-test:menu))])
    (check-equal? '(("C-m p" "Subject Prefix" "--subject-prefix=") ("C-m r" "RFC subject prefix" "*--rfc"))
                  (filter (lambda (e) (member (car e) '("C-m p" "C-m r"))) (cdr (car groups)))))
  (asked)
  (git-status-test:press! "C-g"))

(test "W c c asks the range or commit, the current branch by default; a commit stands for its own change; the patches are written in the root"
  (git-status-test:go-to! "Head:")
  (git-status-test:answer! "")
  (git-status-test:press! "W c c")
  (check-equal? '("Create patches for range or commit (default main): ") (asked))
  (check-equal? '("format-patch" "main~..main" "--") (last-command))
  (check (exists? "0001-Polish-x.patch"))
  (git-status-test:answer! "main~2..main")
  (git-status-test:press! "W c c")
  (check-equal? '("format-patch" "main~2..main" "--") (last-command))
  (check (exists? "0002-Polish-x.patch"))
  (asked))

(test "W c c with the region over commit rows takes them, oldest to newest"
  (git-status-test:go-to! "Head:")
  (ui:show-section! (git-status-test:view) (git-status-test:section '(unpushed . "@{upstream}")))
  (git-status-test:go-to-in! "Polish x" '(unpushed . "@{upstream}"))
  (views:set-mark! (git-status-test:view) (views:point (git-status-test:view)))
  (git-status-test:go-to-in! "Edit x" '(unpushed . "@{upstream}"))
  (git-status-test:press! "W c c")
  (views:set-mark! (git-status-test:view) #f)
  (check-equal? (list "format-patch" (string-append (line "rev-parse" "main~1") "^.." (line "rev-parse" "main")) "--") (last-command))
  (check-equal? '() (asked)))

(test "W c with --cover-letter, a reroll count and an output folder visits the cover letter once git has written it; after a refused range it visits nothing"
  (git-status-test:go-to! "Head:")
  (git-status-test:answer! 2)
  (git-status-test:press! "W c C-m v")
  (git-test/repositories:run! "repo" "mkdir" "out")
  (answer-file! (string-append root "out"))
  (git-status-test:press! "C-m o")
  (git-status-test:press! "C-m l")
  (git-status-test:answer! "main~2..main")
  (git-status-test:press! "c")
  (check-equal? (string-append root "out/v2-0000-cover-letter.patch") (files:path (views:buffer (git-status-test:view))))
  (layout:switch-to-buffer (git-status-test:status-buffer))
  (git-status-test:take-said!)
  (asked)
  (take-file-questions!)
  (git-status-test:answer! "a..b")
  (git-status-test:press! "W c C-m l c")
  (check-equal? '("Git error: bad revision 'a..b' [Type $ for details]") (git-status-test:take-said!))
  (check-equal? "*git: repo*" (git-status-test:shown-buffer))
  (asked))

(test "W a applies a patch file with git apply, asked with the file at point filled in"
  (git-test/repositories:write-file! "repo/x.txt" "x1\nx2\nx3\nfixed\n")
  (git-test/repositories:write-file! "repo/fix.patch" (out "diff"))
  (git! "checkout" "--" "x.txt")
  (refresh!)
  (git-status-test:go-to-in! "fix.patch" '(untracked . #f))
  (answer-file! (string-append root "fix.patch"))
  (git-status-test:press! "W a")
  (check-equal? '("Apply patch" ("Arguments" ("- i" "Also apply to index" "--index") ("- c" "Only apply to index" "--cached")
                                 ("- 3" "Fall back on 3way merge" "--3way"))
                  ("Actions" ("a" "Apply patch")))
                (transient-test:menu))
  (git-status-test:press! "a")
  (check-equal? (list (list "Apply patch: " root "fix.patch")) (take-file-questions!))
  (check-equal? (list "apply" "--" (string-append root "fix.patch")) (last-command))
  (check (git-status-test:contains? (git-status-test:short "repo") " M x.txt\n"))
  (git! "checkout" "--" "x.txt"))

(test "W s outside a diff buffer raises Only diff buffers can be saved as patches, asking nothing"
  (check-equal? '((git-patches:save "Only diff buffers can be saved as patches")) (git-status-test:press-reporting! "W s"))
  (check-equal? '() (take-file-questions!)))

(test "W s in a diff buffer writes its diff as a patch with the arguments git-patches:save-arguments returns for the buffer's, by default less --stat; with C-u the buffer's own"
  (check-equal? '("-U0") ((git-patches:save-arguments) '("--stat" "-U0")))
  (git-test/repositories:write-file! "repo/f.txt" "a\nB2\nc\nd\n")
  (refresh!)
  (layout:select! (layout:display-buffer (git-diff:show repo (git-diff:unstaged-spec) '("-U0"))))
  (git-status-test:settle!)
  (answer-file! (string-append root "../saved.patch"))
  (git-status-test:press! "W s")
  (check-equal? (list (list "Write patch file: " root #f)) (take-file-questions!))
  (check-equal? (out "diff" "-p" "-U0") (git-status-test:read-file "saved.patch"))
  (options:set! git-patches:save-arguments (lambda (arguments) '()))
  (answer-file! (string-append root "../plain.patch"))
  (git-status-test:press! "W s")
  (check-equal? (out "diff" "-p") (git-status-test:read-file "plain.patch"))
  (answer-file! (string-append root "../own.patch"))
  (git-status-test:press! "W C-u s")
  (options:unset! git-patches:save-arguments)
  (check-equal? (out "diff" "-p" "-U0") (git-status-test:read-file "own.patch"))
  (take-file-questions!)
  (git! "checkout" "--" "f.txt"))

(test "W s in a commit buffer writes the commit's own change, from its first parent, where Magit writes the working tree's"
  (layout:select! (layout:display-buffer (git-diff:show-revision repo "main~1" '())))
  (git-status-test:settle!)
  (answer-file! (string-append root "../commit.patch"))
  (git-status-test:press! "W s")
  (check-equal? (out "diff" "-p" "main~2" "main~1") (git-status-test:read-file "commit.patch"))
  (take-file-questions!)
  (layout:switch-to-buffer (git-status-test:status-buffer)))

(test "W s in a stash buffer writes the stash's change, from the commit it was made on"
  (git-test/repositories:write-file! "repo/f.txt" "a\nB2\nc\nstashed\n")
  (git! "stash" "push" "-q")
  (refresh!)
  (views:call-with-view (git-status-test:view) (lambda () (commands:run git-stash:show "stash@{0}")))
  (git-status-test:settle!)
  (answer-file! (string-append root "../stash.patch"))
  (git-status-test:press! "W s")
  (check-equal? (out "diff" "-p" "stash@{0}^" "stash@{0}") (git-status-test:read-file "stash.patch"))
  (check (git-status-test:contains? (git-status-test:read-file "stash.patch") "+stashed"))
  (take-file-questions!)
  (buffers:kill! (views:buffer (git-status-test:view)))
  (layout:switch-to-buffer (git-status-test:status-buffer))
  (git! "stash" "drop" "-q")
  (refresh!))

(test "W r asks the remote, the start, the upstream by default, and the end, and shows git request-pull's text in a buffer"
  (git! "push" "-q" "origin" "main:refs/heads/topic")
  (refresh!)
  (git-status-test:go-to! "Untracked files")
  (choose! "origin")
  (git-status-test:answer! "" "")
  (git-status-test:press! "W r")
  (check-equal? '("Remote (default origin): ") (take-chosen!))
  (check-equal? '("Start (default origin/main): " "End (default main): ") (asked))
  (check-equal? "*git-request-pull: repo*" (git-status-test:shown-buffer))
  (check (git-status-test:contains? (document:text (buffers:document (views:buffer (git-status-test:view)))) "The following changes since commit"))
  (layout:switch-to-buffer (git-status-test:status-buffer)))

(test "W and w are bound in Git buffers, and the dispatch menu offers w Apply patches and W Format patches"
  (git-status-test:press! "?")
  (let ([entries (cadr (transient-test:menu))])
    (check (member '("w" "Apply patches") entries))
    (check (member '("W" "Format patches") entries)))
  (git-status-test:press! "C-g"))
