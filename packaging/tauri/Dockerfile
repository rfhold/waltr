FROM cr.holdenitdown.net/rfhold/tauri-release-ci:latest
USER root
ENV WALTR_CARGO_CONFIG=${CARGO_HOME}/config.toml
RUN cargo install just --root /usr/local --version 1.40.0 --locked
ENV HOME=/tmp
RUN test -r "$WALTR_CARGO_CONFIG" && just --version && pnpm --version \
    && CARGO_HOME=/tmp/cargo cargo tauri --version && wasm-bindgen --version \
    && aapt version && java -version && test -d "$NDK_HOME"
