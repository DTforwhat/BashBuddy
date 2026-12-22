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
__bb_has_ps0=$((BASH_VERSINFO[0] > 4 || BASH_VERSINFO[1] >= 4))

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

# Sprite builders write to the frame-local art array in __bb_draw.
__bb_portrait() {
    local y speed=3
    local -a body tail paw
    local sky='..................' heart='..................'
    body=(
        '..o.......o..'
        '..oo.....oo..'
        '..ooooooooo..'
        '.ooooooooooo.'
        '.ookoooookoo.'
        'oookowwwokooo'
        'ooooowkwooooo'
        '.oooowwwoooo.'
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
}

# Overlay a run of cells at zero-based (row, column).
__bb_ink() {
    local row=$1 col=$2 pixels=$3
    art[row]="${art[row]:0:col}$pixels${art[row]:col+${#pixels}}"
}

# Keep one row of orange fur between the eyes and the two-pixel paws.
__bb_windowsill() {
    local speed=3
    art=(
        '....w.......................'
        '...www..o.......o..ww.......'
        '....w...oo.....oo..ww.......'
        '........ooooooooo..oo.......'
        '.......ooooooooooo..oo......'
        '.......ookoooookoo..oo......'
        '......oookowwwokoooooo..w...'
        '......ooooowkwooooooo.......'
        '......oowwowwwowwoo.........'
        '........ww.....ww...........'
    )
    if (( __bb_frame%37 == 14 )); then __bb_ink 1 8 .; fi
    case $__bb_pose_id in
        blink)
            __bb_ink 5 6 .ooooooooooo.
            __bb_ink 6 6 ookkkwwwkkkoo ;;
        sleep)
            speed=10
            __bb_ink 0 3 ...
            __bb_ink 1 3 .w..............
            __bb_ink 2 3 .....o.......o..
            __bb_ink 3 6 ..oo.....oo..
            __bb_ink 4 6 ..ooooooooo..
            __bb_ink 5 6 .ooooooooooo.
            __bb_ink 6 6 ookkkwwwkkkoo ;;
        love|five)
            speed=2
            __bb_ink 0 3 o.o
            __bb_ink 1 3 ooo
            __bb_ink 2 3 .o.
            __bb_ink 6 6 ookokwwwkokoo ;;
        eat|oops)
            __bb_ink 7 11 www
            if [[ $__bb_pose_id == eat ]] && (( __bb_frame%2 )); then __bb_ink 8 11 wkw; fi ;;
    esac
    if [[ $__bb_pose_id == ask || $__bb_pose_id == five ]]; then
        __bb_ink 5 3 .ww.
        __bb_ink 6 3 woow
        __bb_ink 7 3 .wwo
        __bb_ink 8 8 oo
        __bb_ink 9 8 ..
    fi
    if (( (__bb_frame/speed)%2 )); then
        __bb_ink 1 19 ..w
        __bb_ink 2 19 .ww
        __bb_ink 3 19 .oo
        __bb_ink 4 19 ..o
    fi
}

__bb_draw() {
    local x y key row start=0 height=12 width=18 offset=${1:-1} mode=${2:-portrait}
    local -a art
    if [[ $mode == side || $mode == dock ]]; then
        width=28 height=10
        __bb_windowsill
        # Omit the three transparent columns on each side of the dock art.
        if [[ $mode == dock ]]; then start=3 width=25; fi
    elif [[ $mode == mini ]]; then
        width=12 height=6
        art=('.o.....o..w.' '.ooooooo..o.' 'ookoookoo.o.' 'ooowkwooooo.' '.oowwwoo....' '.ww...ww....')
        case $__bb_pose_id in
            sleep|blink) art[2]='okkkokkko.o.'; art[0]='.o.....o....' ;;
            ask|five) art[3]='wwowkwooooo.'; art[4]='woowwwoo....' ;;
            love|eat) art[2]='okokokoko.o.' ;;
            oops) art[3]='ooowwwooooo.' ;;
        esac
    else
        __bb_portrait
    fi
    [[ -n ${__bb_cells[oo]-} ]] || __bb_palette
    for ((y=0; y<height; y+=2)); do
        row=
        for ((x=start; x<width; x++)); do
            key=${art[y]:x:1}${art[y+1]:x:1}
            if [[ $mode == dock && $key == .. ]] && (( y == height-2 )); then
                row+=$'\e[0;38;5;79m─'
            elif [[ ( $mode == side || $mode == dock ) && ${BASHBUDDY_TAIL:-on} == on &&
                    $key == .w && $__bb_pose_id != sleep ]] && (( y==0 && (x==19 || x==21) )); then
                row+=$'\e[5;38;5;230;49m▄\e[25m'
            elif [[ $mode == mini && ${BASHBUDDY_TAIL:-on} == on && $key == wo ]] && (( y==0 && x==10 )); then
                row+=$'\e[5;38;5;230;48;5;209m▀\e[25m'
            else
                row+=${__bb_cells[$key]}
            fi
        done
        if [[ $mode == dock ]] && (( y == height-2 )); then
            __bb_header "$offset"
            printf '\e[%dG%s\e[0;38;5;79m──╮\e[0m\r\n' "$offset" "$row"
        else
            printf '\e[%dG%s\e[0m\r\n' "$offset" "$row"
        fi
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
    local key cmd first=1 rc rows=9
    [[ $__bb_mode == side || $__bb_mode == dock ]] && rows=8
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
        if (( first )); then first=0; else printf '\r\e[%dA' "$rows"; fi
        case $__bb_mode in
            side|dock) __bb_draw 7 side ;;
            *) __bb_draw 11 ;;
        esac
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

# Leave room for the clock and face even with a long or double-width path.
# Non-ASCII characters cost at most two cells. Never put path data in PS1.
__bb_fit() {
    local value=$1 budget=$2 side=$3 i char width used=0
    fitted=
    for ((i=0; i<${#value}; i++)); do
        if [[ $side == left ]]; then char=${value:i:1}
        else char=${value:${#value}-1-i:1}; fi
        [[ $char != [[:cntrl:]] ]] || char='?'
        width=1
        [[ $char == [\ -~] ]] || width=2
        if (( used+width > budget || (used+width == budget && i+1 < ${#value}) )); then
            if [[ $side == left ]]; then fitted+='…'; else fitted="…$fitted"; fi
            break
        fi
        if [[ $side == left ]]; then fitted+=$char; else fitted=$char$fitted; fi
        used=$((used+width))
    done
    fit_width=$((used + (i < ${#value})))
}

__bb_header() {
    local room=$(($1-1)) name=${USER:-${LOGNAME:-$UID}} path=${PWD:-/} clock
    local rule fitted fit_width limit sep=' '
    if [[ -n ${HOME:-} && ( $path == "$HOME" || $path == "$HOME/"* ) ]]; then
        path="~${path#"$HOME"}"
    fi
    if (( room >= 28 )); then printf -v clock '%(%H:%M:%S)T' -1
    else printf -v clock '%(%H:%M)T' -1; fi
    printf -v rule '%*s' "$((room-1))" ''
    # Prepaint the rule so even combining marks cannot misalign the cat.
    printf '\r\e[0;38;5;79m╭%s\e[3G' "${rule// /─}"
    limit=$((room-${#clock}-7))
    if (( limit >= 24 )); then
        sep=$' \e[0;38;5;79m─ '
        limit=$((limit-4))
    fi
    __bb_fit "$name" "$((limit*2/3))" left
    printf '\e[1;38;5;216m %s%s' "$fitted" "$sep"
    __bb_fit "$path" "$((limit-fit_width))" right
    printf '\e[0;38;5;230m%s%s\e[38;5;153m%s ' "$fitted" "$sep" "$clock"
}

# The editing area scrolls independently. Even accepting a wrapped command
# at the very bottom cannot send the kitten into terminal scrollback.
__bb_dock() {
    local cols=$1 lines=${LINES:-24} offset=$(($1-25))
    # Fill the remainder of a partial output line, including a delayed
    # autowrap. An already empty line stays at the same row after CR.
    printf '%*s\r\n\n\n\n\n' "$cols" ''
    # Save the first of four rows above the rule. Only the two bottom rows
    # scroll during editing. Reset the margins before running each command.
    printf '\e[%d;%dr\e[%d;1H\e7' "$((lines-1))" "$lines" "$((lines-5))"
    __bb_draw "$offset" dock
    printf '\e[0;2;4;38;5;79m%*s\e[0;38;5;79m╯\e[0m\r' "$((cols-2))" ''
    __bb_saved_ps1=${PS1-} __bb_saved_ps0=${PS0-} __bb_had_ps0=${PS0+x}
    __bb_dock_ps1='\[\e[38;5;79m\]╰─\[\e[0m\] '
    __bb_submitted= __bb_width=$cols
    # xterm reflows the sprite rows (cols-4 cells) and rule (cols-1)
    # when narrowed. Compute the extra rows at submission, after SIGWINCH.
    # Move down one before moving up so the distance is never CSI 0 A.
    __bb_rise='COLUMNS > 0 ? 1 + 4 * ((__bb_width-5) / COLUMNS) + (__bb_width-2) / COLUMNS : 1'
    case ${TERM-} in screen*|tmux*) __bb_rise=1 ;; esac
    __bb_erase=$'\e[r\e8\e[B\e['
    PS1=$__bb_dock_ps1
    if (( __bb_has_ps0 )); then
        # Bash expands PS0 once before a submitted command, but skips it
        # on Ctrl-C and an empty Return. Leave PS0 alone on older Bash.
        __bb_dock_ps0='${__bb_submitted:=$__bb_erase}$((__bb_rise))A\r\e[J'$__bb_saved_ps0
        PS0=$__bb_dock_ps0
    fi
}

__bb_close() {
    if [[ -n ${__bb_dock_ps1-} && -z ${__bb_submitted-} ]]; then
        local COLUMNS=${COLUMNS:-$__bb_width}
        printf '%s%dA\r\e[J' "$__bb_erase" "$((__bb_rise))" >&2
    fi
}

# Only render between commands. Never draw over a line being edited.
__bb_strip() {
    if [[ -n ${__bb_dock_ps1-} ]]; then
        __bb_close
        if (( __bb_has_ps0 )) && [[ ${PS0-} == "$__bb_dock_ps0" ]]; then
            if [[ -n $__bb_had_ps0 ]]; then PS0=$__bb_saved_ps0; else unset PS0; fi
        fi
        if [[ ${PS1-} == "$__bb_dock_ps1" ]]; then PS1=$__bb_saved_ps1; fi
    elif [[ -n $__bb_prefix && ${PS1-} == "$__bb_prefix"* ]]; then
        PS1=${PS1#"$__bb_prefix"}
    fi
    __bb_prefix= __bb_dock_ps1= __bb_dock_ps0= __bb_saved_ps0= __bb_saved_ps1=
}

__bb_prompt() {
    local rc=$? cols=${COLUMNS:-80}
    __bb_strip
    [[ $- == *i* && -t 1 && ${TERM:-dumb} != dumb && $__bb_mode != off ]] || return 0
    __bb_sync || return 0
    __bb_frame=$((__bb_frame+1))
    __bb_pose "$rc"
    local can_dock=0
    if [[ $__bb_mode == dock ]] && (( cols >= 42 && ${LINES:-24} >= 8 )) && __bb_color_ok; then
        if (( __bb_has_ps0 )); then
            shopt -q promptvars && can_dock=1
        elif [[ -z $(trap -p DEBUG) ]]; then
            can_dock=1
        fi
    fi
    if (( can_dock )); then
        __bb_dock "$cols"
        # Bash 4.2/4.3 have no PS0. Arm only after drawing, as the last
        # action in the hook. The first command disarms it before running.
        if (( ! __bb_has_ps0 )); then
            trap 'trap - DEBUG; __bb_close; __bb_submitted=1' DEBUG
        fi
    elif [[ $__bb_mode == side || $__bb_mode == mini ]] && (( cols >= 42 && ${LINES:-24} >= 16 )); then
        # A fresh line protects command output without a trailing newline.
        printf '\r\n'
        if __bb_color_ok; then
            if [[ $__bb_mode == side ]]; then
                __bb_draw "$((cols-29))" side
            else
                __bb_draw "$((cols-13))" mini
            fi
        else
            printf '\e[%dG(=%s=)\r\n' "$((cols-9))" "$__bb_face"
        fi
    else
        __bb_inline "$cols"
    fi
}

# A traced function can see a pre-existing DEBUG handler on older Bash.
# Never replace a user's own trap.
if (( ! __bb_has_ps0 )); then declare -ft __bb_prompt; fi

__bb_inline() {
    local cols=$1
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
    if [[ ${__bb_own_exit-} == 1 && $(trap -p EXIT) == "trap -- '__bb_close' EXIT" ]]; then
        trap - EXIT
    fi
    __bb_own_exit=0 __bb_mode=off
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
    if [[ $1 == dock && -z $(trap -p EXIT) ]]; then
        trap __bb_close EXIT
        __bb_own_exit=1
    fi
    __bb_mode=$1
}

function bashbuddy {
    local cmd=${1:-status}
    case $cmd in
        off) __bb_unhook; return ;;
        inline|on) __bb_enable inline; return ;;
        side|sill) __bb_enable side; return ;;
        mini|dock) __bb_enable "$cmd"; return ;;
        help|-h|--help)
            printf '%s\n' 'bashbuddy dock | inline | side (sill) | mini | off' \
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
        side|sill) __bb_enable side ;;
        mini) __bb_enable mini ;;
        dock) __bb_enable dock ;;
        *) __bb_enable inline ;;
    esac
fi
