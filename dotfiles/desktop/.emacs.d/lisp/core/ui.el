;;; ui.el --- Authoring UI -*- lexical-binding: t; -*-

;; Keep the established desktop appearance while leaving IDE-specific UI out.
(require 'use-package)
(use-package nordic-night-theme
  :ensure t
  :config
  (load-theme 'nordic-night t))

(defconst fscotto/default-font
  (pcase system-type
    ('gnu/linux "UbuntuSansMono Nerd Font 14")
    ('windows-nt "JetBrainsMono NF 12")
    (_ "monospace 14"))
  "Default font for graphical Emacs frames on the current platform.")

;; A missing font must not abort the rest of the configuration.  In a daemon no
;; font can be looked up yet, so the default is applied to its future frames.
(if (and (display-graphic-p)
         (not (find-font (font-spec :name fscotto/default-font))))
    (message "Font not available: %s" fscotto/default-font)
  (set-frame-font fscotto/default-font nil t)
  (add-to-list 'default-frame-alist `(font . ,fscotto/default-font)))

(tool-bar-mode -1)
(menu-bar-mode -1)
(scroll-bar-mode -1)
(setq-default fill-column 120)
(setq inhibit-startup-screen t
      inhibit-splash-screen t
      undo-limit 8000000
      undo-strong-limit 12000000
      scroll-step 3
      ring-bell-function 'ignore)
(defalias 'yes-or-no-p 'y-or-n-p)
(column-number-mode)
(display-time)

(provide 'core/ui)
