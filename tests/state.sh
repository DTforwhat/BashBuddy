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
    [[ ${#art[@]} == 12 ]]
    for line in "${art[@]}"; do [[ $line =~ ^[.owkh]{13}$ ]]; done
    # One clear pixel row between the floating icon and the intact forehead.
    if [[ $__bb_pose_id == sleep ]]; then
        [[ ${art[4]:6:1} == w && ${art[5]:5:3} == ... && ${art[6]} == ..ooooooooo.. ]]
        [[ ${art[8]} == ookkkwwwkkkoo && ${art[9]:5:3} == wkw ]]
    else
        [[ ${art[4]:5:3} == ... && ${art[5]:3:8} == oooooooo ]]
        if [[ $__bb_pose_id == love || $__bb_pose_id == five ]]; then
            [[ ${art[1]:5:3} == h.h && ${art[2]:5:3} == hhh && ${art[3]:5:3} == .h. ]]
        else
            [[ ${art[1]:6:1} == w && ${art[2]:5:3} == www && ${art[3]:6:1} == w ]]
        fi
    fi
    # Both cheeks reach the edges. Keep fur between eyes and paws.
    [[ ${art[10]:0:1} == o && ${art[10]:12:1} == o ]]
    [[ ${art[9]:2:2} == oo && ${art[9]:9:2} == oo ]]
    [[ ${art[10]:9:2} == ww && ${art[11]:9:2} == ww ]]
    case $__bb_pose_id in
        ask|five) [[ ${art[10]:2:2} == oo && ${art[11]:2:2} == .. && ${art[6]:0:4} == woow ]] ;;
        *) [[ ${art[10]:2:2} == ww && ${art[11]:2:2} == ww ]] ;;
    esac
}
for mode in idle blink love sleep eat five ask oops; do
    __bb_pose_id=$mode
    for frame in 1 4 10 14; do
        __bb_frame=$frame
        check_window
        __bb_draw 1 side > "$HOME/frame"
        (( $(wc -l < "$HOME/frame") == 6 ))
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
