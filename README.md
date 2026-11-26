# aur-bump

Checks the AUR packages I maintain against upstream every 20 minutes, and
publishes a bump when there is a new release.

For each tracked package it fast-forwards the repo, asks
[nvchecker](https://github.com/lilydjwg/nvchecker) what the latest upstream
version is, and if the local `pkgver` is behind:

1. `pkgctl version upgrade` -- rewrite `pkgver`, reset `pkgrel` to 1
2. `updpkgsums` -- re-download sources and refresh the checksums
3. `makepkg --printsrcinfo > .SRCINFO`
4. commit `PKGBUILD` and `.SRCINFO`, with the upstream release notes as the
   body
5. push `master` to the AUR

## Requirements

Each tracked repo needs a `.nvchecker.toml` naming the upstream source, e.g.

```toml
[wofimoji]
source = "github"
github = "kenshaw/wofimoji"
use_latest_release = true
prefix = "v"
```

and a `user.email` git can resolve, since the commits are unattended. Identity
here comes from `~/.config/git/config`:

```
[includeIf "gitdir:~/src/"]
	path = ~/src/shell-config/config/git/id/me
```

so it only applies to repos under `~/src` -- none of the package repos set
`user.*` locally. Point `--root` somewhere outside `~/src` and every commit
fails with "Author identity unknown". The run checks for this per repo and
skips before downloading anything.

The commit body is the GitHub release notes for the new tag, verbatim. That is
what the upstream repos' own scheduled AUR workflows (e.g. `kenshaw/iv`'s
`aur.yml`) commit, so the AUR history reads the same whichever side publishes
first. The notes are fetched before anything in the repo changes. If the fetch
fails, or the release has no notes, the package fails the run and nothing is
committed or pushed; the next run tries again. A pushed bump with the wrong
body can only be fixed on the AUR with a force-push, so a late bump is the
better failure. A package whose nvchecker source is not GitHub (e.g.
`pam-ssh-agent`) has no notes to fetch, and gets a subject-only commit.

API calls use `GITHUB_TOKEN` if set, otherwise `gh auth token` (looked up on
`PATH`, then in `~/src/go/bin` and `~/go/bin`, since the user unit's `PATH` is
only `/usr/local/bin:/usr/bin`). Unauthenticated calls still work, but share a
60/hour limit per IP.

## Usage

```
aur-bump [-n|--dry-run] [--no-push] [-r|--root DIR] [-l|--list] [PKGBASE...]
```

`--dry-run` reports what is behind without changing anything. `--no-push`
bumps and commits but leaves the push to you. With no arguments every package
in the `REPOS` list at the top of the script is checked.

Note that a run always fast-forwards each repo first, including under
`--dry-run` -- otherwise a bump published from another machine reads as an
available update.

## Install

```sh
./install.sh
```

Installs the user units and enables the timer:

```sh
systemctl --user status aur-bump.timer
journalctl --user -u aur-bump.service -f
```

## Behaviour worth knowing

A package is **skipped** (reported, but the run still succeeds) when its
working tree is dirty, when it has no `.nvchecker.toml`, or when `master` will
not fast-forward. This is deliberate: a repo you are mid-edit on should never
be swept into an automated commit, and a permanently dirty repo should not
leave the unit stuck in a failed state.

A package **fails** the run when nvchecker errors, when the release notes
cannot be fetched, when the bump does not land
on the version nvchecker reported, or when the commit or push fails. Any failed
bump is reverted with `git checkout` so the next run starts clean; a failed
_push_ keeps the commit in place so it can be retried.

`pkgctl version upgrade` exits 1 whether or not it changed anything, so its
status is ignored and the resulting `pkgver` is checked instead.

Runs are serialised with `flock`, so a slow bump cannot overlap the next tick.
