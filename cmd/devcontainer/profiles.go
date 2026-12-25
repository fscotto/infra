package main

// fedoraImage pins the release family of the Fedora base image shared by every
// profile; the language toolchains follow the repositories of that release.
const fedoraImage = "registry.fedoraproject.org/fedora:45"

// basePackages lists the dnf packages installed in every generated container,
// independent of the selected language profile. git-delta comes from the
// Fedora repositories; sudo backs the npm postCreateCommand.
const basePackages = "bash-completion ca-certificates curl fzf git git-delta git-lfs gnupg2 less openssh-clients procps-ng ripgrep sudo zoxide"

// Fedora ships no shfmt package, so the infra profile installs the upstream
// mvdan/sh release binary instead, checksum-pinned per architecture exactly
// like the other non-repository tools. Update the version and both digests
// together from https://github.com/mvdan/sh/releases.
const (
	shfmtVersion  = "v3.15.0"
	shfmtAmd64SHA = "f2492d84c0608cccadabf7b1f94f0b669352f17c5d19ecac5f1418b6835f5e41"
	shfmtArm64SHA = "80d76b688845a088c186a33842ab92678de473535e8c4a52a8777d0c69bd435a"
)

// nvimPackages backs the opt-in Neovim/LazyVim setup for the resident model,
// where Neovim runs inside the container. LazyVim needs ripgrep (already in
// basePackages), fd and a C compiler for parser builds; Mason needs git and
// unzip; lazygit backs the Git UI and Node serves npm-based language servers.
const nvimPackages = "neovim fd-find gcc make unzip lazygit nodejs npm tmux"

var profiles = map[string]profile{
	"c-cpp":  {Image: fedoraImage, Packages: "gcc gcc-c++ make clang clangd cmake gdb valgrind ctags cscope", Extensions: []string{"ms-vscode.cpptools", "ms-vscode.cmake-tools"}},
	"go":     {Image: fedoraImage, Packages: "golang", Extensions: []string{"golang.go"}},
	"rust":   {Image: fedoraImage, Packages: "rust cargo clippy rustfmt", Extensions: []string{"rust-lang.rust-analyzer"}},
	"python": {Image: fedoraImage, Packages: "python3 python3-pip", Extensions: []string{"ms-python.python", "charliermarsh.ruff"}},
	"node":   {Image: fedoraImage, Packages: "nodejs npm", Extensions: []string{"esbenp.prettier-vscode"}},
	"java":   {Image: fedoraImage, Packages: "java-21-openjdk-devel maven", Extensions: []string{"vscjava.vscode-java-pack"}},
	"infra":  {Image: fedoraImage, Packages: "ansible-core ansible-lint yamllint shellcheck", Extensions: []string{"redhat.ansible", "redhat.vscode-yaml"}},
	"hugo":   {Image: fedoraImage, Packages: "hugo golang nodejs npm", Extensions: []string{"budparr.language-hugo-vscode", "bungcip.better-toml"}},
}
var agents = map[string]agent{
	"codex":    {Package: "@openai/codex", Extension: "openai.chatgpt", Paths: []string{".codex"}},
	"cline":    {Package: "cline", Extension: "saoudrizwan.claude-dev", Paths: []string{".cline", ".agents"}},
	"opencode": {Package: "opencode-ai", Extension: "sst-dev.opencode", Paths: []string{".config/opencode", ".local/share/opencode", ".local/state/opencode"}},
	"claude":   {Package: "@anthropic-ai/claude-code@2.1.312", Extension: "anthropic.claude-code", Paths: []string{".claude"}},
	"gemini":   {Package: "@google/gemini-cli", Extension: "Google.geminicodeassist", Paths: []string{".gemini"}},
}
