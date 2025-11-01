export VISUAL=micro
export EDITOR=${VISUAL}
export LS_OPTIONS='-h --color=auto --group-directories-first'
alias ll="ls $LS_OPTIONS -la"
alias l="ls $LS_OPTIONS -l"

NORMAL="\[\e[0m\]"
RED="\[\e[1;31m\]"
GREEN="\[\e[1;32m\]"
if [ "$(id -u)" == "0" ]; then
	PS1="$RED\u$NORMAL:\w # "
else
	PS1="$GREEN$(id -u):$(id -g)$NORMAL:\w \$ "
fi

PATH=$PATH:/app/php/bin
HISTCONTROL=erasedups:ignoreboth
HISTIGNORE=_
[[ $- == *i* ]] && stty -ixon # to allow forward search for bash using ctrl-s, that is opposite to ctrl-r

eval "$(/app/php/bin/console completion bash)"
