# shellcheck shell=bash
# Prints current branch in a VCS directory if it could be detected.

# Source lib to get the function get_tmux_pwd
# shellcheck source=lib/tmux_adapter.sh
source "${TMUX_POWERLINE_DIR_LIB}/tmux_adapter.sh"
# shellcheck source=lib/vcs_helper.sh
source "${TMUX_POWERLINE_DIR_LIB}/vcs_helper.sh"

TMUX_POWERLINE_SEG_VCS_BRANCH_MAX_LEN="${TMUX_POWERLINE_SEG_VCS_BRANCH_MAX_LEN:-24}"
TMUX_POWERLINE_SEG_VCS_BRANCH_TRUNCATE_SYMBOL="${TMUX_POWERLINE_SEG_VCS_BRANCH_TRUNCATE_SYMBOL:-…}"
TMUX_POWERLINE_SEG_VCS_BRANCH_DEFAULT_SYMBOL="${TMUX_POWERLINE_SEG_VCS_BRANCH_DEFAULT_SYMBOL:-}"
TMUX_POWERLINE_SEG_VCS_BRANCH_GIT_SYMBOL="${TMUX_POWERLINE_SEG_VCS_BRANCH_GIT_SYMBOL:-$TMUX_POWERLINE_SEG_VCS_BRANCH_DEFAULT_SYMBOL}"
TMUX_POWERLINE_SEG_VCS_BRANCH_GIT_SYMBOL_COLOUR="${TMUX_POWERLINE_SEG_VCS_BRANCH_GIT_SYMBOL_COLOUR:-5}"
TMUX_POWERLINE_SEG_VCS_BRANCH_HG_SYMBOL="${TMUX_POWERLINE_SEG_VCS_BRANCH_HG_SYMBOL:-$TMUX_POWERLINE_SEG_VCS_BRANCH_DEFAULT_SYMBOL}"
TMUX_POWERLINE_SEG_VCS_BRANCH_HG_SYMBOL_COLOUR="${TMUX_POWERLINE_SEG_VCS_BRANCH_HG_SYMBOL_COLOUR:-45}"
TMUX_POWERLINE_SEG_VCS_BRANCH_SVN_SYMBOL="${TMUX_POWERLINE_SEG_VCS_BRANCH_SVN_SYMBOL:-$TMUX_POWERLINE_SEG_VCS_BRANCH_DEFAULT_SYMBOL}"
TMUX_POWERLINE_SEG_VCS_BRANCH_SVN_SYMBOL_COLOUR="${TMUX_POWERLINE_SEG_VCS_BRANCH_SVN_SYMBOL_COLOUR:-220}"

generate_segmentrc() {
	read -r -d '' rccontents <<EORC
# Max length of the branch name.
export TMUX_POWERLINE_SEG_VCS_BRANCH_MAX_LEN="${TMUX_POWERLINE_SEG_VCS_BRANCH_MAX_LEN_DEFAULT}"
# Symbol when branch length exceeds max length
# export TMUX_POWERLINE_SEG_VCS_BRANCH_TRUNCATE_SYMBOL="${TMUX_POWERLINE_SEG_VCS_BRANCH_TRUNCATE_SYMBOL}"
# Default branch symbol
export TMUX_POWERLINE_SEG_VCS_BRANCH_DEFAULT_SYMBOL="${TMUX_POWERLINE_SEG_VCS_BRANCH_DEFAULT_SYMBOL}"
# Branch symbol for git repositories
# export TMUX_POWERLINE_SEG_VCS_BRANCH_GIT_SYMBOL="\${TMUX_POWERLINE_SEG_VCS_BRANCH_DEFAULT_SYMBOL}"
# Branch symbol for hg/mercurial repositories
# export TMUX_POWERLINE_SEG_VCS_BRANCH_HG_SYMBOL="\${TMUX_POWERLINE_SEG_VCS_BRANCH_DEFAULT_SYMBOL}"
# Branch symbol for SVN repositories
# export TMUX_POWERLINE_SEG_VCS_BRANCH_SVN_SYMBOL="\${TMUX_POWERLINE_SEG_VCS_BRANCH_DEFAULT_SYMBOL}"
# Branch symbol colour for git repositories
export TMUX_POWERLINE_SEG_VCS_BRANCH_GIT_SYMBOL_COLOUR="${TMUX_POWERLINE_SEG_VCS_BRANCH_GIT_SYMBOL_COLOUR}"
# Branch symbol colour for hg/mercurial repositories
export TMUX_POWERLINE_SEG_VCS_BRANCH_HG_SYMBOL_COLOUR="${TMUX_POWERLINE_SEG_VCS_BRANCH_HG_SYMBOL_COLOUR}"
# Branch symbol colour for SVN repositories
export TMUX_POWERLINE_SEG_VCS_BRANCH_SVN_SYMBOL_COLOUR="${TMUX_POWERLINE_SEG_VCS_BRANCH_SVN_SYMBOL_COLOUR}"
EORC
	echo "$rccontents"
}

run_segment() {
	local branch

	{
		read -r vcs_type
		read -r vcs_rootpath
	} < <(tp_get_vcs_type_and_root_path)
	tmux_path=$(tp_get_tmux_cwd)
	cd "$tmux_path" || return

	if [ "$vcs_type" = "git" ] && { [ -e "${vcs_rootpath}/.git" ] || git rev-parse --git-dir >/dev/null 2>&1; }; then
		branch=$(__parse_git_branch "$vcs_rootpath")
	elif [ "$vcs_type" = "hg" ] && hg root >/dev/null 2>&1; then
		branch=$(__parse_hg_branch "$vcs_rootpath")
	elif [ "$vcs_type" = "svn" ] && svn info >/dev/null 2>&1; then
		branch=$(__parse_svn_branch "$vcs_rootpath")
	else
		branch="#[fg=${TMUX_POWERLINE_CUR_SEGMENT_FG}]"
	fi

	if [ -n "$branch" ]; then
		echo "${branch}"
	fi
	return 0
}

__is_github_origin() {
	local git_dir="$1"
	local remote_url line in_origin=0
	if [ -n "$git_dir" ] && [ -r "${git_dir}/config" ]; then
		while IFS= read -r line; do
			case "$line" in
				'[remote "origin"]') in_origin=1 ;;
				'['*) in_origin=0 ;;
				*url*=*)
					if [ "$in_origin" -eq 1 ]; then
						[[ "$line" == *"github.com"* ]] && return 0
						return 1
					fi
					;;
			esac
		done < "${git_dir}/config"
		return 1
	fi
	remote_url=$(git config --get remote.origin.url 2>/dev/null)
	if [[ "$remote_url" =~ "github.com" ]]; then
		return 0
	fi
	return 1
}

# Show git branch.
__parse_git_branch() {
	local rootpath="$1"
	local git_dir=""
	local head=""
	local branch=""
	local icon

	if [ -n "$rootpath" ] && [ -d "${rootpath}/.git" ]; then
		git_dir="${rootpath}/.git"
	elif [ -n "$rootpath" ] && [ -f "${rootpath}/.git" ]; then
		IFS= read -r head < "${rootpath}/.git"
		if [[ "$head" == "gitdir: "* ]]; then
			git_dir="${head#gitdir: }"
			[[ "$git_dir" != /* ]] && git_dir="${rootpath}/${git_dir}"
		fi
	fi

	if [ -z "$git_dir" ]; then
		# Fallback if rootpath was not provided or non-standard.
		if ! git_dir=$(git rev-parse --git-dir 2>/dev/null); then
			return
		fi
	fi

	local config_dir="$git_dir"
	if [ -f "${git_dir}/commondir" ]; then
		local common
		IFS= read -r common < "${git_dir}/commondir"
		if [[ "$common" == /* ]]; then
			config_dir="$common"
		else
			config_dir="${git_dir}/${common}"
		fi
	fi

	if __is_github_origin "$config_dir"; then
		icon=""
	else
		icon=""
	fi

	if [ -r "${git_dir}/HEAD" ]; then
		IFS= read -r head < "${git_dir}/HEAD"
		if [[ "$head" == "ref: refs/heads/"* ]]; then
			branch="${head#ref: refs/heads/}"
		elif [[ "$head" == "ref: "* ]]; then
			branch="${head#ref: }"
		elif [ -n "$head" ]; then
			branch=":${head:0:7}"
		fi
	elif ! branch=$(git symbolic-ref HEAD 2>/dev/null); then
		# attempt to get short-sha-name
		if ! branch=":$(git rev-parse --short HEAD 2>/dev/null)"; then
			branch=""
		fi
	fi

	# Clean off unnecessary information.
	branch=${branch#refs\/heads\/}
	branch=$(__truncate_branch_name "$branch")

	if [ -n "$branch" ]; then
		echo -n "#[fg=colour${TMUX_POWERLINE_SEG_VCS_BRANCH_GIT_SYMBOL_COLOUR}]${icon} #[fg=${TMUX_POWERLINE_CUR_SEGMENT_FG}]${branch}"
	else
		echo -n "#[fg=colour${TMUX_POWERLINE_SEG_VCS_BRANCH_GIT_SYMBOL_COLOUR}]${icon}"
	fi
}

# Show SVN branch.
__parse_svn_branch() {
	local rootpath
	local svn_info
	local branch

	rootpath="$1"

	svn_info=$(svn info "$rootpath" 2>/dev/null)
	if [ -z "${svn_info}" ]; then
		return
	fi

	while read -r line; do
		[[ "$line" =~ ^URL: ]] && branch=${line##*/}
	done < <(echo "$svn_info")

	[ -z "$branch" ] && return

	branch=$(__truncate_branch_name "$branch")
	echo "#[fg=colour${TMUX_POWERLINE_SEG_VCS_BRANCH_SVN_SYMBOL_COLOUR}]${TMUX_POWERLINE_SEG_VCS_BRANCH_SVN_SYMBOL} #[fg=${TMUX_POWERLINE_CUR_SEGMENT_FG}]${branch}"
}

# Show hg/mercurial branch.
__parse_hg_branch() {
	local branch

	if ! summary=$(hg summary); then
		return
	fi

	while read -r line; do
		[[ "$line" =~ ^branch: ]] && branch=${line#*: } && break
	done < <(echo "$summary")

	[ -z "$branch" ] && return

	branch=$(__truncate_branch_name "$branch")
	echo "#[fg=colour${TMUX_POWERLINE_SEG_VCS_BRANCH_HG_SYMBOL_COLOUR}]${TMUX_POWERLINE_SEG_VCS_BRANCH_HG_SYMBOL} #[fg=${TMUX_POWERLINE_CUR_SEGMENT_FG}]${branch}"
}

# Ensure max branch length
__truncate_branch_name() {
	local trunc_symbol
	local branch

	trunc_symbol="$TMUX_POWERLINE_SEG_VCS_BRANCH_TRUNCATE_SYMBOL"
	branch="$1"

	# ensure branch name length is less than defined max lenght
	if [ "${#branch}" -gt "$TMUX_POWERLINE_SEG_VCS_BRANCH_MAX_LEN" ]; then
		branch=${branch:0:$((TMUX_POWERLINE_SEG_VCS_BRANCH_MAX_LEN - ${#trunc_symbol}))}
		# append trunc_symbol
		branch="${branch}${trunc_symbol}"
	fi

	echo -n "$branch"
}
