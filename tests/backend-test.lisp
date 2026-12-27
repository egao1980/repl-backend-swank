(in-package #:repl-backend-swank/tests)

(deftest rpc-table
  (let ((conn (make-instance 'swank-connection :socket nil :stream nil)))
    (ok (equal (wire-symbol-name (repl-protocol:rpc-symbol conn :backtrace)) "BACKTRACE"))
    (ok (equal (wire-symbol-package (repl-protocol:rpc-symbol conn :backtrace)) "SWANK"))
    (ok (signals (repl-protocol:rpc-symbol conn :no-such-op) 'repl-protocol-error))))

(deftest miser-floor
  ;; #7: on a Miser whose MISER-EXT lacks what Swank's Miser backend uses (0.1.0),
  ;; the spawn stops with an error naming Miser 0.4.0, not a reader error.
  (let* ((form (repl-backend-swank::miser-floor-form))
         (forms (repl-backend-swank::swank-loader-forms "/tmp/x.port")))
    (ok (< (position form forms :test #'equal)
           (position "(asdf:load-system :swank)" forms :test #'equal))
        "checked before Swank loads")
    (ok (null (eval (read-from-string form))) "this Lisp passes")
    (if (find-package "MISER-EXT")
        (skip "a real MISER-EXT is loaded")
        (let ((package (make-package "MISER-EXT" :use '())))
          (unwind-protect
               (progn
                 (export (intern "STRING-TO-OCTETS" package) package)
                 (let ((message (handler-case (progn (eval (read-from-string form)) nil)
                                  (error (e) (princ-to-string e)))))
                   (ok (and message (search "needs Miser 0.4.0 or later" message)) "names the Miser it needs")
                   (ok (and message (search "MISER-EXT:WHO-CALLS" message)) "names a missing symbol")
                   (ng (and message (search "MISER-EXT:STRING-TO-OCTETS" message)) "not an exported one")))
            (delete-package package))))))

(deftest swank-conformance
  (process-backend-uiop:use-uiop-process-backend)
  (let* ((conn (repl-spawn (make-swank-backend)))
         (log (connection-log-file conn)))
    (ok (probe-file log))
    (unwind-protect (repl-protocol/conformance:run-conformance conn)
      (repl-disconnect conn :kill t))
    (ok (not (probe-file log)) "the image's log is deleted with it")))
