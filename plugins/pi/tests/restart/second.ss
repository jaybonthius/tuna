(import (tuna) (test) (test-runner) (processes) (saved) (pi) (test-pi) (pi-test))

;; What the first Tuna left for this one to take the chat back from.
(define (saved-chats)
  (let ([file (string-append (getenv "HOME") "/.local/share/tuna/saved/" (saved:relative-file '(pi) '%chats))])
    (if (file-exists? file) (call-with-input-file file read) (list 'no-file file))))

(define (shown chat) (map (lambda (item) (cons (car item) (cddr item))) (pi-test:transcript chat)))

(define (distinct items)
  (let loop ([items items] [seen '()])
    (cond
      [(null? items) (reverse seen)]
      [(member (car items) seen) (loop (cdr items) seen)]
      [else (loop (cdr items) (cons (car items) seen))])))

(test "after a restart the chat takes back its held Pi mid-reply: the reply goes on, each message is shown once, only the unanswered question is asked again, and no request id is used twice"
  (test-runner:wait-until (lambda () (and (pair? (pi:chats)) (pi:chat-process (car (pi:chats)))))
    (lambda () (list (map (lambda (c) (list c (pi:chat-activity c) (pi:chat-process c))) (pi:chats)) (saved-chats))))
  (let* ([chat (car (pi:chats))] [f (pi-test:fake chat)])
    (check-equal? (call-with-input-file "pi-pid" read) (processes:pid (pi:chat-process chat)))
    (check-equal? '("q2") (map pi:dialog-id (pi:chat-dialogs chat)))
    (test-runner:wait-until (lambda () (member '(reply #f pending ((text "Hel"))) (shown chat))) (lambda () (shown chat)))
    (test-pi:append-entry! f (test-pi:entry "u1" #f (test-pi:user-message "hi")))
    (test-pi:append-entry! f (test-pi:entry "a1" "u1" (test-pi:assistant-message "stop" (test-pi:text-block "Hello"))))
    (test-pi:say! f
      (test-pi:update '(("type" . "text_delta") ("contentIndex" . 0) ("delta" . "lo")))
      (test-pi:update '(("type" . "text_end") ("contentIndex" . 0) ("content" . "Hello")))
      (test-pi:event "message_end" (cons "message" (test-pi:assistant-message "stop" (test-pi:text-block "Hello"))))
      (test-pi:event "agent_settled" '("aborted" . #f)))
    (pi-test:idle chat)
    (test-runner:wait-until (lambda () (= 2 (length (pi-test:saved-items chat)))) (lambda () (pi-test:saved-items chat)))
    (check-equal? '((user "u1" "hi") (reply "a1" stop ((text "Hello")))) (shown chat))
    (let ([ids (filter string? (map (lambda (r) (let ([p (assoc "id" r)]) (and p (cdr p)))) (test-pi:sent-requests f)))])
      (check-equal? ids (distinct ids)))
    (pi:stop! chat)))
