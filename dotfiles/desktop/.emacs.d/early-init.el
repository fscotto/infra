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
