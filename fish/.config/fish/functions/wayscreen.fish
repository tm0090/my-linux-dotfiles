function wayscreen --description 'Connect to Waydroid over adb and mirror it with scrcpy'
    adb connect 192.168.240.112:5555
    and scrcpy --no-audio $argv
end
