(in-package #:repl-backend-swank)

(defclass swank-backend (repl-backend) ()
  (:documentation "SLIME's Swank wire."))

(defun make-swank-backend () (make-instance 'swank-backend))

(defclass swank-connection (swank-family-connection) ()
  (:default-initargs :rpc-package "SWANK"))

(defparameter *swank-rpcs*
  '((:connection-info . "CONNECTION-INFO")
    (:compile-string . "COMPILE-STRING-FOR-EMACS")
    (:compile-file . "COMPILE-FILE-FOR-EMACS")
    (:load-file . "LOAD-FILE")
    (:backtrace . "BACKTRACE")
    (:frame-locals . "FRAME-LOCALS-AND-CATCH-TAGS")
    (:frame-source-location . "FRAME-SOURCE-LOCATION")
    ;; EVAL-STRING-IN-FRAME also wants echo-area LINES and WIDTH (NIL errors)
    (:eval-in-frame . "PPRINT-EVAL-STRING-IN-FRAME")
    (:invoke-restart . "INVOKE-NTH-RESTART-FOR-EMACS")
    (:return-from-frame . "SLDB-RETURN-FROM-FRAME")
    (:restart-frame . "RESTART-FRAME")
    (:step-into . "SLDB-STEP")
    (:step-next . "SLDB-NEXT")
    (:step-out . "SLDB-OUT")
    (:init-inspector . "INIT-INSPECTOR")
    (:inspect-nth-part . "INSPECT-NTH-PART")
    (:inspector-call-nth-action . "INSPECTOR-CALL-NTH-ACTION")
    (:inspector-pop . "INSPECTOR-POP")
    (:inspector-next . "INSPECTOR-NEXT")
    (:inspect-frame-var . "INSPECT-FRAME-VAR")
    (:inspect-current-condition . "INSPECT-CURRENT-CONDITION")
    (:describe-symbol . "DESCRIBE-SYMBOL")
    (:documentation-symbol . "DOCUMENTATION-SYMBOL")
    (:operator-arglist . "OPERATOR-ARGLIST")
    (:apropos . "APROPOS-LIST-FOR-EMACS")
    (:completions . "SIMPLE-COMPLETIONS")
    (:macroexpand-1 . "SWANK-MACROEXPAND-1")
    (:macroexpand-all . "SWANK-MACROEXPAND-ALL")
    (:xref . "XREF")
    (:find-definitions . "FIND-DEFINITIONS-FOR-EMACS")
    (:list-threads . "LIST-THREADS")
    (:kill-thread . "KILL-NTH-THREAD"))
  "Operation keyword → Swank function name.")

(defmethod rpc-symbol ((conn swank-connection) operation)
  (let ((name (cdr (assoc operation *swank-rpcs*))))
    (unless name
      (error 'repl-protocol-error :message (format nil "Swank has no RPC for ~S" operation)))
    (wsym "SWANK" name)))

(defmethod repl-connect ((backend swank-backend) &key (host "127.0.0.1") port)
  (open-wire-connection 'swank-connection host port :backend backend))

(defparameter *miser-ext-symbols*
  '("*INVOKE-DEBUGGER-HOOK*" "COMPILE-AND-LOAD-STRING" "COMPILER-SOURCE-LOCATION"
    "DEFINITION-SOURCE" "FLOAT-INFINITY-P" "FLOAT-NAN-P" "FUNCTION-CALLEES"
    "FUNCTION-LAMBDA-LIST" "HASH-TABLE-WEAKNESS" "MACROEXPAND-ALL" "OCTETS-TO-STRING"
    "PACKAGE-LOCAL-NICKNAMES" "RESOLVE-SOURCE-PATHNAME" "STRING-TO-OCTETS" "TYPE-NAME-P"
    "WHO-CALLS" "WITH-COMPILATION-POLICY")
  "MISER-EXT symbols Swank's Miser backend (swank/miser.lisp) uses. Miser 0.4.0
exports them all; 0.1.0 lacks ten.")

(defun miser-floor-form ()
  "--eval form (a string) that, on Miser, stops with an error naming the Miser
Swank needs when MISER-EXT lacks a symbol in *MISER-EXT-SYMBOLS*. Elsewhere
it does nothing."
  (with-standard-io-syntax
      (let ((*print-readably* nil))
        (format nil "(let ((p (find-package \"MISER-EXT\"))) (when p (let ((missing (remove-if (lambda (n) (eq :external (nth-value 1 (find-symbol n p)))) '~S))) (when missing (error \"Swank on Miser needs Miser 0.4.0 or later: this Miser (~~A) does not export ~~{MISER-EXT:~~A~~^, ~~}.\" (lisp-implementation-version) missing)))))"
                *miser-ext-symbols*))))

(defun swank-loader-forms (port-file)
  "--eval forms that load Swank with ASDF and start a server writing its port
to PORT-FILE. Swank resolves from the directory this image finds it in (the
cl-repo install tree, ghcr.io/egao1980/cl-systems/swank), else from the child's
own registry; never from Quicklisp."
  (remove nil
          (list "(require :asdf)"
                (system-registry-form '("swank"))
                (miser-floor-form)
                "(asdf:load-system :swank)"
                (format nil "(funcall (intern \"START-SERVER\" :swank) ~S :dont-close t)" port-file))))

(defmethod repl-spawn ((backend swank-backend) &key (command *default-image-command*) directory env (timeout 180))
  (multiple-value-bind (port process) (spawn-image #'swank-loader-forms :command command
                                                                        :directory directory :env env
                                                                        :timeout timeout)
    (let ((conn (repl-connect backend :port port)))
      (setf (connection-process conn) process)
      conn)))
