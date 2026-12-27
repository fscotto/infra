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
;; cookie.  Those files cannot be fixed here, so drop the warning that Emacs
;; delays to the end of startup; later loads still report it.
(defconst fscotto/startup-suppressed-warning '(files missing-lexbind-cookie))
(defvar warning-suppress-log-types nil)
(add-to-list 'warning-suppress-log-types fscotto/startup-suppressed-warning)
(add-hook 'emacs-startup-hook
          (lambda ()
            (setq warning-suppress-log-types
                  (delete fscotto/startup-suppressed-warning warning-suppress-log-types))))

;; A daemon loads the site-start files before this one and reports at once, so the
;; filter above is too late for it.  Drop the buffer when it holds nothing else.
(add-hook 'emacs-startup-hook
          (lambda ()
            (when-let* (((daemonp))
                        (buffer (get-buffer "*Warnings*")))
              (with-current-buffer buffer
                (when (= (how-many "Warning (" (point-min) (point-max))
                         (how-many "Warning (files): Missing .lexical-binding. cookie in \"[^\"]*/site-start\\.d/"
                                   (point-min) (point-max)))
                  (kill-buffer buffer))))))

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
