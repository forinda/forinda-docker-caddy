# Changelog

## Unreleased

### 🚀 Features

- The shared Caddy edge, extracted from the Elimu Msingi repo where it was a
  service inside the apps stack and owned 80/443 — which made every box
  single-tenant.
- Route fragments: each product drops a `.caddy` file into `conf.d` and
  reloads. Adding a product changes nothing in this repo.
- Ports overridable (`EDGE_HTTP_PORT` / `EDGE_HTTPS_PORT`) so the edge can be
  proven on a spare port before taking 80/443 from an existing proxy.
- `TLS_ASK_URL` defaults to a dead address, so on-demand certificate issuance
  denies everything unless a server opts in.
- CI validates the Caddyfile — with an empty `conf.d` and with a
  representative fragment — plus `caddy fmt --diff` and `docker compose
  config`.

### 📝 Docs

- DigitalOcean DNS as an alternative to Cloudflare, including the tradeoff
  that matters: a classic DO token is account-wide, while a Cloudflare token
  can be scoped to one zone's DNS.
