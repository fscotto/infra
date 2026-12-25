;;; vcs.el --- Git interface -*- lexical-binding: t; -*-

(require 'use-package)

(use-package magit
  :ensure t
  :bind ("C-x g" . magit-status))

(provide 'misc/vcs)
