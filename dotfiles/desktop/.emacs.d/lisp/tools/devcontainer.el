;;; devcontainer.el --- Project development containers -*- lexical-binding: t; -*-

;; Files, Git and Emacs stay on the host; the toolchain runs in the container.
;; `devcontainer-gen' writes the configuration and `dc' drives the official Dev
;; Container CLI with the available engine; Ansible deploys both.

(require 'ansi-color)
(require 'compile)
(require 'seq)
(require 'subr-x)

(defconst fscotto/devcontainer-languages
  '("rust" "c-cpp" "go" "python" "node" "java" "infra" "hugo")
  "Languages supported by `devcontainer-gen'.")

(defvar fscotto/devcontainer-up-hook nil
  "Hook run with the project directory once its container is up.")

(defun fscotto/devcontainer-available-p ()
  "Return non-nil when this machine can run development containers."
  (and (executable-find "dc") (fscotto/devcontainer-engine)))

(defun fscotto/devcontainer-engine ()
  "Return the container engine, chosen like the `dc' wrapper does."
  (or (getenv "DEVCONTAINER_ENGINE")
      (seq-find #'executable-find '("podman" "docker"))))

(defun fscotto/devcontainer-root ()
  "Return the local directory above the current one that defines a container."
  (unless (file-remote-p default-directory)
    (when-let* ((root (locate-dominating-file default-directory
                                              ".devcontainer/devcontainer.json")))
      (directory-file-name (file-truename root)))))

(defun fscotto/devcontainer-root-or-lose ()
  "Return the current container directory or signal an actionable error."
  (unless (fscotto/devcontainer-available-p)
    (user-error "Dev containers need dc and podman or docker"))
  (or (fscotto/devcontainer-root)
      (user-error "No devcontainer here: create it with C-c d n")))

(defun fscotto/devcontainer-id (root)
  "Return the id of the running container of ROOT, or nil."
  (car (ignore-errors
         (process-lines (fscotto/devcontainer-engine) "ps" "--quiet" "--filter"
                        (concat "label=devcontainer.local_folder=" root)))))

(defun fscotto/devcontainer-command (root &rest args)
  "Return the command line that runs ARGS in the container of ROOT."
  (append (list "dc" "exec" "--workspace-folder" root) args))

(defun fscotto/devcontainer-shares-paths-p (root)
  "Return non-nil when the running container sees ROOT at the same path.
Language servers exchange absolute paths, so they need it."
  (when-let* ((id (fscotto/devcontainer-id root)))
    (member root (ignore-errors
                   (process-lines (fscotto/devcontainer-engine) "inspect" "--format"
                                  "{{range .Mounts}}{{println .Destination}}{{end}}"
                                  id)))))

(defun fscotto/devcontainer--compile (root command name)
  "Run the shell COMMAND from ROOT in the compilation buffer NAME."
  (let ((default-directory (file-name-as-directory root))
        ;; Without a terminal the tools print no progress bars.
        (process-connection-type nil))
    (let ((buffer (compilation-start command nil (lambda (_mode) name))))
      (with-current-buffer buffer
        (add-hook 'compilation-filter-hook #'ansi-color-compilation-filter nil t))
      buffer)))

(defun fscotto/devcontainer-create (language)
  "Write the container configuration of the current project for LANGUAGE."
  (interactive (list (completing-read "Language: " fscotto/devcontainer-languages nil t)))
  (let ((root (directory-file-name (expand-file-name (projectile-acquire-root)))))
    (when (file-remote-p root)
      (user-error "Create the container from a local project"))
    (unless (executable-find "devcontainer-gen")
      (user-error "devcontainer-gen is not installed"))
    (with-temp-buffer
      (unless (zerop (call-process "devcontainer-gen" nil t nil root "--language" language))
        (user-error "%s" (string-trim (buffer-string)))))
    (message "Created %s/.devcontainer: start it with C-c d u" root)))

(defun fscotto/devcontainer-up (&optional rebuild)
  "Start the container of the current project, building it when needed.
With a prefix argument REBUILD, replace the existing container."
  (interactive "P")
  (let* ((root (fscotto/devcontainer-root-or-lose))
         (buffer (fscotto/devcontainer--compile
                  root
                  (concat "dc up --workspace-folder " (shell-quote-argument root)
                          (and rebuild " --remove-existing-container"))
                  "*devcontainer up*")))
    (with-current-buffer buffer
      (add-hook 'compilation-finish-functions
                (lambda (_buffer status)
                  (if (string-prefix-p "finished" status)
                      (progn (message "Devcontainer ready: %s" root)
                             (run-hook-with-args 'fscotto/devcontainer-up-hook root))
                    (message "Devcontainer failed: see *devcontainer up*")))
                nil t))))

(defun fscotto/devcontainer-rebuild ()
  "Replace the container of the current project after a configuration change."
  (interactive)
  (fscotto/devcontainer-up t))

(defun fscotto/devcontainer-stop ()
  "Stop the container of the current project."
  (interactive)
  (let ((id (or (fscotto/devcontainer-id (fscotto/devcontainer-root-or-lose))
                (user-error "The devcontainer is not running"))))
    (make-process :name "devcontainer-stop"
                  :command (list (fscotto/devcontainer-engine) "stop" id)
                  :sentinel (lambda (_process event)
                              (message "Devcontainer stop: %s" (string-trim event))))))

(defun fscotto/devcontainer-terminal ()
  "Open the desktop terminal in the container of the current project."
  (interactive)
  (fscotto/terminal-run (fscotto/devcontainer-root-or-lose)
                        "dc exec --workspace-folder . bash"))

(defvar fscotto/devcontainer-compile-history '("cargo build" "cargo test" "cargo run")
  "Commands offered by `fscotto/devcontainer-compile'.")

(defun fscotto/devcontainer-compile (command)
  "Run the shell COMMAND in the container, with clickable errors."
  (interactive (list (read-shell-command "Run in the container: "
                                         (car fscotto/devcontainer-compile-history)
                                         'fscotto/devcontainer-compile-history)))
  (let ((root (fscotto/devcontainer-root-or-lose)))
    (unless (fscotto/devcontainer-id root)
      (user-error "The devcontainer is not running: start it with C-c d u"))
    (save-some-buffers (not compilation-ask-about-save))
    (fscotto/devcontainer--compile
     root
     (mapconcat #'shell-quote-argument
                (fscotto/devcontainer-command root "bash" "-c" command) " ")
     "*devcontainer compile*")))

(defun fscotto/devcontainer-info ()
  "Show what the current project needs to run in its container, and what is missing."
  (interactive)
  (let* ((engine (fscotto/devcontainer-engine))
         (root (fscotto/devcontainer-root))
         (id (and engine root (fscotto/devcontainer-id root)))
         (lines (list (cons "File" (or buffer-file-name default-directory))
                      (cons "dc" (executable-find "dc"))
                      (cons "devcontainer" (executable-find "devcontainer"))
                      (cons "devcontainer-gen" (executable-find "devcontainer-gen"))
                      (cons "Engine" (and engine (executable-find engine)))
                      (cons "Project with .devcontainer" root)
                      (cons "Running container" id)
                      (cons "Same path in the container"
                            (and id (fscotto/devcontainer-shares-paths-p root) "yes"))
                      (cons "rust-analyzer in the container"
                            (and id (with-temp-buffer
                                      (call-process engine nil t nil "exec" id
                                                    "rust-analyzer" "--version")
                                      (string-trim (buffer-string))))))))
    (with-help-window "*devcontainer info*"
      (pcase-dolist (`(,name . ,value) lines)
        (princ (format "%-32s %s\n" name (or value "MISSING")))))))

(defvar fscotto/devcontainer-map (make-sparse-keymap)
  "Prefix map for development containers.")
(global-set-key (kbd "C-c d") fscotto/devcontainer-map)
(define-key fscotto/devcontainer-map (kbd "n") #'fscotto/devcontainer-create)
(define-key fscotto/devcontainer-map (kbd "u") #'fscotto/devcontainer-up)
(define-key fscotto/devcontainer-map (kbd "r") #'fscotto/devcontainer-rebuild)
(define-key fscotto/devcontainer-map (kbd "s") #'fscotto/devcontainer-stop)
(define-key fscotto/devcontainer-map (kbd "t") #'fscotto/devcontainer-terminal)
(define-key fscotto/devcontainer-map (kbd "c") #'fscotto/devcontainer-compile)
(define-key fscotto/devcontainer-map (kbd "i") #'fscotto/devcontainer-info)

(provide 'tools/devcontainer)

;;; devcontainer.el ends here
