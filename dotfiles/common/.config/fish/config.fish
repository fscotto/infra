# =========================
# fish config for the ecaas and cdp devcontainers
# =========================
# Based on the configuration formerly kept in fscotto/dotfiles (before a92e045).
# Aliases for optional tools are defined only when the tool is installed.

status is-interactive; or exit

set -g fish_greeting
set -gx VIRTUAL_ENV_DISABLE_PROMPT 1

# --- PATH
for dir in $HOME/.local/bin $HOME/bin
    if test -d $dir; and not contains -- $dir $PATH
        set -gx PATH $dir $PATH
    end
end

# --- ~/.bashrc.d is Bash code: evaluate it in Bash and import what it exports
if test -d $HOME/.bashrc.d; and command -q bash
    set -l loader 'for f in "$HOME"/.bashrc.d/*.sh; do [ -r "$f" ] && . "$f"; done >/dev/null 2>&1; env -0'
    for entry in (bash -c $loader | string split0)
        set -l name (string split -f 1 -m 1 = -- $entry)
        string match -qr '^[A-Za-z_][A-Za-z0-9_]*$' -- $name; or continue
        contains -- $name _ PWD OLDPWD SHLVL; and continue
        set -gx $name "$(string replace -r '(?s)^[^=]*=' '' -- $entry)"
    end
end

# --- fzf: Catppuccin Frappe (key bindings come from conf.d/fzf.fish)
set -gx FZF_DEFAULT_COMMAND 'fd --type f'
set -gx FZF_DEFAULT_OPTS '--cycle --layout=reverse --border --height=90% --preview-window=wrap --marker="*"' \
    '--color=bg+:#414559,bg:#303446,spinner:#f2d5cf,hl:#e78284' \
    '--color=fg:#c6d0f5,header:#e78284,info:#ca9ee6,pointer:#f2d5cf' \
    '--color=marker:#f2d5cf,fg+:#c6d0f5,prompt:#ca9ee6,hl+:#e78284'

# --- prompt and smarter cd
if command -q starship
    starship init fish | source
end

if command -q zoxide
    zoxide init fish | source
end

# =========================
# !! and !$ (https://github.com/oh-my-fish/plugin-bang-bang)
# =========================

function __history_previous_command
    switch (commandline -t)
        case '!'
            commandline -t $history[1]
            commandline -f repaint
        case '*'
            commandline -i !
    end
end

function __history_previous_command_arguments
    switch (commandline -t)
        case '!'
            commandline -t ''
            commandline -f history-token-search-backward
        case '*'
            commandline -i '$'
    end
end

if test "$fish_key_bindings" = fish_vi_key_bindings
    bind -M insert ! __history_previous_command
    bind -M insert '$' __history_previous_command_arguments
else
    bind ! __history_previous_command
    bind '$' __history_previous_command_arguments
end

# =========================
# Aliases
# =========================

if command -q eza
    alias ls 'eza --color=always --group-directories-first --icons'
    alias la 'eza -a --color=always --group-directories-first --icons'
    alias ll 'eza -l --color=always --group-directories-first --icons'
    alias lt 'eza -aT --color=always --group-directories-first --icons'
    alias l. 'eza -ald --color=always --group-directories-first --icons .*'
else
    alias la 'ls -lah'
    alias ll 'ls -lh'
end
alias l ls

if command -q bat
    alias cat 'bat --style header --style snip --style changes --pager never'
end

if command -q duf
    alias df duf
else
    alias df 'df -h'
end
alias du 'du -h'

if command -q ugrep
    alias grep 'ugrep --color=auto'
    alias egrep 'ugrep -E --color=auto'
    alias fgrep 'ugrep -F --color=auto'
else
    alias grep 'grep --color=auto'
end

alias .. 'cd ..'
alias ... 'cd ../..'
alias .... 'cd ../../..'
alias ..... 'cd ../../../..'
alias ...... 'cd ../../../../..'
alias cls clear
alias dir 'dir --color=auto'
alias vdir 'vdir --color=auto'
alias psmem 'ps auxf | sort -nr -k 4'
alias psmem10 'ps auxf | sort -nr -k 4 | head -10'
alias tarnow 'tar -acf '
alias untar 'tar -zxvf '

alias cp 'cp -i'
alias mv 'mv -i'
alias rm 'rm -i'

# Git
alias g='git'
alias ga='git add'
alias gb='git branch'
alias gc='git commit'
alias gca='git commit -a'
alias gco='git checkout'
alias gd='git diff'
alias gl='git pull'
alias gp='git push'
alias gs='git status -sb'
alias glog='git log --oneline --decorate --graph -20'

# =========================
# Helpers
# =========================

function history
    builtin history --show-time='%F %T ' $argv
end

function backup --argument-names filename --description 'Copy a file to <file>.bak'
    command cp -- $filename $filename.bak
end

function copy --description 'Copy files, or a directory recursively'
    if test (count $argv) -eq 2; and test -d "$argv[1]"
        command cp -r -- (string trim --right --chars=/ -- $argv[1]) $argv[2]
    else
        command cp $argv
    end
end

function paths --description 'Print PATH one entry per line'
    printf '%s\n' $PATH
end

function mkcd --description 'Create a directory and enter it'
    test (count $argv) -eq 1; or return 1
    mkdir -p -- $argv[1]; and cd -- $argv[1]
end

function extract --description 'Extract an archive by extension'
    if test (count $argv) -ne 1
        echo 'usage: extract <archive>' >&2
        return 1
    end
    if not test -f $argv[1]
        echo "extract: file not found: $argv[1]" >&2
        return 1
    end

    switch $argv[1]
        case '*.tar.bz2' '*.tbz2'
            tar xjf $argv[1]
        case '*.tar.gz' '*.tgz'
            tar xzf $argv[1]
        case '*.tar.xz' '*.txz'
            tar xJf $argv[1]
        case '*.tar'
            tar xf $argv[1]
        case '*.bz2'
            bunzip2 $argv[1]
        case '*.gz'
            gunzip $argv[1]
        case '*.xz'
            unxz $argv[1]
        case '*.zip'
            unzip $argv[1]
        case '*.7z'
            7z x $argv[1]
        case '*'
            echo "extract: unsupported archive: $argv[1]" >&2
            return 1
    end
end
