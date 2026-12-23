;; core-packages.el -*- lexical-binding: t; -*-
(require 'use-package)

(use-package package
  :config
  ;; Setting repo priorities
  (setq package-archive-priorities
	'(("melpa" . 2)
	  ("gnu" . 1)
	  ("melpa-stable" . 0)))
  ;; Setting repo URL
  (setq package-archives
	'(("melpa" . "https://melpa.org/packages/")
	  ("gnu" . "https://elpa.gnu.org/packages/")
	  ("melpa-stable" . "https://stable.melpa.org/packages/"))))

(provide 'core/packages)
