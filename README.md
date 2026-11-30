# dotfiles

Managed with [chezmoi](https://chezmoi.io). zsh (antidote + oh-my-zsh plugins,
starship prompt), Ghostty, git, vim, mise (node/python), Homebrew packages and apps.

## New Mac

```sh
sh -c "$(curl -fsLS get.chezmoi.io)" -- -b ~/.local/bin init --apply smor
```

That one command, in order:

1. installs chezmoi into `~/.local/bin` and clones this repo;
2. asks for your git name and email (stored in `~/.config/chezmoi/chezmoi.toml`, not in the repo);
3. installs **Homebrew** if missing, which also installs the Xcode Command Line Tools
   (asks for your password once; needs an admin account);
4. writes the dotfiles and clones antidote (zsh plugin manager);
5. installs everything in `~/.Brewfile`: command-line tools and apps (`brew bundle`);
6. installs node/python with `mise install`, and the vim plugins.

Then, by hand:

- open a new terminal (Ghostty is installed by step 5);
- `gh auth login` (git pushes to GitHub use the gh login);
- sign in to the apps; App Store apps and work-managed apps aren't in the Brewfile.

Machine-specific shell settings go in `~/.zshrc_local` (not in this repo).

## Day to day

| Task | Command |
|---|---|
| Pull and apply changes from GitHub | `chezmoi update` |
| Edit a dotfile | `chezmoi edit ~/.zshrc` then `chezmoi apply` |
| See what would change | `chezmoi diff` |
| Add a Homebrew package or app | add it to `~/.Brewfile` (`chezmoi edit ~/.Brewfile`), then `chezmoi apply` |
| Installed by hand, not in the Brewfile | `brew bundle cleanup --global` (dry run) |
| Pin a node/python version in a project | `.nvmrc` / `.python-version`, or `mise use node@22` |

## Existing clone

If the repo is already cloned somewhere, `./install.sh` from inside it installs
chezmoi if needed and applies from that folder.

## Claude Code guard (your own repositories only)

chezmoi manages two files under `~/.claude`, and nothing else there:

- `~/.claude/settings.json` is not replaced. `dot_claude/modify_settings.json` adds one PreToolUse hook to
  whatever is already in it and keeps the rest. Running `chezmoi apply` again changes nothing. It adds no deny
  rule: a user-level rule would bind every project, including other people's (a rebase-only project needs
  force-pushes).
- `~/.claude/hooks/repo-guard` (Python 3) acts only in **your** repositories: those whose origin is on
  github.com/&lt;your login&gt;. The login is the one `chezmoi init` asks for (stored as `git config github.user`), or
  else the one `gh` is signed in with. `GUARD_OWNERS="me my-org"` adds owners. With no login, it does nothing.
  Everywhere else it allows everything, so other projects keep their own rules.

  In your repositories it blocks `--no-verify`, changing `core.hooksPath`, force-push, pushing to main, merging a
  PR and ruleset changes, and writing to `.githooks/` or `.claude/settings*.json`. When the session starts inside
  one of your repositories, it also stops it from writing to, or committing in, another checkout under `~/dev`
  (`GUARD_DEV` to change it). It blocks in every permission mode, auto included.

  It finds the repository from what each call touches (the file an edit writes; a command's folder, its `cd` and
  `git -C`, a `repos/<owner>/` or `-R <owner>/` it names), not from where the session started. So it also holds
  in a session started above several checkouts, like a Claude Code cloud session, where no repository's own
  `.claude/settings.json` is read. `bash tests/repo-guard.sh` checks both cases on throwaway checkouts.

On a machine set up before the guard existed, run `chezmoi init` once to be asked for the GitHub login, then
`chezmoi apply`. Leave the answer empty to keep the guard off.

The rules a repository follows, its deny rules (`.claude/settings.json`) and its git hooks live in that
repository (for smor's, from [smor/.github](https://github.com/smor/.github)). The dotfiles set up the machine; they
don't overlap.

Check it after `chezmoi apply`, from one of your repositories:

```sh
cd ~/dev/<your repo>
echo '{"tool_name":"Bash","tool_input":{"command":"git push origin main"},"cwd":"'"$PWD"'"}' \
  | CLAUDE_PROJECT_DIR="$PWD" ~/.claude/hooks/repo-guard; echo "exit $?"    # the refusal, exit 2
```

### In Claude Code cloud sessions

A cloud session starts in the folder that holds the checkouts, so it reads no repository's `.claude/settings.json`,
and no repository's session-start hook turns its git hooks on. The cloud environment's setup script (Settings,
Cloud environment, Setup script) does both: it runs `git config core.hooksPath .githooks` in each checkout that has
a `.githooks/` folder, downloads `repo-guard` from this repository's main branch to `~/.claude/hooks/`, and adds it
as a PreToolUse hook to `~/.claude/settings.json` with `GUARD_OWNERS=<your login>` in front of the command (a cloud
machine has no `github.user`).
