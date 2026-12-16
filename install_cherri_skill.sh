#!/bin/bash
# Installs (or updates) the official Cherri agent skill and the cherrilang.org docs it reads.
# Cherri (the `cherri` CLI, from install_brew.sh) compiles .cherri source to Apple Shortcuts.
# - Skill: https://github.com/electrikmilk/cherri-skill  -> ~/.claude/skills/cherri
# - Docs:  https://github.com/electrikmilk/cherrilang.org -> ~/git/electrikmilk/cherrilang.org
#   (the skill asks for the docs path once and remembers it)

echo "Setting up the Cherri agent skill..."

# Clones a repo, or fast-forwards an existing clone.
clone_or_update() {
	local url="$1" dir="$2"
	if [[ -d "${dir}/.git" ]]; then
		git -C "${dir}" pull --ff-only --quiet && echo "✓ Updated ${dir}"
	elif [[ -e "${dir}" ]]; then
		echo "✗ ${dir} exists but is not a git clone; skipped." >&2
	else
		mkdir -p "$(dirname "${dir}")" &&
			git clone --quiet "${url}" "${dir}" && echo "✓ Cloned ${url} to ${dir}"
	fi
}

clone_or_update https://github.com/electrikmilk/cherri-skill "${HOME}/.claude/skills/cherri"
clone_or_update https://github.com/electrikmilk/cherrilang.org "${HOME}/git/electrikmilk/cherrilang.org"
