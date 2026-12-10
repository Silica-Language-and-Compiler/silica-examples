# cd.sh: makes the cd of this shell the one in Silica. For bash and zsh:
#
#   bash unix/cd/ci-setup.sh && silica build unix/cd
#   . unix/cd/cd.sh          # `unset -f cd` goes back
#
# The program finds the folder and checks that it can go there; only the shell can move itself,
# so `builtin cd` does the last step. SILICA_CD names another copy of the program.

_silica_cd_find() {
  local file
  if [ -n "${SILICA_CD:-}" ]; then
    file=$SILICA_CD
  else
    if [ -n "${ZSH_VERSION:-}" ]; then
      eval 'file=${funcfiletrace[1]%:*}'
    else
      file=${BASH_SOURCE[0]}
    fi
    case $file in */*) file=${file%/*} ;; *) file=. ;; esac
    file=$file/.silica-build/cd/cd
  fi
  case $file in /*) ;; *) file=$PWD/$file ;; esac
  # Without the program, the shell keeps the cd it has.
  if [ ! -x "$file" ]; then
    printf 'cd.sh: %s is missing; run: silica build unix/cd\n' "$file" >&2
    return 1
  fi
  _SILICA_CD=$file
}

if _silica_cd_find; then
  unset -f _silica_cd_find
  unalias cd 2>/dev/null || :

  function cd {
    local _cd_out _cd_to _cd_status=0 _cd_physical=
    # `set -P` makes -P bash's default.
    if [ -n "${BASH_VERSION:-}" ]; then
      case $- in *P*) _cd_physical=-P ;; esac
    fi
    # The program reads these variables, which need not be exported (CDPATH seldom is).
    _cd_out=$(
      if [ -n "${PWD+x}" ]; then export PWD; fi
      if [ -n "${OLDPWD+x}" ]; then export OLDPWD; fi
      if [ -n "${HOME+x}" ]; then export HOME; fi
      if [ -n "${CDPATH+x}" ]; then export CDPATH; fi
      exec "$_SILICA_CD" --shell ${_cd_physical:+"$_cd_physical"} "$@"
    ) || _cd_status=$?
    # What comes back is p (print the folder) or q (do not), the path, and an x: $( ) would
    # take a newline off the path's end. Errors have gone to standard error.
    case $_cd_out in
      [pq]/*x) ;;
      *) [ "$_cd_status" -ne 0 ] || _cd_status=1
         return "$_cd_status" ;;
    esac
    _cd_to=${_cd_out#?}
    _cd_to=${_cd_to%x}
    builtin cd -- "$_cd_to" || return
    case $_cd_out in p*) printf '%s\n' "$_cd_to" ;; esac
    return "$_cd_status"
  }
else
  unset -f _silica_cd_find
  return 1 2>/dev/null || :
fi
