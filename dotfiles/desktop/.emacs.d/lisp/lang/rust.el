;;; rust.el --- Minimal Rust support -*- lexical-binding: t; -*-

(require 'use-package)

;; A project with a devcontainer uses the toolchain of the container; the others
;; use the one that rustup installs on the host.
(defun fscotto/rust-server-command (&rest _)
  "Return the rust-analyzer command line for the current project."
  (if-let* ((root (and (fscotto/devcontainer-available-p) (fscotto/devcontainer-root))))
      (fscotto/devcontainer-command root "rust-analyzer")
    '("rust-analyzer")))

(defun fscotto/rust-start-server ()
  "Start rust-analyzer for the current buffer when it is installed."
  (cond
   ;; Library sources opened inside the container are only for reading.
   ((file-remote-p default-directory))
   ((and (fscotto/devcontainer-available-p) (fscotto/devcontainer-root))
    (let ((root (fscotto/devcontainer-root)))
      (cond ((not (fscotto/devcontainer-id root))
             (message "Rust runs in the devcontainer: start it with C-c d u"))
            ((fscotto/devcontainer-shares-paths-p root)
             (eglot-ensure))
            (t (message "This devcontainer mounts the project at another path")))))
   ((executable-find "rust-analyzer")
    (eglot-ensure))))

(defun fscotto/rust-start-servers (root)
  "Start rust-analyzer in the open Rust buffers below ROOT."
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (and (derived-mode-p 'rust-mode)
                 (equal (fscotto/devcontainer-root) root))
        (fscotto/rust-start-server)))))
(add-hook 'fscotto/devcontainer-up-hook #'fscotto/rust-start-servers)

(defun fscotto/rust-container-path (path)
  "Return PATH, read from the container when only the container has it.
The sources of the standard library and of the dependencies are such files."
  (if-let* (((stringp path))
            ((file-name-absolute-p path))
            ((not (file-remote-p path)))
            ((not (file-exists-p path)))
            ((derived-mode-p 'rust-mode))
            (root (fscotto/devcontainer-root))
            ((not (file-in-directory-p path root)))
            (id (fscotto/devcontainer-id root)))
      (format "/%s:%s:%s" (fscotto/devcontainer-engine) id path)
    path))

(with-eval-after-load 'eglot
  (add-to-list 'eglot-server-programs '(rust-mode . fscotto/rust-server-command))
  (advice-add 'eglot-uri-to-path :filter-return #'fscotto/rust-container-path))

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
