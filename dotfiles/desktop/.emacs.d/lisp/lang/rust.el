;;; rust.el --- Minimal Rust support -*- lexical-binding: t; -*-

(require 'use-package)

;; The toolchain, rust-analyzer included, lives only in the devcontainer of each
;; project: the host has none.
(defun fscotto/rust-server-command (&rest _)
  "Return the rust-analyzer command line for the current project."
  (fscotto/devcontainer-command (fscotto/devcontainer-root-or-lose) "rust-analyzer"))

(defun fscotto/rust-server-problem ()
  "Return why rust-analyzer cannot start here, or nil when it can.
The value is a cons of a short label for the mode line and an explanation."
  (let ((root (fscotto/devcontainer-root)))
    (cond ((not (fscotto/devcontainer-available-p))
           '("no container tools" . "Rust needs dc and podman or docker: check with C-c d i"))
          ((not root)
           '("no container" . "No devcontainer for this Rust project: create it with C-c d n"))
          ((not (fscotto/devcontainer-id root))
           '("container off" . "Rust runs in the devcontainer: start it with C-c d u"))
          ((not (fscotto/devcontainer-shares-paths-p root))
           '("old container" . "This devcontainer mounts the project at another path: \
regenerate it with devcontainer-gen --force, then C-c d r")))))

(defun fscotto/rust-start-server ()
  "Start rust-analyzer in the devcontainer of the current buffer when it is up.
Otherwise the mode line keeps showing the reason."
  (if (file-remote-p default-directory)
      ;; Library sources in the container are for reading, and TRAMP may be root.
      (setq buffer-read-only t)
    (let ((problem (fscotto/rust-server-problem)))
      (setq mode-line-process (and problem (format "[%s]" (car problem))))
      (force-mode-line-update)
      (if problem
          (message "%s" (cdr problem))
        (eglot-ensure)))))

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
            (container (or (file-remote-p default-directory)
                           (when-let* ((root (fscotto/devcontainer-root))
                                       ((not (file-in-directory-p path root)))
                                       (id (fscotto/devcontainer-id root)))
                             (format "/%s:%s:" (fscotto/devcontainer-engine) id)))))
      (concat container path)
    path))

(with-eval-after-load 'eglot
  (add-to-list 'eglot-server-programs '(rust-mode . fscotto/rust-server-command))
  (advice-add 'eglot-uri-to-path :filter-return #'fscotto/rust-container-path)
  ;; Go to definition and references keep working inside the library sources.
  (setq eglot-extend-to-xref t)
  ;; `M-.' on a trait method stops at the trait; this lists its implementations.
  (define-key eglot-mode-map (kbd "C-c i") #'eglot-find-implementation))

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
