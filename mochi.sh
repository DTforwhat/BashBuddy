#!/usr/bin/env bash
# BashBuddy | Mochi, a kitten for Bash 4.2+
# Source this file to add the pet. Run it as a script for one-off actions.
if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 2) )); then
    printf '%s\n' 'BashBuddy needs Bash 4.2 or newer.' >&2
    return 1 2>/dev/null || exit 1
fi

# Use only builtins, even on a read-only or minimal SSH host. The journal is
# private to the user and never contains shell commands or terminal output.
__bb_file=${BASHBUDDY_FILE:-${HOME:-}/.bashbuddy-mochi-v1}
__bb_seen=0
__bb_last=0
__bb_frame=0
__bb_mode=${__bb_mode:-inline}
__bb_prefix=${__bb_prefix-}

__bb_clock() {
    printf -v __bb_now '%(%s)T' -1
}

# Accept the six integers from the original Mochi save. Never source save data.
__bb_seed() {
    local at f e b p n extra num
    IFS=' ' read -r at f e b p n extra <<< "$1"
    [[ -z $extra ]] || return 1
    for num in "$at" "$f" "$e" "$b" "$p" "$n"; do
        [[ $num =~ ^(0|[1-9][0-9]{0,9})$ ]] || return 1
    done
    (( f <= 100 && e <= 100 && b <= 100 && n <= 1 )) || return 1
    __bb_at=$at __bb_f=$f __bb_e=$e __bb_bond=$b __bb_pat=$p __bb_nap=$n
    __bb_event=idle
}

# Derive current values without applying offline time twice.
__bb_preview() {
    local now=$1 rate=120 period=30
    (( now < __bb_at )) && now=$__bb_at
    (( __bb_nap )) && rate=5
    __bb_food=$((__bb_f - now/600 + __bb_at/600))
    __bb_energy=$((__bb_e + now/rate - __bb_at/rate))
    (( __bb_food < 0 )) && __bb_food=0
    (( __bb_energy > 100 )) && __bb_energy=100
    (( __bb_bond >= 40 )) && period=22
    (( __bb_bond >= 80 )) && period=15
    __bb_ask=0
    if (( !__bb_nap && __bb_bond >= 12 && __bb_food >= 4 && __bb_energy >= 10 &&
          now % period < 4 && now - __bb_at > now % period && now - __bb_at >= 3 )); then
        __bb_ask=1
    fi
}

__bb_apply() {
    local at=$1 key=$2
    (( at < __bb_at )) && at=$__bb_at
    __bb_preview "$at"
    __bb_at=$at __bb_f=$__bb_food __bb_e=$__bb_energy
    case $key in
        pat)
            __bb_nap=0 __bb_event=purr
            if (( at - __bb_pat >= 60 )); then
                __bb_pat=$at __bb_bond=$((__bb_bond+3)) __bb_event=pat
            fi ;;
        feed)
            __bb_nap=0 __bb_event=full
            if (( __bb_f <= 85 )); then
                __bb_f=$((__bb_f+25)) __bb_bond=$((__bb_bond+5)) __bb_event=feed
            fi ;;
        five)
            __bb_nap=0
            if (( __bb_e < 10 )); then __bb_event=tired
            elif (( __bb_f < 4 )); then __bb_event=hungry
            else
                __bb_f=$((__bb_f-4)) __bb_e=$((__bb_e-10))
                __bb_bond=$((__bb_bond + (__bb_ask ? 8 : 4)))
                __bb_event=five
                (( __bb_ask )) && __bb_event=bonus
            fi ;;
        sleep) __bb_nap=1 __bb_event=sleep ;;
        wake)  __bb_nap=0 __bb_event=wake ;;
    esac
    (( __bb_f > 100 )) && __bb_f=100
    (( __bb_bond > 100 )) && __bb_bond=100
    return 0
}

__bb_sync() {
    local line stamp key extra
    local -a lines=()
    __bb_clock
    if [[ ! -e $__bb_file && ! -L $__bb_file ]]; then
        if (( __bb_seen || ! __bb_last )); then
            __bb_seen=0
            __bb_seed "$__bb_now 60 80 0 0 0"
            if [[ -z ${BASHBUDDY_FILE:-} && -f ${HOME:-}/.mochi-kitten/save ]]; then
                IFS= read -r line < "$HOME/.mochi-kitten/save" && __bb_seed "$line" || :
            fi
        fi
    else
        [[ -f $__bb_file && ! -L $__bb_file && -O $__bb_file && -r $__bb_file ]] || return 1
        mapfile -t -s "$__bb_seen" lines < "$__bb_file" || return 1
        for line in ${lines[@]+"${lines[@]}"}; do
            if (( __bb_seen == 0 )); then
                __bb_seed "$line" || return 1
            else
                IFS=' ' read -r stamp key extra <<< "$line"
                [[ -z $extra && $stamp =~ ^(0|[1-9][0-9]{0,9})$ &&
                   $key =~ ^(pat|feed|five|sleep|wake)$ ]] || return 1
                __bb_apply "$stamp" "$key"
            fi
            __bb_seen=$((__bb_seen+1))
        done
        (( __bb_seen > 0 )) || return 1
    fi
    __bb_preview "$__bb_now"
    __bb_last=$__bb_now
}

# Each care action is one small append. Concurrent local shells replay the same
# sequence, including cooldowns. No background writer and no save on shell exit.
__bb_record() {
    __bb_sync || return 1
    if [[ ! -e $__bb_file ]]; then
        (umask 077; set -C; printf '%s\n' "$__bb_at $__bb_f $__bb_e $__bb_bond $__bb_pat $__bb_nap" > "$__bb_file") 2>/dev/null ||
            [[ -f $__bb_file ]] || return 1
        __bb_sync || return 1
    fi
    [[ -f $__bb_file && ! -L $__bb_file && -O $__bb_file ]] || return 1
    printf '%s %s\n' "$__bb_now" "$1" >> "$__bb_file" || return 1
    __bb_sync
}

# The four swatches are tangerine, cream, ink and mint. A cell contains two
# pixels; empty halves use the terminal's own background, even in light themes.
declare -A __bb_cells=()
__bb_palette() {
    local a b cell
    local -A c=([o]=209 [w]=230 [k]=233 [t]=79)
    for a in . o w k t; do
        for b in . o w k t; do
            case "$a$b" in
                ..) cell=$'\e[0m ' ;;
                .?) printf -v cell '\e[0;38;5;%dm▄' "${c[$b]}" ;;
                ?.) printf -v cell '\e[0;38;5;%dm▀' "${c[$a]}" ;;
                *)  printf -v cell '\e[38;5;%d;48;5;%dm▀' "${c[$a]}" "${c[$b]}" ;;
            esac
            __bb_cells[$a$b]=$cell
        done
    done
}

__bb_pose() {
    local rc=${1:-0}
    __bb_pose_id=idle __bb_face='o.o' __bb_text='Just watching.'
    if (( __bb_bond >= 80 )); then __bb_text='My favorite human!'
    elif (( __bb_bond >= 40 )); then __bb_text='Right beside you.'
    elif (( __bb_bond >= 12 )); then __bb_text='What are we making?'
    fi
    if (( __bb_frame % 17 == 9 )); then __bb_face='-.-' __bb_pose_id=blink; fi
    if (( rc )); then __bb_face='o_o' __bb_pose_id=oops __bb_text="Exit $rc. Try again?"
    elif (( __bb_food < 20 )); then __bb_face=';.;' __bb_text='Got any tuna?'
    elif (( __bb_energy < 15 )); then __bb_face='-.-' __bb_pose_id=blink __bb_text='Nap time?'
    elif (( __bb_ask )); then __bb_face='^o^' __bb_pose_id=ask __bb_text='High five?'
    elif (( __bb_bond >= 40 && __bb_now%40 < 4 )); then
        __bb_face='^.^' __bb_pose_id=love __bb_text='Purrrrr...'
    fi
    if (( __bb_now - __bb_at < 3 )); then
        case $__bb_event in
            pat)   __bb_face='^.^' __bb_pose_id=love __bb_text='Head pats! Bond +3' ;;
            purr)  __bb_face='^.^' __bb_pose_id=love __bb_text='Purrrrr...' ;;
            feed)  __bb_face='^o^' __bb_pose_id=eat __bb_text='Tuna! Bond +5' ;;
            full)  __bb_text='Already full.' ;;
            five)  __bb_face='^o^' __bb_pose_id=five __bb_text='High five! Bond +4' ;;
            bonus) __bb_face='^o^' __bb_pose_id=five __bb_text='Perfect! Bond +8' ;;
            hungry) __bb_text='Snack first?' ;;
            tired) __bb_text='Too sleepy.' ;;
            wake)  __bb_face='^.^' __bb_pose_id=love __bb_text='Good morning!' ;;
        esac
    fi
    if (( __bb_nap )); then __bb_face='-.-' __bb_pose_id=sleep __bb_text='Zzz...'; fi
}

__bb_draw() {
    local x y key row height=12 width=18 offset=${1:-1} speed=3
    local -a body tail paw art
    local sky='..................' heart='..................'
    body=(
        '..o.......o..'
        '..oo.....oo..'
        '..ooooooooo..'
        '.ooooooooooo.'
        '.ookoooookoo.'
        'oookowwwokooo'
        'ooooowkwooooo'
        '.ootttwtttoo.'
        '.ooowwwwwooo.'
        '..ww.....ww..'
    )
    if (( __bb_frame%37 == 14 )); then body[0]='..........o..'; fi
    case $__bb_pose_id in
        sleep|blink)
            body[4]='.ooooooooooo.' body[5]='ookkkwwwkkkoo' speed=10 ;;
        love|five)
            body[5]='ookokwwwkokoo'
            sky='.......o.o........' heart='.......ooo........'
            body[0]='..o...o...o..' speed=2 ;;
        eat)
            if (( __bb_frame%2 )); then body[6]='ooooowwwooooo'; fi
            sky='......otttoo......' heart='.......tt.........' ;;
        oops) body[6]='ooooowwwooooo' ;;
    esac
    if [[ $__bb_pose_id == five || $__bb_pose_id == ask ]]; then
        paw=([5]='.ww.' [6]='woow' [7]='.ww.')
        body[9]='.........ww..'
    fi
    if (( (__bb_frame/speed)%2 )); then
        tail=([2]='..w' '.ww' '.oo' '..o' '.oo' 'oo.')
    else
        tail=([2]='ww.' 'ww.' '.oo' '.oo' 'oo.' 'o..')
    fi
    for ((y=0; y<10; y++)); do
        if [[ -n ${paw[y]-} ]]; then
            body[y]="${paw[y]}${body[y]:2}"
        else
            body[y]="..${body[y]}"
        fi
        body[y]+="${tail[y]:-...}"
    done
    art=("$sky" "$heart" "${body[@]}")
    # A three-row version keeps the side prompt small. The terminal may
    # animate the cream tip itself using SGR 5, with no competing writer.
    if [[ ${2-} == side ]]; then
        width=12 height=6
        art=('.o.....o..w.' '.ooooooo..o.' 'ookoookoo.o.' 'ooowkwooooo.' '.ootwtoo....' '.ww...ww....')
        case $__bb_pose_id in
            sleep|blink) art[2]='okkkokkko.o.'; art[0]='.o.....o....' ;;
            ask|five) art[3]='wwowkwooooo.'; art[4]='wootwtoo....' ;;
            love|eat) art[2]='okokokoko.o.' ;;
            oops) art[3]='ooowwwooooo.' ;;
        esac
    fi
    [[ -n ${__bb_cells[oo]-} ]] || __bb_palette
    for ((y=0; y<height; y+=2)); do
        row=
        for ((x=0; x<width; x++)); do
            key=${art[y]:x:1}${art[y+1]:x:1}
            if [[ ${2-} == side && ${BASHBUDDY_TAIL:-on} == on && $key == wo ]] && (( y==0 && x==10 )); then
                row+=
        done
        printf '\e[%dG%s\e[0m\r\n' "$offset" "$row"
    done
}

__bb_color_ok() {
    [[ -z ${NO_COLOR:-} && ${TERM:-dumb} != dumb &&
       ${LC_ALL:-${LC_CTYPE:-${LANG:-}}} == *[Uu][Tt][Ff]*8* ]]
}

__bb_details() {
    printf 'Mochi   Bond %d   Food %d   Energy %d\n%s\n' \
        "$__bb_bond" "$__bb_food" "$__bb_energy" "$__bb_text"
}

# This foreground interaction is the only mode that reads input.
# It leaves the primary screen and cursor mode alone and never starts a job.
__bb_visit() (
    local key cmd first=1 rc
    [[ -t 0 && -t 1 ]] && __bb_color_ok || {
        printf '%s\n' 'Visit needs an interactive UTF-8 color terminal.' >&2
        exit 1
    }
    while :; do
        if (( ${COLUMNS:-80} < 42 || ${LINES:-24} < 12 )); then
            printf '%s\n' 'Visit needs 42 columns and 12 rows.' >&2
            exit 1
        fi
        __bb_clock
        if (( __bb_last != __bb_now )); then __bb_sync || exit 1; fi
        __bb_pose
        if (( first )); then first=0; else printf '\r\e[9A'; fi
        __bb_draw 11
        printf '\e[K  Bond %3d     Food %3d     Energy %3d\r\n' "$__bb_bond" "$__bb_food" "$__bb_energy"
        printf '\e[K  %s\r\n\e[K  [P]et [F]eed [H]i-five [S]leep [Q]uit\r\n' "$__bb_text"
        __bb_frame=$((__bb_frame+1))
        if IFS= read -rsn1 -t 0.2 key; then
            case $key in
                q|Q) exit 0 ;;
                p|P) cmd=pat ;;
                f|F) cmd=feed ;;
                h|H) cmd=five ;;
                s|S) if (( __bb_nap )); then cmd=wake; else cmd=sleep; fi ;;
                *) continue ;;
            esac
            __bb_record "$cmd" || exit 1
        else
            rc=$?
            (( rc > 128 )) || exit 0
        fi
    done
)

# Only render between commands. Never draw over a line being edited.
__bb_strip() {
    if [[ -n $__bb_prefix && ${PS1-} == "$__bb_prefix"* ]]; then
        PS1=${PS1#"$__bb_prefix"}
    fi
    __bb_prefix=
}

__bb_prompt() {
    local rc=$? cols=${COLUMNS:-80}
    __bb_strip
    [[ $- == *i* && -t 1 && ${TERM:-dumb} != dumb && $__bb_mode != off ]] || return 0
    __bb_sync || return 0
    __bb_frame=$((__bb_frame+1))
    __bb_pose "$rc"
    if [[ $__bb_mode == side ]] && (( cols >= 42 && ${LINES:-24} >= 16 )); then
        # A fresh line protects command output without a trailing newline.
        printf '\r\n'
        if __bb_color_ok; then
            __bb_draw "$((cols-13))" side
        else
            printf '\e[%dG(=%s=)\r\n' "$((cols-9))" "$__bb_face"
        fi
        return 0
    fi
    # Only literal, fixed-width faces go into PS1. Readline must know which
    # characters are printable; wrap just the color escapes in \[ and \].
    if (( cols < 28 )); then return 0; fi
    if __bb_color_ok; then
        __bb_prefix='\[\e[38;5;209m\]▟'"$__bb_face"'▙'
        # The terminal, never a background process, may blink the tip.
        if [[ ${BASHBUDDY_TAIL:-on} == on ]] && (( !__bb_nap )); then
            __bb_prefix+='\[\e[5m\]~'
        fi
        __bb_prefix+='\[\e[0m\] '
    else
        __bb_prefix="(=$__bb_face=) "
    fi
    PS1=$__bb_prefix${PS1-}
}

# Preserve string hooks on Bash 4.x and array hooks on Bash 5.1+.
__bb_unhook() {
    local k
    __bb_strip
    if [[ $(declare -p PROMPT_COMMAND 2>/dev/null) == 'declare -a '* ]]; then
        for k in "${!PROMPT_COMMAND[@]}"; do
            if [[ ${PROMPT_COMMAND[k]} == __bb_prompt ]]; then
                unset 'PROMPT_COMMAND[k]'
            fi
        done
    elif [[ ${PROMPT_COMMAND-} == __bb_prompt ]]; then
        PROMPT_COMMAND=
    elif [[ ${PROMPT_COMMAND-} == *$'\n'__bb_prompt ]]; then
        PROMPT_COMMAND=${PROMPT_COMMAND%$'\n'__bb_prompt}
    fi
    __bb_mode=off
}

__bb_enable() {
    [[ $- == *i* ]] || { printf '%s\n' 'Source mochi.sh in an interactive Bash shell first.' >&2; return 1; }
    __bb_unhook
    if [[ $(declare -p PROMPT_COMMAND 2>/dev/null) == 'declare -a '* ]]; then
        PROMPT_COMMAND+=(__bb_prompt)
    elif [[ -n ${PROMPT_COMMAND-} ]]; then
        PROMPT_COMMAND+=$'\n'__bb_prompt
    else
        PROMPT_COMMAND=__bb_prompt
    fi
    __bb_mode=$1
}

function bashbuddy {
    local cmd=${1:-status}
    case $cmd in
        off) __bb_unhook; return ;;
        inline|on) __bb_enable inline; return ;;
        side) __bb_enable side; return ;;
        help|-h|--help)
            printf '%s\n' 'bashbuddy inline | side | off' \
                'bashbuddy status | show | play' \
                'bashbuddy pet | feed | five | sleep | wake'
            return ;;
        pet|p|pat) cmd=pat ;;
        f) cmd=feed ;;
        h|highfive) cmd=five ;;
        status|show|play|feed|five|sleep|wake) ;;
        *) printf '%s\n' 'Try: bashbuddy help' >&2; return 2 ;;
    esac
    case $cmd in
        show|status|play) __bb_sync ;;
        *) __bb_record "$cmd" ;;
    esac || { printf 'Mochi cannot use the save file: %s\n' "$__bb_file" >&2; return 1; }
    __bb_pose
    if [[ $cmd == play ]]; then __bb_visit; return; fi
    if [[ $cmd == show && -t 1 ]] && __bb_color_ok && (( ${COLUMNS:-80} >= 20 )); then
        __bb_draw 1
    fi
    if [[ $cmd == show || $cmd == status ]]; then
        __bb_details
    else
        printf '(=%s=) %s\n' "$__bb_face" "$__bb_text"
    fi
}

# A user's old mochi alias or function wins. bashbuddy is always available.
if ! declare -F mochi >/dev/null; then
    function mochi { bashbuddy "$@"; }
fi

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    bashbuddy "$@"
elif [[ $- == *i* && -t 1 && ${TERM:-dumb} != dumb ]]; then
    case ${BASHBUDDY_MODE:-$__bb_mode} in
        off) __bb_unhook ;;
        side) __bb_enable side ;;
        *) __bb_enable inline ;;
    esac
fi
\e[5;38;5;230;48;5;209m▀\e[25m'
            else
                row+=${__bb_cells[$key]}
            fi
        done
        printf '\e[%dG%s\e[0m\r\n' "$offset" "$row"
    done
}

__bb_color_ok() {
    [[ -z ${NO_COLOR:-} && ${TERM:-dumb} != dumb &&
       ${LC_ALL:-${LC_CTYPE:-${LANG:-}}} == *[Uu][Tt][Ff]*8* ]]
}

__bb_details() {
    printf 'Mochi   Bond %d   Food %d   Energy %d\n%s\n' \
        "$__bb_bond" "$__bb_food" "$__bb_energy" "$__bb_text"
}

# This foreground interaction is the only mode that reads input.
# It leaves the primary screen and cursor mode alone and never starts a job.
__bb_visit() (
    local key cmd first=1 rc
    [[ -t 0 && -t 1 ]] && __bb_color_ok || {
        printf '%s\n' 'Visit needs an interactive UTF-8 color terminal.' >&2
        exit 1
    }
    while :; do
        if (( ${COLUMNS:-80} < 42 || ${LINES:-24} < 12 )); then
            printf '%s\n' 'Visit needs 42 columns and 12 rows.' >&2
            exit 1
        fi
        __bb_clock
        if (( __bb_last != __bb_now )); then __bb_sync || exit 1; fi
        __bb_pose
        if (( first )); then first=0; else printf '\r\e[9A'; fi
        __bb_draw 11
        printf '\e[K  Bond %3d     Food %3d     Energy %3d\r\n' "$__bb_bond" "$__bb_food" "$__bb_energy"
        printf '\e[K  %s\r\n\e[K  [P]et [F]eed [H]i-five [S]leep [Q]uit\r\n' "$__bb_text"
        __bb_frame=$((__bb_frame+1))
        if IFS= read -rsn1 -t 0.2 key; then
            case $key in
                q|Q) exit 0 ;;
                p|P) cmd=pat ;;
                f|F) cmd=feed ;;
                h|H) cmd=five ;;
                s|S) if (( __bb_nap )); then cmd=wake; else cmd=sleep; fi ;;
                *) continue ;;
            esac
            __bb_record "$cmd" || exit 1
        else
            rc=$?
            (( rc > 128 )) || exit 0
        fi
    done
)

# Only render between commands. Never draw over a line being edited.
__bb_strip() {
    if [[ -n $__bb_prefix && ${PS1-} == "$__bb_prefix"* ]]; then
        PS1=${PS1#"$__bb_prefix"}
    fi
    __bb_prefix=
}

__bb_prompt() {
    local rc=$? cols=${COLUMNS:-80}
    __bb_strip
    [[ $- == *i* && -t 1 && ${TERM:-dumb} != dumb && $__bb_mode != off ]] || return 0
    __bb_sync || return 0
    __bb_frame=$((__bb_frame+1))
    __bb_pose "$rc"
    if [[ $__bb_mode == side ]] && (( cols >= 42 && ${LINES:-24} >= 16 )); then
        # A fresh line protects command output without a trailing newline.
        printf '\r\n'
        if __bb_color_ok; then
            __bb_draw "$((cols-19))"
        else
            printf '\e[%dG(=%s=)\r\n' "$((cols-9))" "$__bb_face"
        fi
        return 0
    fi
    # Only literal, fixed-width faces go into PS1. Readline must know which
    # characters are printable; wrap just the color escapes in \[ and \].
    if (( cols < 28 )); then return 0; fi
    if __bb_color_ok; then
        __bb_prefix='\[\e[38;5;209m\]▟'"$__bb_face"'▙'
        # The terminal, never a background process, may blink the tip.
        if [[ ${BASHBUDDY_TAIL:-on} == on ]] && (( !__bb_nap )); then
            __bb_prefix+='\[\e[5m\]~'
        fi
        __bb_prefix+='\[\e[0m\] '
    else
        __bb_prefix="(=$__bb_face=) "
    fi
    PS1=$__bb_prefix${PS1-}
}

# Preserve string hooks on Bash 4.x and array hooks on Bash 5.1+.
__bb_unhook() {
    local k
    __bb_strip
    if [[ $(declare -p PROMPT_COMMAND 2>/dev/null) == 'declare -a '* ]]; then
        for k in "${!PROMPT_COMMAND[@]}"; do
            if [[ ${PROMPT_COMMAND[k]} == __bb_prompt ]]; then
                unset 'PROMPT_COMMAND[k]'
            fi
        done
    elif [[ ${PROMPT_COMMAND-} == __bb_prompt ]]; then
        PROMPT_COMMAND=
    elif [[ ${PROMPT_COMMAND-} == *$'\n'__bb_prompt ]]; then
        PROMPT_COMMAND=${PROMPT_COMMAND%$'\n'__bb_prompt}
    fi
    __bb_mode=off
}

__bb_enable() {
    [[ $- == *i* ]] || { printf '%s\n' 'Source mochi.sh in an interactive Bash shell first.' >&2; return 1; }
    __bb_unhook
    if [[ $(declare -p PROMPT_COMMAND 2>/dev/null) == 'declare -a '* ]]; then
        PROMPT_COMMAND+=(__bb_prompt)
    elif [[ -n ${PROMPT_COMMAND-} ]]; then
        PROMPT_COMMAND+=$'\n'__bb_prompt
    else
        PROMPT_COMMAND=__bb_prompt
    fi
    __bb_mode=$1
}

mochi() {
    local cmd=${1:-status}
    case $cmd in
        off) __bb_unhook; return ;;
        inline|on) __bb_enable inline; return ;;
        side) __bb_enable side; return ;;
        help|-h|--help)
            printf '%s\n' 'mochi inline | side | off' \
                'mochi status | show | play' \
                'mochi pet | feed | five | sleep | wake'
            return ;;
        pet|p|pat) cmd=pat ;;
        f) cmd=feed ;;
        h|highfive) cmd=five ;;
        status|show|play|feed|five|sleep|wake) ;;
        *) printf '%s\n' 'Try: mochi help' >&2; return 2 ;;
    esac
    case $cmd in
        show|status|play) __bb_sync ;;
        *) __bb_record "$cmd" ;;
    esac || { printf 'Mochi cannot use the save file: %s\n' "$__bb_file" >&2; return 1; }
    __bb_pose
    if [[ $cmd == play ]]; then __bb_visit; return; fi
    if [[ $cmd == show && -t 1 ]] && __bb_color_ok && (( ${COLUMNS:-80} >= 20 )); then
        __bb_draw 1
    fi
    if [[ $cmd == show || $cmd == status ]]; then
        __bb_details
    else
        printf '(=%s=) %s\n' "$__bb_face" "$__bb_text"
    fi
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    mochi "$@"
elif [[ $- == *i* && -t 1 && ${TERM:-dumb} != dumb ]]; then
    case ${BASHBUDDY_MODE:-$__bb_mode} in
        off) __bb_unhook ;;
        side) __bb_enable side ;;
        *) __bb_enable inline ;;
    esac
fi
