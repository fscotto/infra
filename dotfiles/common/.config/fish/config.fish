# =========================
# Portable fish config
# =========================
# Interactive counterpart of ~/.bashrc: keep aliases, prompt and helpers aligned.

status is-interactive; or exit

set -g fish_greeting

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

# =========================
# Aliases
# =========================

alias l='ls'
alias ll='ls -lh'
alias la='ls -lah'
alias ..='cd ..'
alias ...='cd ../..'
alias cls='clear'

alias cp='cp -i'
alias mv='mv -i'
alias rm='rm -i'
alias df='df -h'
alias du='du -h'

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
# Prompt
# =========================

function __prompt_git
    command -q git; or return 0
    set -l branch (command git symbolic-ref --quiet --short HEAD 2>/dev/null)
    or set branch (command git rev-parse --short HEAD 2>/dev/null)
    or return 0

    set -l flags
    command git diff --no-ext-diff --quiet 2>/dev/null; or set -a flags '*'
    command git diff --cached --no-ext-diff --quiet 2>/dev/null; or set -a flags '+'
    test -n "$(command git ls-files --others --exclude-standard 2>/dev/null)"; and set -a flags '?'

    set_color ff005f
    printf ' <%s' $branch
    if set -q flags[1]
        set_color 585858
        printf ':'
        set_color ff5f87
        printf '%s' (string join '' $flags)
    end
    printf '>'
    set_color normal
end

function __prompt_container
    set -l marker
    if test -f /run/.containerenv
        set marker ctr
    else if test -f /.dockerenv
        set marker docker
    else if set -q container[1]
        set marker $container
    end

    test -n "$marker"; or return 0
    set_color ff8700
    printf ' [%s]' $marker
    set_color normal
end

function fish_prompt
    set -l last_status $status

    set_color --bold white
    printf '%s' $USER
    set_color normal
    if set -q SSH_CONNECTION; or set -q SSH_CLIENT
        set_color 585858
        printf '@'
        set_color bcbcbc
        printf '%s' (prompt_hostname)
    end
    set_color 585858
    printf ':'
    set_color --bold brcyan
    printf '%s' (prompt_pwd --dir-length 0)
    set_color normal

    if set -q VIRTUAL_ENV
        set_color d787ff
        printf ' (%s)' (path basename $VIRTUAL_ENV)
        set_color normal
    end
    __prompt_container
    __prompt_git

    test $last_status -eq 0; and set_color 00ff00; or set_color ff0000
    fish_is_root_user; and printf ' # '; or printf ' › '
    set_color normal
end

# The virtualenv is already part of the prompt.
set -gx VIRTUAL_ENV_DISABLE_PROMPT 1

# =========================
# fzf and zoxide
# =========================

if command -q fzf
    set -l fzf_opts \
        --layout=reverse --border=rounded --height=40% --info=inline \
        "--prompt='› '" "--pointer='›'" "--marker='✓'" "--separator='─'" "--scrollbar='│'" \
        --color=bg:#000000,bg+:#000000,gutter:#000000 \
        --color=fg:#d7d7d7,fg+:#ffffff,hl:#55ff55,hl+:#55ff55 \
        --color=prompt:#55ff55,pointer:#5555ff,marker:#ffff55,spinner:#5555ff \
        --color=info:#808080,header:#808080,border:#303030
    # A nested shell inherits the options already set.
    string match -q '*--layout=reverse*' -- "$FZF_DEFAULT_OPTS"
    or set -gx FZF_DEFAULT_OPTS (string trim -- "$FZF_DEFAULT_OPTS $fzf_opts")

    # Ctrl-R history, Ctrl-T files, Alt-C directories (fzf 0.48 or newer).
    fzf --fish 2>/dev/null | source
end

if command -q zoxide
    zoxide init fish | source
end

# =========================
# Helpers
# =========================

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
