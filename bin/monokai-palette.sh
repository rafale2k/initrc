#!/bin/bash
# rlogin / xterm 互換のパレット変更シーケンス

# 背景色をMonokaiのグレー(#272822)に設定
printf "\033]11;#272822\007"
# 0番(Black)
printf "\033]4;0;#272822\007"
# 1番(Red) -> Monokai Pink (#f92672)
printf "\033]4;1;#f92672\007"
# 2番(Green) -> Monokai Green (#a6e22e)
printf "\033]4;2;#a6e22e\007"
# 3番(Yellow) -> Monokai Yellow (#f4bf75)
printf "\033]4;3;#f4bf75\007"
# 4番(Blue) -> Monokai Blue (#66d9ef)
printf "\033]4;4;#66d9ef\007"
# 5番(Magenta) -> Monokai Purple (#ae81ff)
printf "\033]4;5;#ae81ff\007"
# 6番(Cyan) -> Monokai Aqua (#a1efe4)
printf "\033]4;6;#a1efe4\007"
