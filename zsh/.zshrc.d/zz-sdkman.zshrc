export SDKMAN_DIR="$HOME/.sdkman"
[[ -s "$SDKMAN_DIR/bin/sdkman-init.sh" ]] || return 0

# Project overrides must be applied before the first command.
if [[ -f .sdkmanrc || -n $SDKMAN_ENV || ! -o zle ]]; then
    source "$SDKMAN_DIR/bin/sdkman-init.sh"
    return
fi

for sdk_current in "$SDKMAN_DIR"/candidates/*/current(N-/); do
    export "${(U)${sdk_current:h:t}}_HOME=$sdk_current"
    add_path "$sdk_current/bin" || add_path "$sdk_current"
done
unset sdk_current

_load_sdkman() {
    (( $+functions[_sdkman_on_cd] )) || return 0
    chpwd_functions=(${chpwd_functions:#_sdkman_on_cd})
    unfunction _sdkman_on_cd sdk
    # Keep environment changes made by direnv or the first command.
    if [[ ! -f .sdkmanrc ]]; then
        local -x PATH="$PATH"
        local candidate home_var
        for candidate in "$SDKMAN_DIR"/candidates/*/current(N-/); do
            home_var="${(U)${candidate:h:t}}_HOME"
            local -x "$home_var=${(P)home_var}"
        done
    fi
    source "$SDKMAN_DIR/bin/sdkman-init.sh"
}
_sdkman_on_cd() {
    [[ ! -f .sdkmanrc ]] || _load_sdkman
}
sdk() {
    _load_sdkman
    sdk "$@"
}
chpwd_functions+=(_sdkman_on_cd)
load_when_idle _load_sdkman
