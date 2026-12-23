;;; quality-of-life.el --- Writing-focused conveniences -*- lexical-binding: t; -*-

(recentf-mode 1)
(savehist-mode 1)
(save-place-mode 1)
(global-auto-revert-mode 1)
(delete-selection-mode 1)
(global-visual-line-mode 1)
(setq history-length 200
      recentf-max-saved-items 200
      sentence-end-double-space nil)

(provide 'quality-of-life)
