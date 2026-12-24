function ffspike
    set -l spikes 0
    set -l tick 0
    set -l streak 0
    set -l p ""
    while true
        set tick (math $tick + 1)
        read -l -d ' ' l _a _b rt _rest < /proc/loadavg
        set -l run (string split / -- $rt)[1]
        if test (math $tick % 3) -eq 0
            set p (pgrep -o -x .dts.freefireth)
        end
        if test $run -ge 12
            set streak (math $streak + 1)
        else
            set streak 0
        end
        if test $streak -ge 2; and test -n "$p"
            set spikes (math $spikes + 1)
            printf '\r\033[K\n=== %s  running threads %s  load %s  (spike #%s)\n' (date +%T) $run $l $spikes
            top -H -b -n1 -w 160 -p $p | head -14
            set streak 0
            sleep 5
        end
        set -l g down
        test -n "$p"; and set g up
        printf '\r\033[K[ffspike] running %ss | threads running %s | load %s | game %s | spikes %s' $tick $run $l $g $spikes
        sleep 1
    end
end
