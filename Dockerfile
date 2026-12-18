FROM rust:1.100-slim-trixie as build

# 1. Prepare to build using musl
ENV RUSTFLAGS='-C linker=x86_64-linux-gnu-gcc'
ENV CC_x86_64_unknown_linux_musl=clang
ENV AR_x86_64_unknown_linux_musl=llvm-ar
RUN rustup target add x86_64-unknown-linux-musl
RUN apt update && apt install -y musl-dev gcc-x86-64-linux-gnu clang llvm adduser
RUN update-ca-certificates

# 2. setup app user
ENV USER=guest
ENV UID=10001

RUN adduser \
    --disabled-password \
    --gecos "" \
    --home "/nonexistent" \
    --shell "/sbin/nologin" \
    --no-create-home \
    --uid "${UID}" \
    "${USER}"

# 3. Create a new empty shell project
RUN cargo new --bin modbus-proxy-rs
WORKDIR /modbus-proxy-rs

# 4. Copy our manifests
COPY ./Cargo.lock ./Cargo.lock
COPY ./Cargo.toml ./Cargo.toml

# 5. Build only the dependencies to cache them
RUN cargo build --target x86_64-unknown-linux-musl --release
RUN rm src/*.rs

# 6. Now that the dependency is built, copy your source code
COPY ./src ./src

# 7. Build for release
RUN rm ./target/x86_64-unknown-linux-musl/release/deps/modbus_proxy_rs*
RUN cargo build --target x86_64-unknown-linux-musl --release

# 8. Strip debug symbols to reduce binary size
RUN x86_64-linux-gnu-strip -s ./target/x86_64-unknown-linux-musl/release/modbus-proxy-rs

# our final base
FROM scratch

LABEL org.opencontainers.image.source="https://github.com/clawster/modbus-proxy-rs" \
      org.opencontainers.image.licenses="GPL-3.0-or-later"

COPY --from=build /etc/passwd /etc/passwd
COPY --from=build /etc/group /etc/group

# Run as guest user
USER guest:guest

# Copy the build artifact from the build stage
COPY --from=build /modbus-proxy-rs/target/x86_64-unknown-linux-musl/release/modbus-proxy-rs .

# Register maps used to describe requests in the log (with their licenses)
COPY registers /etc/modbus-proxy/registers
COPY LICENSE /usr/share/doc/modbus-proxy-rs/LICENSE

# Set the startup command to run
ENTRYPOINT ["./modbus-proxy-rs"]
CMD ["-c", "/etc/modbus-proxy.yml"]
