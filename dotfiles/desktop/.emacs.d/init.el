;;; init.el --- Authoring configuration -*- lexical-binding: t; -*-

(message "Loading authoring configuration...")

(fscotto/load-modules
 'core/path
 'core/packages
 'core/ui
 'core/editor
 'core/keybindings
 'core/buffer
 'tools/spell
 'tools/completion
 'tools/devcontainer
 'lang/org
 'lang/rust
 'authoring
 'quality-of-life
 'misc/dashboard
 'misc/which-key
 'misc/vcs
 'misc/rss)

(message "Authoring configuration loaded")
