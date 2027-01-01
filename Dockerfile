FROM elixir:1.19.5-otp-28-slim AS build

WORKDIR /app
ENV MIX_ENV=prod

RUN apt-get update && apt-get install -y --no-install-recommends build-essential git ca-certificates

COPY mix.exs mix.lock ./
RUN mix local.hex --force && mix local.rebar --force
RUN mix deps.get --only prod
COPY config config
RUN mix deps.compile && mix assets.setup

COPY lib lib
COPY priv priv
COPY assets assets
RUN mix assets.deploy && mix release

FROM elixir:1.19.5-otp-28-slim

WORKDIR /app

RUN apt-get update \
  && apt-get upgrade -y \
  && apt-get install -y --no-install-recommends ca-certificates curl python3 \
  && rm -rf /var/lib/apt/lists/*
COPY --from=ghcr.io/astral-sh/uv:0.9 /uv /uvx /usr/local/bin/
RUN useradd --create-home --uid 1000 app && install -d -o app -g app /app /data
USER app
RUN curl -fsSL https://claude.ai/install.sh | bash

COPY --from=build --chown=app:app /app/_build/prod/rel/finanfluencer ./

ENV PATH=/home/app/.local/bin:$PATH \
  HOME=/home/app \
  LANG=C.UTF-8 \
  PHX_SERVER=true \
  DATABASE_PATH=/data/finanfluencer.db \
  UV_CACHE_DIR=/data/uv \
  DISABLE_AUTOUPDATER=1

CMD ["/app/bin/finanfluencer", "start"]
