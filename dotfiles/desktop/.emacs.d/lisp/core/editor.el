;;; editor.el --- General editing defaults -*- lexical-binding: t; -*-

(setq-default indent-tabs-mode nil)
(setq standard-indent 4
      vc-follow-symlinks t
      ;; Never loaded: this repository is the configuration.  It has to be a
      ;; regular file, or saving the list of installed packages stops the startup.
      custom-file (locate-user-emacs-file "custom.el"))
(prefer-coding-system 'utf-8-unix)

;; Keep backups and auto-saves out of the edited directories.
(let ((backups (locate-user-emacs-file "backups/"))
      (auto-saves (locate-user-emacs-file "auto-saves/")))
  (make-directory backups t)
  (make-directory auto-saves t)
  (setq backup-directory-alist `(("." . ,backups))
        auto-save-file-name-transforms `((".*" ,auto-saves t))
        backup-by-copying t
        version-control t
        kept-new-versions 6
        kept-old-versions 2
        delete-old-versions t))

(provide 'core/editor)
