;;; early-init.el --- Startup tuning and module loader -*- lexical-binding: t; -*-

;;=====================================================================================
;; Startup performance and frame defaults (before the first frame is drawn)
;;=====================================================================================
(defvar fscotto/gc-cons-threshold-orig gc-cons-threshold)
(defvar fscotto/file-name-handler-alist-orig file-name-handler-alist)
(setq gc-cons-threshold (* 50 1000 1000)
      file-name-handler-alist nil
      inhibit-compacting-font-caches t)

(add-hook 'emacs-startup-hook
          (lambda ()
            (setq gc-cons-threshold fscotto/gc-cons-threshold-orig
                  file-name-handler-alist fscotto/file-name-handler-alist-orig)
            (garbage-collect)))

(dolist (param '((menu-bar-lines . 0)
                 (tool-bar-lines . 0)
                 (vertical-scroll-bars)
                 (fullscreen . maximized)))
  (add-to-list 'default-frame-alist param))

;;=====================================================================================
;; Startup warnings
;;=====================================================================================
;; Some distribution packages ship site-start files without a `lexical-binding'
;; cookie.  Those files cannot be fixed here and are loaded before this one, so
;; drop the warnings that Emacs holds back until the end of startup.
(setq delayed-warnings-list
      (seq-remove (lambda (warning)
                    (pcase (car warning)
                      (`(files missing-lexbind-cookie ,(and (pred stringp) file))
                       (string-match-p "/site-start\\.d/" file))))
                  delayed-warnings-list))

;; A daemon does not delay them: the warnings are already in their buffer, and each
;; one left an anonymous function that shows it on the first client frame.  Drop both
;; when the buffer holds nothing else; without its buffer that function would make
;; the first emacsclient fail.
(when-let* (((daemonp))
            (buffer (get-buffer "*Warnings*")))
  (when (with-current-buffer buffer
          (= (how-many "Warning (" (point-min) (point-max))
             (how-many "Warning (files): Missing .lexical-binding. cookie in \"[^\"]*/site-start\\.d/"
                       (point-min) (point-max))))
    (setq after-make-frame-functions (seq-filter #'symbolp after-make-frame-functions))
    (kill-buffer buffer)))

;; Packages are compiled in the background, each file without the packages it
;; supports: the result is right but warns about their functions.  The details
;; stay in *Async-native-compile-log*.
(setq native-comp-async-report-warnings-errors nil)

;;=====================================================================================
;; Define loader functions
;;=====================================================================================
(defconst fscotto/modules-dir
  (expand-file-name "lisp" user-emacs-directory))

(defun fscotto/load-module (module)
  "Load a MODULE from symbol."
  (let* ((module-name (symbol-name module))
         (path (expand-file-name
                (concat module-name
                        ".el")
                fscotto/modules-dir)))
    (unless (file-exists-p path)
      (error "Module not found: %s" path))
    (load path nil 'nomessage)))

(defun fscotto/load-modules (&rest modules)
  "Load MODULES."
  (mapc #'fscotto/load-module modules))
