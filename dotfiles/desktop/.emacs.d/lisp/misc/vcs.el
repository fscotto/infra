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
              ("C-c p" . projectile-command-map)
              :map projectile-command-map
              ("x c" . fscotto/claude-continue)
              ("x n" . fscotto/claude-new))
  :custom
  ;; Directories searched for repositories.  The number is the exact level that
  ;; is searched, so ~/Work lists each one; directories that are absent are skipped.
  (projectile-project-search-path
   '(("~/src" . 1) ("~/Work" . 1) ("~/Work" . 2) ("~/Work" . 3)))
  (projectile-switch-project-action #'projectile-vc)
  :config
  (projectile-mode 1))

;; Claude Code runs in the desktop terminal, not in an Emacs buffer.
(defconst fscotto/terminal-commands
  '(("ptyxis" "--new-window" "--working-directory" dir "--")
    ("foot" "--working-directory" dir)
    ("alacritty" "--working-directory" dir "-e"))
  "Supported terminals in order of preference, as command lines.
The symbol `dir' stands for the directory and the program to run is appended.")

(defun fscotto/terminal-run (directory script)
  "Run the shell SCRIPT in a new terminal window opened in DIRECTORY.
The window keeps an interactive shell once SCRIPT ends."
  (when (file-remote-p directory)
    (user-error "The desktop terminal cannot open a remote directory"))
  (let* ((default-directory (file-name-as-directory (expand-file-name directory)))
         (terminal (or (seq-find (lambda (command) (executable-find (car command)))
                                 fscotto/terminal-commands)
                       (user-error "No supported terminal found: %s"
                                   (mapconcat #'car fscotto/terminal-commands ", "))))
         ;; An interactive shell reads ~/.bashrc, which completes PATH.
         (command (append (mapcar (lambda (arg) (if (eq arg 'dir) default-directory arg))
                                  terminal)
                          (list "bash" "-ic" (concat script "; exec bash")))))
    ;; Destination 0 detaches the terminal, so it outlives Emacs.
    (apply #'call-process (car command) nil 0 nil (cdr command))))

(defun fscotto/claude-new ()
  "Start a new Claude Code session for the current project in the terminal."
  (interactive)
  (fscotto/terminal-run (projectile-acquire-root) "claude"))

(defun fscotto/claude-continue ()
  "Resume the last Claude Code session of the current project in the terminal.
Start a new session when the project has none."
  (interactive)
  (fscotto/terminal-run (projectile-acquire-root) "claude --continue || claude"))

(provide 'misc/vcs)
