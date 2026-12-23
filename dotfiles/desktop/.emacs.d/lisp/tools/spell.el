;;; spell.el --- Spell checking -*- lexical-binding: t; -*-

(require 'ispell)

(setq ispell-silently-savep t
      ispell-ignore-sentence-boundary t
      ispell-process-timeout 10)

(defconst fscotto/spell-dictionaries "it_IT,en_US"
  "Hunspell dictionaries checked together.")

(defun fscotto/spell-available-p ()
  "Return non-nil when hunspell and every configured dictionary are installed."
  (and (executable-find "hunspell")
       (zerop (call-process "hunspell" null-device nil nil "-d" fscotto/spell-dictionaries
                            "-l"))))

(when (fscotto/spell-available-p)
  (setq ispell-program-name "hunspell"
        ispell-really-hunspell t)
  (ispell-set-spellchecker-params)
  (ispell-hunspell-add-multi-dic fscotto/spell-dictionaries)
  (setq ispell-dictionary fscotto/spell-dictionaries))

(provide 'tools/spell)

;;; spell.el ends here
