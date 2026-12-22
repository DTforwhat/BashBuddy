#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
export HOME
HOME=$(mktemp -d)
trap 'rm -rf -- "$HOME"' EXIT
export BASHBUDDY_FILE="$HOME/save"
source ./mochi.sh
# Sourcing a script should leave non-interactive shells alone.
[[ ! -e $BASHBUDDY_FILE && -z ${PROMPT_COMMAND-} ]]
now=1800000005
__bb_clock() { __bb_now=$now; }
mochi status
[[ $__bb_bond == 0 && ! -e $BASHBUDDY_FILE ]]
mochi pet
mochi pet
mochi feed
mochi five
[[ $__bb_food == 81 && $__bb_energy == 70 && $__bb_bond == 12 ]]
now=1800000030
mochi five
[[ $__bb_event == bonus && $__bb_bond == 20 ]]
mochi sleep
now=$((now+100))
mochi status
mochi status
[[ $__bb_energy == 80 && $__bb_nap == 1 ]]
mochi wake
now=$((now+86400))
mochi status
[[ $__bb_food == 0 && $__bb_energy == 100 && $__bb_bond == 20 ]]

# No external commands are necessary after the shell starts.
( PATH=/missing; mochi pet; mochi status; __bb_draw 1 >/dev/null )
mochi status
[[ $__bb_bond == 23 ]]
check_window() {
    local -a art
    local line
    __bb_windowsill
    [[ ${#art[@]} == 10 ]]
    for line in "${art[@]}"; do [[ $line =~ ^[.owk]{28}$ ]]; done
    # Regression checks for the two original missing cheek pixels.
    [[ ${art[8]:6:1} == o && ${art[8]:18:1} == o ]]
    # All expressions leave a row of fur above both resting paws.
    [[ ${art[7]:8:2} == oo && ${art[7]:15:2} == oo ]]
    [[ ${art[8]:15:2} == ww && ${art[9]:15:2} == ww ]]
    case $__bb_pose_id in
        ask|five) [[ ${art[8]:8:2} == oo && ${art[9]:8:2} == .. && ${art[6]:3:4} == woow ]] ;;
        *) [[ ${art[8]:8:2} == ww && ${art[9]:8:2} == ww ]] ;;
    esac
    if [[ $__bb_pose_id == sleep ]]; then
        [[ ${art[6]:6:13} == ookkkwwwkkkoo && ${art[7]:11:3} == wkw ]]
    fi
}
for mode in idle blink love sleep eat five ask oops; do
    __bb_pose_id=$mode
    for frame in 1 4 10 14; do
        __bb_frame=$frame
        check_window
        __bb_draw 1 side > "$HOME/frame"
        (( $(wc -l < "$HOME/frame") == 5 ))
        [[ $(<"$HOME/frame") != *'5;79m'* && $(<"$HOME/frame") != *'5;79;'* ]]
        __bb_draw 1 mini > "$HOME/frame"
        [[ $(<"$HOME/frame") != *'5;79m'* && $(<"$HOME/frame") != *'5;79;'* ]]
        (( $(wc -l < "$HOME/frame") == 3 ))
        __bb_portrait
        [[ ${art[9]} != *t* ]]
        __bb_draw 1 > "$HOME/frame"
        (( $(wc -l < "$HOME/frame") == 6 ))
    done
done

# Both prompt strings are temporary. Path contents only go through printf.
(
    __bb_pose_id=idle
    PS0='before\u'
    USER=friend
    PWD=$HOME/$'bad\n\033[2J$(false)\\w'
    for saved in 'first\nsecond' 'TEST> ' $'one\ntwo'; do
        PS1=$saved
        __bb_dock 78 >"$HOME/frame"
        [[ $PS1 != "$saved" && $PS1 != *'\n'* && $PS1 != *friend* ]]
        [[ $PS0 == *'before\u' ]]
        frame=$(<"$HOME/frame")
        [[ $frame == *friend* && $frame == *'~/bad??[2J$(false)\w'* ]]
        __bb_submitted=1
        __bb_strip
        [[ $PS1 == "$saved" && $PS0 == 'before\u' ]]
    done
    unset PS0
    PATH=/missing
    __bb_dock 42 >/dev/null
    __bb_strip 2>"$HOME/cancelled"
    [[ -z ${PS0+x} && -s $HOME/cancelled ]]
)

# Multiple shells must not collect the same pat twice.
export BASHBUDDY_FILE="$HOME/shared"
printf '%s\n' "$now 60 80 0 0 0" > "$BASHBUDDY_FILE"
pids=()
for i in {1..8}; do
    bash ./mochi.sh pet >/dev/null &
    pids+=("$!")
done
for id in "${pids[@]}"; do wait "$id"; done
(( $(wc -l < "$BASHBUDDY_FILE") == 9 ))
[[ $(bash ./mochi.sh status) == *'Bond 3 '* ]]
# Save data is never interpreted as shell code.
printf '%s\n' '5 $(touch bad) 2 3 4 5' > "$BASHBUDDY_FILE"
if bash ./mochi.sh status 2>/dev/null; then exit 1; fi
[[ ! -e bad ]]
unset BASHBUDDY_FILE
mkdir -p "$HOME/.mochi-kitten"
printf '%s\n' "$now 92 15 85 0 1" 'sleep' > "$HOME/.mochi-kitten/save"
[[ $(bash ./mochi.sh status) == *'Bond 85 '* ]]
echo 'All state and sprite checks passed.'
