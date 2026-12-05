(import (tuna) (test) (test-runner) (test-user) (test-browser) (keys) (options) (layout) (modes) (echo-area) (timers)
        (voice) (voice-test) (voice-dictation))

(override-set! voice:%start-recognizer voice-test:start-measuring)
(voice-test:use-model-file!)
(options:set! voice-dictation:silence-stop #f)
(keys:bind! keys:global "C-c v" voice-dictation:dictate)

(define page (test-browser:open))

(define (dictating?) (and (member "Dictating" (map modes:lighter (modes:active-minor-modes (layout:selected-view)))) #t))

(define (words) (let ([text (test-user:text)]) (substring text 0 (fx- (string-length text) 1))))

;; The microphone and the page may take any time to start, so the test
;; waits for a second of audio at the rate claimed, then bounds the count
;; from above by the time the capture ran: a page sending at 48,000 Hz
;; would pass the bound however slow the machine.
(test "C-c v in a browser opens its microphone, whose audio reaches the recogniser at 16,000 Hz; C-c v again sends the rest and ends it"
  (let* ([uploaded 0]
         [count-samples (lambda (next client bytes)
                          (when (fx> (bytevector-length bytes) 4)
                            (set! uploaded (+ uploaded (fxquotient (fx- (bytevector-length bytes) 4) 4))))
                          (next client bytes))]
         [from (real-time)])
    (advice-add! voice:%upload count-samples)
    (test-user:show! "|")
    (test-browser:press! page "C-c v")
    (check (dictating?))
    (check-equal? "Dictating… (C-c v to stop)" (echo-area:current-message))
    (test-runner:wait-until (lambda () (>= uploaded 16000)) (lambda () uploaded))
    (test-browser:press! page "C-c v")
    (test-runner:wait-until (lambda () (not (dictating?))))
    (advice-remove! voice:%upload count-samples)
    (check-equal? "Stopped dictating" (echo-area:current-message))
    (let* ([ms (- (real-time) from)] [text (words)]
           [space (let loop ([i 0]) (if (char=? (string-ref text i) #\space) i (loop (fx+ i 1))))]
           [count (string->number (substring text 0 space))])
      (check-equal? " samples loud" (substring text space (string-length text)))
      (check-equal? uploaded count)
      ;; 16 samples a millisecond, with a quarter to spare, and the chunk
      ;; the page still held.
      (check (<= count (+ 1600 (* 20 ms)))))))

(test "C-g stops the browser's capture at once"
  (test-user:show! "|")
  (test-browser:press! page "C-c v")
  (check (dictating?))
  (timers:sleep 0.5)
  (test-runner:reports-during (lambda () (test-browser:press! page "C-g")))
  (check-equal? #f (dictating?))
  (check-equal? "Quit" (echo-area:current-message))
  (timers:sleep 0.5)
  (check-equal? "" (words)))

(define fail-end-once? #f)

(advice-add! voice:%upload
  (lambda (next client bytes)
    (when (and fail-end-once? (fx= 4 (bytevector-length bytes)))
      (set! fail-end-once? #f)
      (error 'voice-test "the end of the audio was lost"))
    (next client bytes)))

(test "an end of audio that fails to arrive is sent again, so C-c v still stops"
  (test-user:show! "|")
  (test-browser:press! page "C-c v")
  (timers:sleep 0.5)
  (set! fail-end-once? #t)
  (let ([reported (test-runner:reports-during
                    (lambda ()
                      (test-browser:press! page "C-c v")
                      (test-runner:wait-until (lambda () (not (dictating?)))))
                    1)])
    (check-equal? '("the end of the audio was lost") (map condition-message reported)))
  (check-equal? "Stopped dictating" (echo-area:current-message)))
