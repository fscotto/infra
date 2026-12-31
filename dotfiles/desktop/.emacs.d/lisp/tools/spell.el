;;; spell.el --- Spell checking -*- lexical-binding: t; -*-

(require 'ispell)

(setq ispell-silently-savep t
      ispell-ignore-sentence-boundary t
      ispell-process-timeout 10)

(defconst fscotto/spell-dictionaries "it_IT,en_US"
  "Hunspell dictionaries checked together.")

(defconst fscotto/spell-home-dictionaries (expand-file-name "~/.local/share/hunspell")
  "Dictionaries installed in the home, searched together with those of the system.")

(when (and (file-directory-p fscotto/spell-home-dictionaries)
           (not (getenv "DICPATH")))
  (setenv "DICPATH" fscotto/spell-home-dictionaries))

(defun fscotto/spell-available-p ()
  "Return non-nil when hunspell and every configured dictionary are installed."
  (and (executable-find "hunspell")
       (zerop (call-process "hunspell" null-device nil nil "-d" fscotto/spell-dictionaries
                            "-l"))))

;; Hunspell derives its default dictionary from the locale, and Emacs signals an
;; error during startup when that lookup fails (for example with LANG unset).
(unless (getenv "DICTIONARY")
  (setenv "DICTIONARY" (car (split-string fscotto/spell-dictionaries ","))))

(when (fscotto/spell-available-p)
  (setq ispell-program-name "hunspell"
        ispell-really-hunspell t)
  (ispell-set-spellchecker-params)
  (ispell-hunspell-add-multi-dic fscotto/spell-dictionaries)
  (setq ispell-dictionary fscotto/spell-dictionaries))

(provide 'tools/spell)

;;; spell.el ends here
