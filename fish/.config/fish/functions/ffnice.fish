function ffnice
    sudo -v
    set -l niced
    set -l tick 0
    set -l last ""
    while true
        set tick (math $tick + 1)
        if test (math $tick % 60) -eq 0
            sudo -n -v 2>/dev/null
        end
        if test (math $tick % 5) -eq 1
            set -l p (pgrep -o -x .dts.freefireth)
            if test -n "$p"
                if test "$p" != "$last"
                    set last $p
                    set niced
                    printf '\r\033[K%s game started (pid %s)\n' (date +%T) $p
                end
                for f in (grep -l FMOD /proc/$p/task/*/comm 2>/dev/null)
                    set -l tid (string match -r '/task/(\d+)/' $f)[2]
                    if not contains -- $tid $niced
                        if sudo -n renice -n 10 -p $tid >/dev/null 2>&1
                            set niced $niced $tid
                            read -l name < $f
                            printf '\r\033[K%s lowered %s (tid %s) to nice 10\n' (date +%T) $name $tid
                        end
                    end
                end
            else if test -n "$last"
                printf '\r\033[K%s game gone (pid %s)\n' (date +%T) $last
                set last ""
                set niced
            end
        end
        printf '\r\033[K[ffnice] running %ss | FMOD threads lowered: %s' $tick (count $niced)
        sleep 1
    end
end
