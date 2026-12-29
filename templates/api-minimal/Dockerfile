# =============================================================================
# Armature API Minimal - Optimized Multi-Stage Dockerfile (Alpine)
# =============================================================================
# Features:
# - Multi-stage build for minimal image size (~10-15MB)
# - Cargo chef for dependency caching
# - Alpine Linux for tiny footprint
# - musl libc for static linking
# - Non-root user for security
# =============================================================================

# -----------------------------------------------------------------------------
# Stage 1: Chef - Prepare dependency recipe
# -----------------------------------------------------------------------------
# Base images are pinned by exact tag AND digest: cargo-chef 0.1.79 on Rust
# 1.100.1 (>= this template's 1.100 MSRV) and Alpine 3.24, so a re-pushed tag
# cannot silently change what you build. Bump both together (Dependabot's
# "docker" ecosystem does this for you).
FROM lukemathwalker/cargo-chef:0.1.79-rust-1.100.1-alpine3.24@sha256:ec2823bd8b0e182dd6c28ad14c6d54844ba1cb284069f1b56bef7d587c51c307 AS chef
WORKDIR /app

# -----------------------------------------------------------------------------
# Stage 2: Planner - Create dependency recipe
# -----------------------------------------------------------------------------
FROM chef AS planner
COPY Cargo.toml Cargo.lock* ./
COPY src ./src
RUN cargo chef prepare --recipe-path recipe.json

# -----------------------------------------------------------------------------
# Stage 3: Builder - Build dependencies and application
# -----------------------------------------------------------------------------
FROM chef AS builder

# Install build dependencies
RUN apk add --no-cache musl-dev openssl-dev openssl-libs-static pkgconfig

# Build dependencies (cached layer)
COPY --from=planner /app/recipe.json recipe.json
RUN cargo chef cook --release --target x86_64-unknown-linux-musl --recipe-path recipe.json

# Build application
COPY Cargo.toml Cargo.lock* ./
COPY src ./src
RUN cargo build --release --target x86_64-unknown-linux-musl --bin api-minimal

# -----------------------------------------------------------------------------
# Stage 4: Runtime - Minimal Alpine image
# -----------------------------------------------------------------------------
FROM alpine:3.25.1@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS runtime

WORKDIR /app

# Install CA certificates for HTTPS
RUN apk add --no-cache ca-certificates \
    && adduser -D -u 1000 appuser

# Copy binary from builder
COPY --from=builder /app/target/x86_64-unknown-linux-musl/release/api-minimal /app/api

# Set ownership
RUN chown -R appuser:appuser /app

# Switch to non-root user
USER appuser

# Expose port
EXPOSE 3000

# Run
ENTRYPOINT ["/app/api"]

