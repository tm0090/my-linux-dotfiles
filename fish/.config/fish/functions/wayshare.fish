function wayshare
    if findmnt -M /home/tamim/.local/share/waydroid/data/media/0/Download/Fedora_Portal >/dev/null
        echo "Portal is already connected and active!"
    else
        sudo mount --bind /home/tamim/waydroid_shared /home/tamim/.local/share/waydroid/data/media/0/Download/Fedora_Portal
        and sudo chmod -R 777 /home/tamim/waydroid_shared
        and echo "Portal connected successfully!"
    end
end
