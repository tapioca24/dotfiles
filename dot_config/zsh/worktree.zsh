# herdr の worktree 操作

#   create-worktree <branch> [base]
#       <repo>/.claude/worktrees/<branch> に作成して開く
#       base: 省略なら origin/HEAD、"." なら現在のブランチ
#       左に claude、右を上下 2 分割のレイアウト。<repo>/.notes を symlink する
function create-worktree() {
  local branch=$1 base=$2
  if [[ -z $branch ]]; then
    echo "usage: create-worktree <branch> [base]" >&2
    return 1
  fi

  local repo=$(git rev-parse --path-format=absolute --git-common-dir) || return 1
  repo=${repo:h}

  case $base in
    "") base=$(git -C "$repo" symbolic-ref --short refs/remotes/origin/HEAD) || return 1 ;;
    .)  base=$(git branch --show-current)
        [[ -n $base ]] || { echo "detached HEAD では base に . を使えません" >&2; return 1 } ;;
  esac

  local wt_path="$repo/.claude/worktrees/${branch//\//-}"
  local out
  out=$(herdr worktree create --cwd "$repo" --branch "$branch" --base "$base" \
    --path "$wt_path" --label "$branch" --focus) || return 1

  # 全 worktree 共通のメモ置き場
  mkdir -p "$repo/.notes"
  ln -sfn "$repo/.notes" "$wt_path/.notes"

  # 左: claude / 右: 上下 2 分割
  local left right
  left=$(jq -r '.result.root_pane.pane_id' <<<"$out")
  right=$(herdr pane split --pane "$left" --direction right --no-focus | jq -r '.result.pane.pane_id')
  herdr pane split --pane "$right" --direction down --no-focus >/dev/null
  herdr pane run "$left" claude >/dev/null
}

#   remove-worktree [path]
#       path 省略なら fzf で選択、"." なら現在の worktree を削除
function remove-worktree() {
  local wt_path=$1
  case $wt_path in
    .)  wt_path=$(git rev-parse --show-toplevel) || return 1 ;;
    "") wt_path=$(git worktree list --porcelain | awk '/^worktree /{print $2}' | tail -n +2 \
          | fzf --reverse --preview 'git -C {} log --oneline -10; echo; git -C {} status -sb') || return 1 ;;
  esac
  wt_path=${wt_path:A}

  # git worktree list の先頭は main worktree。誤って消さないよう弾く
  if [[ $wt_path == $(git worktree list --porcelain | awk '/^worktree /{print $2; exit}') ]]; then
    echo "main worktree は削除できません" >&2
    return 1
  fi

  local ws
  ws=$(herdr worktree list | jq -r --arg p "$wt_path" '.result.worktrees[] | select(.path == $p) | .open_workspace_id // empty')
  if [[ -n $ws ]]; then
    herdr worktree remove --workspace "$ws" >/dev/null
  else
    git worktree remove "$wt_path"
  fi
}
