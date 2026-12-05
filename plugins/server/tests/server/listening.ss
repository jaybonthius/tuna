(import (tuna) (server))

;; A test may read the file while a restart writes it again, so the
;; address goes in by a rename and is never read half written.
(spawn-task
  (lambda (restore)
    (let ([file (string-append (getenv "HOME") "/address")])
      (call-with-output-file (string-append file ".new") (lambda (p) (write (server:address) p)) 'truncate)
      (rename-file (string-append file ".new") file))))
