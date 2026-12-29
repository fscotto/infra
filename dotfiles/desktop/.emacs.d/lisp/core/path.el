;;; path.el --- Program lookup -*- lexical-binding: t; -*-

;; A desktop session does not read ~/.bashrc, so Emacs may miss the programs
;; installed in the home directory.
(dolist (dir '("~/.local/bin" "~/.cargo/bin"))
  (let ((dir (expand-file-name dir)))
    (when (and (file-directory-p dir)
               (not (member dir exec-path)))
      (add-to-list 'exec-path dir)
      (setenv "PATH" (concat dir path-separator (getenv "PATH"))))))

(provide 'core/path)

;;; path.el ends here
