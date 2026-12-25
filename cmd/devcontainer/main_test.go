package main

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
)

func setup(t *testing.T) (string, string) {
	t.Helper()
	root := t.TempDir()
	home, project := filepath.Join(root, "host home"), filepath.Join(root, "project with spaces")
	for _, path := range []string{home, project} {
		if err := os.MkdirAll(path, 0755); err != nil {
			t.Fatal(err)
		}
	}
	return home, project
}
func read(t *testing.T, path string) string {
	t.Helper()
	b, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	return string(b)
}
func put(t *testing.T, path, content string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(content), 0600); err != nil {
		t.Fatal(err)
	}
}

type vscodeCustomizations struct {
	Customizations struct {
		Vscode struct {
			Extensions []string `json:"extensions"`
		} `json:"vscode"`
	} `json:"customizations"`
}

func extensionsOf(t *testing.T, target string) []string {
	t.Helper()
	var config vscodeCustomizations
	if err := json.Unmarshal([]byte(read(t, filepath.Join(target, "devcontainer.json"))), &config); err != nil {
		t.Fatal(err)
	}
	return config.Customizations.Vscode.Extensions
}

func TestProfiles(t *testing.T) {
	for name := range profiles {
		t.Run(name, func(t *testing.T) {
			home, project := setup(t)
			target, err := generate(project, name, home, nil, nil, false, false)
			if err != nil {
				t.Fatal(err)
			}
			var config map[string]any
			if err := json.Unmarshal([]byte(read(t, filepath.Join(target, "devcontainer.json"))), &config); err != nil {
				t.Fatal(err)
			}
			if config["containerEnv"].(map[string]any)["HOME"] != home {
				t.Fatal("wrong home")
			}
			if _, ok := config["postCreateCommand"]; ok {
				t.Fatal("unexpected agent install")
			}
			want := append([]string{}, profiles[name].Extensions...)
			slices.Sort(want)
			if got := extensionsOf(t, target); !slices.Equal(got, want) {
				t.Fatalf("wrong extensions: %v", got)
			}
			dockerfile := read(t, filepath.Join(target, "Dockerfile"))
			if !strings.HasPrefix(dockerfile, "FROM "+profiles[name].Image+"\n") || !strings.HasSuffix(dockerfile, "USER vscode\n") {
				t.Fatal("wrong Dockerfile")
			}
			if !strings.Contains(dockerfile, "dnf -y --setopt=install_weak_deps=False install") || strings.Contains(dockerfile, "apt-get") || strings.Contains(dockerfile, "python -m pip") {
				t.Fatal("packages must come from dnf, not apt or system pip")
			}
			if !strings.Contains(dockerfile, "useradd --create-home --shell /bin/bash vscode") || !strings.Contains(dockerfile, "NOPASSWD:ALL") {
				t.Fatal("the vscode user with passwordless sudo must be provisioned")
			}
			hasShfmtDownload := strings.Contains(dockerfile, "https://github.com/mvdan/sh/releases/download/")
			if name == "infra" && !hasShfmtDownload {
				t.Fatal("the infra profile must install the checksum-pinned shfmt release")
			}
			if name != "infra" && hasShfmtDownload {
				t.Fatal("the shfmt install must stay limited to the infra profile")
			}
		})
	}
}
func TestCopilotDisabled(t *testing.T) {
	home, project := setup(t)
	target, err := generate(project, "go", home, nil, []string{"GitHub.copilot", "github.copilot-chat", "github.remotehub"}, false, false)
	if err != nil {
		t.Fatal(err)
	}
	var config map[string]any
	if err := json.Unmarshal([]byte(read(t, filepath.Join(target, "devcontainer.json"))), &config); err != nil {
		t.Fatal(err)
	}
	vscode := config["customizations"].(map[string]any)["vscode"].(map[string]any)
	if vscode["settings"].(map[string]any)["chat.disableAIFeatures"] != true {
		t.Fatal("the built-in chat must be disabled")
	}
	got := extensionsOf(t, target)
	if !slices.Contains(got, "github.remotehub") || slices.ContainsFunc(got, func(id string) bool { return strings.HasPrefix(strings.ToLower(id), "github.copilot") }) {
		t.Fatalf("wrong extensions: %v", got)
	}
}
func TestLanguageToolchains(t *testing.T) {
	home, project := setup(t)
	python, err := generate(project, "python", home, nil, nil, false, false)
	if err != nil {
		t.Fatal(err)
	}
	dockerfile := read(t, filepath.Join(python, "Dockerfile"))
	if !strings.Contains(dockerfile, "python3 -m venv /opt/python-tools") || !strings.Contains(dockerfile, "pip install --no-cache-dir uv ruff ty") {
		t.Fatal("python tooling must install into the dedicated venv")
	}
	target, err := generate(project, "infra", home, nil, nil, true, false)
	if err != nil {
		t.Fatal(err)
	}
	dockerfile = read(t, filepath.Join(target, "Dockerfile"))
	if !strings.Contains(dockerfile, "ansible-core ansible-lint yamllint shellcheck") || strings.Contains(dockerfile, "pip install") {
		t.Fatal("the infra repository tooling must stay in the dnf install")
	}
	lines := strings.Split(dockerfile, "\n")
	for i := 0; i+1 < len(lines); i++ {
		if strings.Contains(lines[i], "install_weak_deps") &&
			slices.Contains(strings.Fields(lines[i+1]), "shfmt") {
			t.Fatal("shfmt has no Fedora package and must not go through dnf")
		}
	}
	shfmtAsset := "https://github.com/mvdan/sh/releases/download/" + shfmtVersion + "/shfmt_" + shfmtVersion + "_linux_${shfmt_arch}"
	if !strings.Contains(dockerfile, shfmtAsset) ||
		!strings.Contains(dockerfile, shfmtAmd64SHA) ||
		!strings.Contains(dockerfile, shfmtArm64SHA) ||
		!strings.Contains(dockerfile, "| sha256sum --check -") {
		t.Fatal("shfmt must be the checksum-pinned upstream release")
	}
	target, err = generate(project, "hugo", home, nil, nil, true, false)
	if err != nil {
		t.Fatal(err)
	}
	dockerfile = read(t, filepath.Join(target, "Dockerfile"))
	if !strings.Contains(dockerfile, "hugo golang nodejs npm") || !strings.Contains(dockerfile, "npm install --global --no-audit --no-fund sass") {
		t.Fatal("hugo tooling must come from the distro with the Dart Sass CLI")
	}
	target, err = generate(project, "c-cpp", home, nil, nil, true, false)
	if err != nil {
		t.Fatal(err)
	}
	dockerfile = read(t, filepath.Join(target, "Dockerfile"))
	if !strings.Contains(dockerfile, "gcc gcc-c++ make clang clangd cmake gdb valgrind ctags cscope") || strings.Contains(dockerfile, "universal-ctags") {
		t.Fatal("the c-cpp toolchain must use Fedora package names")
	}
}
func TestSharedConfig(t *testing.T) {
	home, project := setup(t)
	put(t, filepath.Join(home, ".codex/auth.json"), "secret-value")
	put(t, filepath.Join(home, ".gitconfig"), "[user]\nname = Test\n")
	target, err := generate(project, "python", home, []string{"codex"}, nil, false, false)
	if err != nil {
		t.Fatal(err)
	}
	configText := read(t, filepath.Join(target, "devcontainer.json"))
	dockerfile := read(t, filepath.Join(target, "Dockerfile"))
	if strings.Contains(configText+dockerfile, "secret-value") {
		t.Fatal("credential leaked")
	}
	var config struct {
		Mounts            []mount
		PostCreateCommand string
	}
	if err := json.Unmarshal([]byte(configText), &config); err != nil {
		t.Fatal(err)
	}
	foundGit, foundAgent := false, false
	for _, m := range config.Mounts {
		if m.Target == "/run/host-gitconfig" {
			foundGit = m.ReadOnly
		}
		if m.Target == filepath.Join(home, ".codex") {
			foundAgent = !m.ReadOnly
		}
	}
	if !foundGit || !foundAgent || !strings.Contains(dockerfile, "include.path /run/host-gitconfig") {
		t.Fatal("incorrect sharing")
	}
	if !strings.Contains(config.PostCreateCommand, "@openai/codex") || !strings.Contains(dockerfile, "COPY --from=node /usr/local/bin/node") {
		t.Fatal("missing CLI install or embedded Node")
	}
	if !slices.Contains(extensionsOf(t, target), "openai.chatgpt") {
		t.Fatal("agent VS Code extension missing")
	}
}
func TestBashConfigMounts(t *testing.T) {
	home, project := setup(t)
	put(t, filepath.Join(home, ".bashrc"), "# bash config")
	put(t, filepath.Join(home, ".bashrc.aliases"), "# aliases")
	if err := os.MkdirAll(filepath.Join(home, ".bashrc.d"), 0755); err != nil {
		t.Fatal(err)
	}
	target, err := generate(project, "go", home, nil, nil, false, false)
	if err != nil {
		t.Fatal(err)
	}
	var config struct {
		Mounts []mount
	}
	if err := json.Unmarshal([]byte(read(t, filepath.Join(target, "devcontainer.json"))), &config); err != nil {
		t.Fatal(err)
	}
	found := map[string]bool{}
	for _, m := range config.Mounts {
		if !m.ReadOnly {
			continue
		}
		for _, path := range []string{".bashrc", ".bashrc.aliases", ".bashrc.d"} {
			if m.Target == filepath.Join(home, path) {
				found[path] = true
			}
		}
	}
	if len(found) != 3 {
		t.Fatalf("missing read-only Bash configuration mounts: %v", found)
	}
	emptyHome, emptyProject := setup(t)
	target, err = generate(emptyProject, "go", emptyHome, nil, nil, false, false)
	if err != nil {
		t.Fatal(err)
	}
	config = struct {
		Mounts []mount
	}{}
	if err := json.Unmarshal([]byte(read(t, filepath.Join(target, "devcontainer.json"))), &config); err != nil {
		t.Fatal(err)
	}
	for _, m := range config.Mounts {
		if strings.Contains(m.Target, ".bashrc") {
			t.Fatalf("mounted an absent Bash configuration file: %s", m.Target)
		}
	}
}
func TestAgentAndLocalExtensions(t *testing.T) {
	home, project := setup(t)
	put(t, filepath.Join(home, ".cline/state/config"), "")
	put(t, filepath.Join(home, ".agents/AGENTS.md"), "")
	local := []string{"github.remotehub", "SAOUDRIZWAN.claude-dev", "ms-vscode.cpptools"}
	target, err := generate(project, "python", home, []string{"cline"}, local, false, false)
	if err != nil {
		t.Fatal(err)
	}
	want := []string{"ms-python.python", "charliermarsh.ruff", "saoudrizwan.claude-dev", "github.remotehub", "ms-vscode.cpptools"}
	slices.Sort(want)
	if got := extensionsOf(t, target); !slices.Equal(got, want) {
		t.Fatalf("extensions mismatch: %v", got)
	}
}
func TestAgentsShipNpmInsideSudoPath(t *testing.T) {
	for name := range profiles {
		t.Run(name, func(t *testing.T) {
			home, project := setup(t)
			put(t, filepath.Join(home, ".cline/state/config"), "")
			put(t, filepath.Join(home, ".agents/AGENTS.md"), "")
			target, err := generate(project, name, home, []string{"cline"}, nil, false, false)
			if err != nil {
				t.Fatal(err)
			}
			var config map[string]any
			if err := json.Unmarshal([]byte(read(t, filepath.Join(target, "devcontainer.json"))), &config); err != nil {
				t.Fatal(err)
			}
			if _, hasFeature := config["features"]; hasFeature {
				t.Fatal("the nvm-based node feature breaks the sudo npm postCreateCommand")
			}
			post, _ := config["postCreateCommand"].(string)
			if !strings.Contains(post, "sudo npm install") {
				t.Fatalf("missing npm agent install: %q", post)
			}
			dockerfile := read(t, filepath.Join(target, "Dockerfile"))
			if !strings.HasPrefix(dockerfile, "FROM docker.io/library/node:22-bookworm-slim AS node\n") ||
				!strings.Contains(dockerfile, "COPY --from=node /usr/local/bin/node /usr/local/bin/node") ||
				!strings.Contains(dockerfile, "ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm") {
				t.Fatal("npm must be reachable inside sudo's secure_path")
			}
		})
	}
}
func TestNeovimSupport(t *testing.T) {
	home, project := setup(t)
	// Without --nvim the generated container must not mention Neovim.
	target, err := generate(project, "go", home, nil, nil, false, false)
	if err != nil {
		t.Fatal(err)
	}
	if strings.Contains(read(t, filepath.Join(target, "Dockerfile")), "neovim") {
		t.Fatal("installed Neovim without --nvim")
	}
	var config struct {
		Mounts       []mount
		ContainerEnv map[string]string `json:"containerEnv"`
	}
	if err := json.Unmarshal([]byte(read(t, filepath.Join(target, "devcontainer.json"))), &config); err != nil {
		t.Fatal(err)
	}
	if _, ok := config.ContainerEnv["DEVCONTAINER"]; ok {
		t.Fatal("marked a container that has no Neovim support")
	}
	// Absent host trees are skipped, so generation never creates root-owned
	// directories inside the host home.
	target, err = generate(project, "go", home, nil, nil, true, true)
	if err != nil {
		t.Fatal(err)
	}
	config.Mounts = nil
	if err := json.Unmarshal([]byte(read(t, filepath.Join(target, "devcontainer.json"))), &config); err != nil {
		t.Fatal(err)
	}
	if len(config.Mounts) != 0 {
		t.Fatalf("mounted absent Neovim host trees: %v", config.Mounts)
	}
	// With the host trees in place every tree is mounted once and only the
	// configuration is read-only.
	for _, item := range nvimTrees {
		if err := os.MkdirAll(filepath.Join(home, item.path), 0755); err != nil {
			t.Fatal(err)
		}
	}
	target, err = generate(project, "go", home, nil, nil, true, true)
	if err != nil {
		t.Fatal(err)
	}
	if dockerfile := read(t, filepath.Join(target, "Dockerfile")); !strings.Contains(dockerfile, nvimPackages) {
		t.Fatalf("missing Neovim packages: %s", dockerfile)
	}
	// :DCNvim hands the command to tmux as soon as TMUX_PANE is inherited, so the
	// resident container needs the binary, not only the environment variable.
	if dockerfile := read(t, filepath.Join(target, "Dockerfile")); !strings.Contains(dockerfile, " tmux") {
		t.Fatal("--nvim must install tmux for the resident Neovim workflow")
	}
	config.Mounts, config.ContainerEnv = nil, nil
	if err := json.Unmarshal([]byte(read(t, filepath.Join(target, "devcontainer.json"))), &config); err != nil {
		t.Fatal(err)
	}
	if config.ContainerEnv["DEVCONTAINER"] != "1" {
		t.Fatal("container not marked for the Neovim configuration")
	}
	seen := map[string]bool{}
	for _, m := range config.Mounts {
		for _, item := range nvimTrees {
			if m.Target != filepath.Join(home, item.dest) {
				continue
			}
			seen[item.dest] = true
			if m.ReadOnly != item.readonly {
				t.Fatalf("wrong readOnly for %s", item.dest)
			}
			if want := "${localEnv:HOME}/" + item.path; m.Source != want {
				t.Fatalf("wrong source %q for %s", m.Source, item.dest)
			}
		}
	}
	if len(seen) != len(nvimTrees) {
		t.Fatalf("missing Neovim mounts: %v", seen)
	}
}

func TestOverwriteAndSymlinks(t *testing.T) {
	home, project := setup(t)
	target, err := generate(project, "go", home, nil, nil, false, false)
	if err != nil {
		t.Fatal(err)
	}
	before := read(t, filepath.Join(target, "Dockerfile"))
	if _, err := generate(project, "rust", home, nil, nil, false, false); err == nil {
		t.Fatal("overwrote existing configuration")
	}
	path := filepath.Join(target, "devcontainer.json")
	if err := os.Remove(path); err != nil {
		t.Fatal(err)
	}
	victim := filepath.Join(home, "victim")
	put(t, victim, "keep")
	if err := os.Symlink(victim, path); err != nil {
		t.Fatal(err)
	}
	if _, err := generate(project, "rust", home, nil, nil, true, false); err == nil {
		t.Fatal("accepted symlink")
	}
	if read(t, victim) != "keep" || read(t, filepath.Join(target, "Dockerfile")) != before {
		t.Fatal("changed files before rejecting symlink")
	}
}
func TestInvalidInputs(t *testing.T) {
	for _, kind := range []string{"agent", "language", "missing-directory", "home", "target-symlink"} {
		t.Run(kind, func(t *testing.T) {
			home, project := setup(t)
			language := "go"
			var selected []string
			switch kind {
			case "agent":
				selected = []string{"codex"}
			case "language":
				language = "unknown"
			case "missing-directory":
				project = filepath.Join(project, "missing")
			case "home":
				home = "/"
			case "target-symlink":
				if err := os.Symlink(home, filepath.Join(project, ".devcontainer")); err != nil {
					t.Fatal(err)
				}
			}
			if _, err := generate(project, language, home, selected, nil, true, false); err == nil {
				t.Fatal("invalid input accepted")
			}
			if exists(filepath.Join(project, ".devcontainer/Dockerfile")) {
				t.Fatal("wrote invalid configuration")
			}
		})
	}
}
func TestAgentSelection(t *testing.T) {
	home, _ := setup(t)
	put(t, filepath.Join(home, ".codex/config.toml"), "")
	got, err := selectAgents("auto", home)
	if err != nil || strings.Join(got, ",") != "codex" {
		t.Fatalf("auto: %v %v", got, err)
	}
	got, err = selectAgents("codex,codex", home)
	if err != nil || len(got) != 1 {
		t.Fatal("duplicate agents")
	}
	if _, err := selectAgents("invalid", home); err == nil {
		t.Fatal("unknown agent accepted")
	}
}
func TestCLI(t *testing.T) {
	for _, first := range []bool{true, false} {
		t.Run(map[bool]string{true: "project-first", false: "flags-first"}[first], func(t *testing.T) {
			home, project := setup(t)
			args := []string{"--language", "go", "--agents", "none", project}
			if first {
				args = []string{project, "--language", "go", "--agents", "none"}
			}
			var out bytes.Buffer
			if err := run(args, home, &out, &out); err != nil {
				t.Fatal(err)
			}
			if !strings.Contains(out.String(), "agents: none") {
				t.Fatal("missing output")
			}
		})
	}
}
func TestLocalExtensionDiscovery(t *testing.T) {
	bin := t.TempDir()
	script := filepath.Join(bin, "code")
	if err := os.WriteFile(script, []byte("#!/bin/sh\necho a.b\necho c.d\n"), 0755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", bin+string(os.PathListSeparator)+os.Getenv("PATH"))
	home, project := setup(t)
	var out bytes.Buffer
	if err := run([]string{project, "--language", "go", "--agents", "none"}, home, &out, &out); err != nil {
		t.Fatal(err)
	}
	want := []string{"a.b", "c.d", "golang.go"}
	slices.Sort(want)
	if got := extensionsOf(t, filepath.Join(project, ".devcontainer")); !slices.Equal(got, want) {
		t.Fatalf("extensions mismatch: %v", got)
	}
	if !strings.Contains(out.String(), "Included 2 local VS Code extensions.") {
		t.Fatal("missing local extensions summary")
	}
}
