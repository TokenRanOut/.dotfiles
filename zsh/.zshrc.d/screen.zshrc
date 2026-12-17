if has_command screen; then
    export SCREENDIR="$HOME/.screen"
    [[ -d "$SCREENDIR" ]] || mkdir -p -m 700 "$SCREENDIR"
fi
