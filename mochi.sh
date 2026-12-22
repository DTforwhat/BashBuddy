#!/usr/bin/env bash
# BashBuddy | Mochi, a kitten for Bash 4.2+
# Source this file to add the pet. Run it as a script for one-off actions.
if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 2) )); then
    printf '%s\n' 'BashBuddy needs Bash 4.2 or newer.' >&2
    return 1 2>/dev/null || exit 1
fi

# Use only builtins, even on a read-only or minimal SSH host. The save is
# private to the user and never contains shell commands or terminal output.
__bb_file=${BASHBUDDY_FILE:-${HOME:-}/.bashbuddy-mochi-v1}
__bb_seen=0
__bb_snapshot=
__bb_last=0
__bb_frame=0
__bb_mode=${__bb_mode:-dock}
__bb_layout=${BASHBUDDY_DOCK:-${__bb_layout:-auto}}
__bb_prefix=${__bb_prefix-}
__bb_has_ps0=$((BASH_VERSINFO[0] > 4 || BASH_VERSINFO[1] >= 4))

__bb_clock() {
    # Read both clocks together on Bash 4.2. On 5.x the built-in seconds
    # counter also lets rapid prompts reuse the same formatted timestamp.
    if (( BASH_VERSINFO[0] >= 5 )) && [[ -n ${EPOCHSECONDS-} &&
          $EPOCHSECONDS == "${__bb_now-}" && ${TZ-} == "${__bb_tz-}" ]]; then
        return 0
    fi
    local stamp
    printf -v stamp '%(%s %H:%M:%S)T' -1
    __bb_now=${stamp%% *} __bb_time=${stamp#* } __bb_tz=${TZ-}
}

# Accept the six integers from the original Mochi save. Never source save data.
__bb_seed() {
    local at f e b p n mood extra num
    IFS=' ' read -r at f e b p n mood extra <<< "$1"
    [[ -z $extra ]] || return 1
    for num in "$at" "$f" "$e" "$b" "$p" "$n"; do
        [[ $num =~ ^(0|[1-9][0-9]{0,9})$ ]] || return 1
    done
    (( f <= 100 && e <= 100 && b <= 100 && n <= 1 )) || return 1
    case ${mood:-idle} in
        idle|pat|purr|full|feed|five|bonus|tired|hungry|sleep|wake) ;;
        *) return 1 ;;
    esac
    __bb_at=$at __bb_f=$f __bb_e=$e __bb_bond=$b __bb_pat=$p __bb_nap=$n
    __bb_event=${mood:-idle}
    __bb_legacy=0
    if [[ -z $mood ]]; then __bb_legacy=1; fi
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

# A local writer appends one ticket. Only the first live writer can enter.
# Releasing clears the queue, so waiters that lose their ticket retry.
# Each writer has its own subshell PID. Ignore tickets left by a killed one.
__bb_lock() {
    local ticket="BB1 $BASHPID" line first start=$SECONDS
    local -a queue
    if [[ -e $lock || -L $lock ]]; then
        [[ -f $lock && ! -L $lock && -O $lock && -w $lock && -r $lock ]] || return 1
        IFS= read -r first < "$lock" || [[ -z $first ]] || return 1
        [[ -z $first || $first =~ ^BB1\ [1-9][0-9]{0,9}$ ]] || return 1
    fi
    while (( SECONDS-start < 5 )); do
        printf '%s\n' "$ticket" >> "$lock" || return 1
        while (( SECONDS-start < 5 )); do
            mapfile -t queue < "$lock" || return 1
            for line in ${queue[@]+"${queue[@]}"}; do
                if [[ $line == "$ticket" ]]; then
                    # A previous writer may have released and exited since
                    # mapfile. Verify the queue still belongs to this round.
                    IFS= read -r first < "$lock" && [[ $first == "${queue[0]}" ]] && return 0
                    break
                fi
                [[ $line == 'STATE '* ]] && continue
                [[ $line =~ ^BB1\ ([1-9][0-9]{0,9})$ ]] || return 1
                if kill -0 "${BASH_REMATCH[1]}" 2>/dev/null; then continue 2; fi
            done
            break
        done
    done
    return 1
}

# Between truncate and write, or if the writer was killed in that interval,
# the lock holds a complete replacement. Retry the file if already released.
__bb_recover() {
    local lock=$__bb_file.lock line pending=
    [[ -f $lock && ! -L $lock && -O $lock && -r $lock ]] || return 1
    while IFS= read -r line; do
        if [[ $line == 'STATE '* ]]; then pending=${line#STATE }; fi
    done < "$lock"
    if [[ -n $pending ]]; then snapshot=$pending
    else IFS= read -r snapshot < "$__bb_file" || return 1; fi
    [[ -n $snapshot ]]
}

__bb_sync() {
    local line snapshot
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
        IFS= read -r snapshot < "$__bb_file" || [[ -n $snapshot ]] || __bb_recover || return 1
        if [[ $snapshot != "$__bb_snapshot" ]] || (( ! __bb_seen )); then
            __bb_seed "$snapshot" || return 1
            __bb_snapshot=$snapshot __bb_seen=1
        fi
        # Older versions appended actions. Replay them once, then replace
        # the journal with a single snapshot on the next explicit action.
        if (( __bb_legacy )); then
            local -a lines=()
            local action='^ *(0|[1-9][0-9]{0,9}) +(pat|feed|five|sleep|wake) *$'
            mapfile -t -s "$__bb_seen" lines < "$__bb_file" || return 1
            for line in ${lines[@]+"${lines[@]}"}; do
                [[ $line =~ $action ]] || return 1
                __bb_apply "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}"
                __bb_seen=$((__bb_seen+1))
            done
        fi
    fi
    __bb_preview "$__bb_now"
    __bb_last=$__bb_now
}

# Only an explicit care action takes a lock. Keep umask and the writer PID
# local to this short-lived subshell. Never leave a background process.
__bb_store() (
    local lock=$__bb_file.lock state
    umask 077
    __bb_lock || return 1
    if ! __bb_sync; then
        : >| "$lock"
        return 1
    fi
    __bb_apply "$__bb_now" "$1"
    state="$__bb_at $__bb_f $__bb_e $__bb_bond $__bb_pat $__bb_nap $__bb_event"
    printf 'STATE %s\n' "$state" >> "$lock" || return 1
    if [[ -e $__bb_file || -L $__bb_file ]]; then
        [[ -f $__bb_file && ! -L $__bb_file && -O $__bb_file ]] || return 1
        printf '%s\n' "$state" >| "$__bb_file" || return 1
    else
        set -C
        printf '%s\n' "$state" > "$__bb_file" || return 1
    fi
    : >| "$lock"
)

__bb_record() {
    __bb_store "$1" && __bb_sync
}

# Tangerine, cream, ink, mint and rose. A cell contains two
# pixels; empty halves use the terminal's own background, even in light themes.
declare -A __bb_style=() __bb_glyph=() __bb_rows=()
__bb_palette() {
    local a b style glyph
    local -A c=([o]=209 [w]=230 [k]=233 [t]=79 [h]=204)
    for a in . o w k t h; do
        for b in . o w k t h; do
            case "$a$b" in
                ..) style=$'\e[0m' glyph=' ' ;;
                .?) printf -v style '\e[0;38;5;%dm' "${c[$b]}"; glyph=▄ ;;
                ?.) printf -v style '\e[0;38;5;%dm' "${c[$a]}"; glyph=▀ ;;
                *)  printf -v style '\e[38;5;%d;48;5;%dm' "${c[$a]}" "${c[$b]}"; glyph=▀ ;;
            esac
            __bb_style[$a$b]=$style __bb_glyph[$a$b]=$glyph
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
        '..ooo...ooo..'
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

# The ears, expressions and raised paw all fit the 13-column face.
# Keep one row of orange fur above both resting paws.
__bb_windowsill() {
    # The sparkle ends on row 3. Row 4 stays clear above the forehead.
    art=(
        '.............'
        '......w......'
        '.....www.....'
        '..o...w...o..'
        '..oo.....oo..'
        '..ooooooooo..'
        '.ooooooooooo.'
        '.ookoooookoo.'
        'oookowwwokooo'
        'ooooowkwooooo'
        'oowwowwwowwoo'
        '..ww.....ww..'
    )
    if (( __bb_frame%37 == 14 )); then __bb_ink 3 2 .; fi
    case $__bb_pose_id in
        blink|sleep)
            if [[ $__bb_pose_id == sleep ]]; then
                art[1]='.............'
                art[2]='.............'
                art[3]='.............'
                art[4]='..o...w...o..'
                art[5]='..oo.....oo..'
                art[6]='..ooooooooo..'
            fi
            art[7]='.ooooooooooo.'
            art[8]='ookkkwwwkkkoo' ;;
        love|five)
            __bb_ink 1 5 h.h
            __bb_ink 2 5 hhh
            __bb_ink 3 5 .h.
            art[8]='ookokwwwkokoo' ;;
        eat|oops)
            __bb_ink 9 5 www
            if [[ $__bb_pose_id == eat ]] && (( __bb_frame%2 )); then __bb_ink 10 5 wkw; fi ;;
    esac
    if [[ $__bb_pose_id == ask || $__bb_pose_id == five ]]; then
        __bb_ink 5 0 .ww
        __bb_ink 6 0 woow
        __bb_ink 7 0 .ww
        __bb_ink 10 2 oo
        __bb_ink 11 2 ..
    fi
}

# Cache pairs of pixel rows, independent of terminal width, clock and path.
# Consecutive cells can share their colors, including opposite half blocks.
__bb_render_row() {
    local x key style last= row=
    [[ -n ${__bb_style[oo]-} ]] || __bb_palette
    for ((x=0; x<width; x++)); do
        key=${art[y]:x:1}${art[y+1]:x:1}
        if [[ $variant == rule && $key == .. ]]; then
            row+=$'\e[0;38;5;79m─'
            last=
        elif [[ $variant == blink && $key == wo ]] && (( x == 10 )); then
            row+=$'\e[5;38;5;230;48;5;209m▀\e[25m'
            last=
        else
            style=${__bb_style[$key]}
            [[ $style == "$last" ]] || row+=$style
            row+=${__bb_glyph[$key]}
            last=$style
        fi
    done
    __bb_rows[$pair]=$row
}

__bb_draw() {
    local y pair variant height=12 width=18 offset=${1:-1} mode=${2:-portrait}
    local cursor pixels=
    local -a art
    if [[ $mode == side || $mode == dock ]]; then
        width=13
        __bb_windowsill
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
    # Use one printf for the sprite and the live dock header.
    printf -v cursor '\e[%dG' "$offset"
    for ((y=0; y<height; y+=2)); do
        variant=
        if [[ $mode == dock ]] && (( y == height-2 )); then
            variant=rule
            __bb_header "$offset"
        elif [[ $mode == mini && ${BASHBUDDY_TAIL:-on} == on ]] && (( y == 0 )); then
            variant=blink
        fi
        pair=$variant:${art[y]}:${art[y+1]}
        [[ -n ${__bb_rows[$pair]-} ]] || __bb_render_row
        pixels+="$cursor${__bb_rows[$pair]}"$'\e[0m\r\n'
    done
    printf '%s' "$pixels"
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
        case $__bb_mode in
            side|dock) __bb_draw 15 side ;;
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

__bb_build_header() {
    local path=${PWD:-/} rule fitted fit_width limit sep=' '
    if [[ -n ${HOME:-} && ( $path == "$HOME" || $path == "$HOME/"* ) ]]; then
        path="~${path#"$HOME"}"
    fi
    printf -v rule '%*s' "$((room-1))" ''
    # Prepaint the rule so even combining marks cannot misalign the cat.
    printf -v __bb_header_text '\r\e[0;38;5;79m╭%s\e[3G' "${rule// /─}"
    limit=$((room-clock_width-7))
    if (( limit >= 24 )); then
        sep=$' \e[0;38;5;79m─ '
        limit=$((limit-4))
    fi
    __bb_fit "$name" "$((limit*2/3))" left
    __bb_header_text+=$'\e[1;38;5;216m '"$fitted$sep"
    __bb_fit "$path" "$((limit-fit_width))" right
    __bb_header_text+=$'\e[0;38;5;230m'"$fitted$sep"$'\e[38;5;153m'
    __bb_header_room=$room __bb_header_name=$name __bb_header_path=${PWD:-/}
    __bb_header_home=${HOME-} __bb_header_locale=${LC_ALL:-${LC_CTYPE:-${LANG-}}}
}

# Keep just the current header. Path text stays printf data, never a format.
__bb_header() {
    local room=$(($1-1)) name=${USER:-${LOGNAME:-$UID}} clock_width=8
    (( room >= 28 )) || clock_width=5
    if [[ $room != "${__bb_header_room-}" || $name != "${__bb_header_name-}" ||
          ${PWD:-/} != "${__bb_header_path-}" || ${HOME-} != "${__bb_header_home-}" ||
          ${LC_ALL:-${LC_CTYPE:-${LANG-}}} != "${__bb_header_locale-}" ]]; then
        __bb_build_header
    fi
    [[ -n ${__bb_time-} ]] || printf -v __bb_time '%(%H:%M:%S)T' -1
    pixels+="$__bb_header_text${__bb_time:0:clock_width} "
}

# Use terminal identities instead of probing stdin for device replies. A
# generic xterm-256color TERM alone does not guarantee horizontal margins.
__bb_right_ok() {
    case $__bb_layout in
        right) return 0 ;;
        top) return 1 ;;
    esac
    case ${TERM-} in
        screen*|tmux*) return 1 ;;
        xterm-ghostty|ghostty) return 0 ;;
    esac
    case ${TERM_PROGRAM-} in
        ghostty|iTerm.app) return 0 ;;
    esac
    [[ ${XTERM_VERSION-} == XTerm\(* || ${VTE_VERSION-} =~ ^[0-9]+$ && ${VTE_VERSION:-0} -ge 8400 ]]
}

# Commands run in the left columns. Readline and the dock use full width.
# DECSLRM homes the cursor, so save/restore it around margin changes.
__bb_reset_margin() {
    if [[ -n ${__bb_margin-} && -n ${__bb_submitted-} ]]; then
        printf '\e7\e[?69l\e8' >&2
        __bb_margin=
    fi
}

__bb_dock() {
    local cols=$1 lines=${LINES:-24} offset=$(($1-12)) previous_width=${2:-0} i rise=
    __bb_margin= __bb_wipe=$'\r\e[J'
    if __bb_right_ok; then
        # Erase only the rightmost 13 cells of each face row. Never
        # erase adjacent output. Leave a one-column gutter beside Mochi.
        __bb_wipe=
        for ((i=0; i<5; i++)); do
            __bb_wipe+=$'\e['"$offset"$'G\e[K\e[B'
        done
        __bb_wipe+=$'\r\e[J'
        printf -v __bb_margin '\e7\e[?69h\e[1;%ds\e8' "$((cols-14))"
    fi
    # Protect existing full-width output on entry and after a resize.
    # With an established right margin only the input needs a fresh row.
    if [[ -z $__bb_margin || $previous_width != "$cols" ]]; then
        rise=$'\n\n\n\n\n'
    fi
    # Restrict scrolling to the two bottom rows only while editing.
    printf '%*s\r\n%s\e[%d;%dr\e[%d;1H\e7' "$cols" '' "$rise" "$((lines-1))" "$lines" "$((lines-6))"
    __bb_draw "$offset" dock
    printf '\e[0;2;4;38;5;79m%*s\e[0m\r' "$cols" ''
    __bb_saved_ps1=${PS1-} __bb_saved_ps0=${PS0-} __bb_had_ps0=${PS0+x}
    __bb_dock_ps1='\[\e[38;5;79m\]╰─\[\e[0m\] '
    __bb_submitted= __bb_width=$cols __bb_lines=$lines
    __bb_erase=( $'\e[r\e8'"$__bb_wipe" )
    PS1=$__bb_dock_ps1
    if (( __bb_has_ps0 )); then
        # Bash expands PS0 once before a submitted command, but skips it
        # on Ctrl-C and an empty Return. Leave PS0 alone on older Bash.
        # Index 0 reuses the saved erase sequence. Only a resize selects
        # the missing index 1 and needs a command substitution.
        __bb_dock_ps0='${__bb_submitted:=${__bb_erase[${COLUMNS:-0}!=__bb_width || ${LINES:-0}!=__bb_lines]:-$(__bb_clear_frame)}}${__bb_margin}'$__bb_saved_ps0
        PS0=$__bb_dock_ps0
    fi
}

# Resizing can reflow all six full-width rows and reset scroll margins.
# Anchor at the accepted line instead of the old saved screen coordinates.
# Only the rightmost 13 original cells in each face row belong to us.
__bb_clear_frame() {
    local cols=${COLUMNS:-$__bb_width} lines=${LINES:-$__bb_lines} span start i j
    if (( cols == __bb_width && lines == __bb_lines || cols < 1 )); then
        printf '%s' "${__bb_erase[0]}"
        return
    fi
    span=$(( (__bb_width-1) / cols + 1 ))
    case ${TERM-} in screen*|tmux*) span=1 ;; esac
    printf '\e7\e[r\e8\e[%dA\r' "$((6*span + 1))"
    if [[ -n $__bb_margin ]]; then
        for ((i=0; i<5; i++)); do
            for ((j=0; j<span; j++)); do
                start=$((__bb_width-12-j*cols))
                if (( start <= 1 )); then printf '\r\e[K'
                elif (( start <= cols )); then printf '\e[%dG\e[K' "$start"; fi
                printf '\e[B'
            done
        done
    fi
    printf '\r\e[J'
}

__bb_close() {
    if [[ -n ${__bb_dock_ps1-} && -z ${__bb_submitted-} ]]; then
        __bb_clear_frame >&2
    else
        __bb_reset_margin
    fi
}

__bb_submit() {
    __bb_close
    printf '%s' "$__bb_margin" >&2
    __bb_submitted=1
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
    local rc=$? cols=${COLUMNS:-80} previous_width=0
    if [[ -n ${__bb_margin-} && -n ${__bb_dock_ps1-} ]]; then
        previous_width=$__bb_width
    fi
    __bb_strip
    [[ $- == *i* && -t 1 && ${TERM:-dumb} != dumb && $__bb_mode != off ]] || return 0
    __bb_sync || return 0
    __bb_frame=$((__bb_frame+1))
    __bb_pose "$rc"
    local can_dock=0
    if [[ $__bb_mode == dock ]] && (( cols >= 42 && ${LINES:-24} >= 8 )) && __bb_color_ok; then
        if (( __bb_has_ps0 )); then
            shopt -q promptvars && can_dock=1
        # Bash 4.2/4.3 report write failures from trap -p. With stdout
        # closed, only an unset handler prints nothing and succeeds.
        # Check on every prompt without forking or touching a user's trap.
        elif trap -p DEBUG 2>/dev/null >&-; then
            can_dock=1
        fi
    fi
    if (( can_dock )); then
        __bb_dock "$cols" "$previous_width"
        # Bash 4.2/4.3 have no PS0. Arm only after drawing, as the last
        # action in the hook. The first command disarms it before running.
        if (( ! __bb_has_ps0 )); then
            trap 'trap - DEBUG; __bb_submit' DEBUG
        fi
    elif [[ $__bb_mode == side || $__bb_mode == mini ]] && (( cols >= 42 && ${LINES:-24} >= 16 )); then
        # A fresh line protects command output without a trailing newline.
        printf '\r\n'
        if __bb_color_ok; then
            __bb_draw "$((cols-13))" "$__bb_mode"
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
    local cmd=${1:-status} layout=${2:-${BASHBUDDY_DOCK:-auto}}
    case $cmd in
        off) __bb_unhook; return ;;
        inline|on) __bb_enable inline; return ;;
        side|sill) __bb_enable side; return ;;
        mini) __bb_enable mini; return ;;
        dock)
            case $layout in
                auto|right|top) __bb_layout=$layout ;;
                *) printf '%s\n' 'Usage: bashbuddy dock [auto|right|top]' >&2; return 2 ;;
            esac
            __bb_enable dock; return ;;
        help|-h|--help)
            printf '%s\n' 'bashbuddy dock [auto|right|top] | inline | side (sill) | mini | off' \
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
    if [[ $cmd == play ]]; then __bb_reset_margin; __bb_visit; return; fi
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
