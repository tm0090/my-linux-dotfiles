function ffwatch
    set -l limit 20      # 1-minute load average that counts as "hung"
    set -l strikes 0
    sudo -v              # asks for your password once
    while true
        sleep 10
        sudo -n -v 2>/dev/null   # keeps sudo authorized without prompting
        if not pgrep -x .dts.freefireth >/dev/null
            set strikes 0
            continue
        end
        set -l load (cut -d' ' -f1 /proc/loadavg)
        if awk -v l=$load -v m=$limit 'BEGIN{exit !(l>m)}'
            set strikes (math $strikes + 1)
        else
            set strikes 0
        end
        if test $strikes -ge 3
            echo (date +%T) "load $load, restarting Free Fire"
            sudo pkill -9 -x .dts.freefireth
            sleep 3
            waydroid app launch com.dts.freefireth >/dev/null 2>&1 &
            set strikes 0
            sleep 90     # cooldown, because the load average stays high for a minute
        end
    end
end
