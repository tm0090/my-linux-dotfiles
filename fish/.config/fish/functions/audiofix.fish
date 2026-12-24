function audiofix --wraps='pactl set-card-profile bluez_card.A8_B6_F8_92_E7_70 a2dp-sink-sbc_xq' --description 'alias audiofix pactl set-card-profile bluez_card.A8_B6_F8_92_E7_70 a2dp-sink-sbc_xq'
    pactl set-card-profile bluez_card.A8_B6_F8_92_E7_70 a2dp-sink-sbc_xq $argv
end
