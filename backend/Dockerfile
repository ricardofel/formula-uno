# El contexto de construcción es la raíz del repositorio, porque Cargo.lock
# pertenece al workspace.
FROM rust:1-slim-bookworm AS toolchain
RUN rustup component add clippy rustfmt
WORKDIR /app

FROM toolchain AS build
COPY Cargo.toml Cargo.lock ./
COPY backend backend
RUN --mount=type=cache,target=/usr/local/cargo/registry \
    --mount=type=cache,target=/app/target \
    cargo build --release --locked --package backend \
    && cp target/release/backend /usr/local/bin/backend

FROM debian:bookworm-slim AS runtime
COPY --from=build /usr/local/bin/backend /usr/local/bin/backend
USER nobody
EXPOSE 8080
CMD ["backend"]
