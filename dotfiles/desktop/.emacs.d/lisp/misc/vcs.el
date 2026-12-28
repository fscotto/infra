;;; vcs.el --- Git interface and projects -*- lexical-binding: t; -*-

(require 'use-package)

(use-package magit
  :ensure t
  :bind ("C-x g" . magit-status))

;; Switching project opens its Magit status buffer; the other project commands
;; (find file, search, ...) stay available under the same prefix.
(use-package projectile
  :ensure t
  :demand t
  :bind (:map projectile-mode-map
              ("C-c p" . projectile-command-map))
  :custom
  ;; Directories searched for repositories.  The number is the exact level that
  ;; is searched, so ~/Work lists each one; directories that are absent are skipped.
  (projectile-project-search-path
   '(("~/src" . 1) ("~/Work" . 1) ("~/Work" . 2) ("~/Work" . 3)))
  (projectile-switch-project-action #'projectile-vc)
  :config
  (projectile-mode 1))

(provide 'misc/vcs)
