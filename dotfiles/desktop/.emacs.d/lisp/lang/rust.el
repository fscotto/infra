;;; rust.el --- Minimal Rust support -*- lexical-binding: t; -*-

(require 'use-package)

;; A desktop session does not read ~/.bashrc, so Emacs may miss the rustup tools.
(let ((cargo-bin (expand-file-name "~/.cargo/bin")))
  (when (and (file-directory-p cargo-bin)
             (not (member cargo-bin exec-path)))
    (add-to-list 'exec-path cargo-bin)
    (setenv "PATH" (concat cargo-bin path-separator (getenv "PATH")))))

(defun fscotto/rust-start-server ()
  "Start rust-analyzer for the current buffer when it is installed."
  (when (executable-find "rust-analyzer")
    (eglot-ensure)))

;; Emacs 31 keeps Flymake backends off outside `trusted-content', which would hide
;; the errors.  This backend runs nothing: it only shows what the server reports.
;; The server itself does run the build scripts and macros of the project.
(function-put 'eglot-flymake-backend 'flymake-always-safe t)

(use-package rust-mode
  :ensure t
  :hook (rust-mode . fscotto/rust-start-server))

;; Completion popup fed by rust-analyzer through Eglot, which is part of Emacs.
(use-package company
  :ensure t
  :hook (rust-mode . company-mode)
  :custom
  (company-idle-delay 0.2)
  (company-minimum-prefix-length 1)
  ;; Eglot also matches scattered letters and keeps the order of the server, so
  ;; "pu" would offer `into_parts' before `push'.  Put real prefixes first.
  (company-transformers '(company-sort-prefer-same-case-prefix)))

(provide 'lang/rust)

;;; rust.el ends here
