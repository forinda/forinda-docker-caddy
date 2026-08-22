# AGENTS.md

The shared Caddy edge for a multi-product server. Read `README.md` first —
it covers bring-up, cutover, and the DNS provider choice.

## What this repo is

One Caddy per server, owning 80/443, shared by every product on that box. It
knows nothing about any app: global options, then
`import /etc/caddy/conf.d/*.caddy`. Each product's own repo holds its routes
and its deploy copies them in.

**Do not add app-specific routes here.** A hostname in this repo is a bug —
it belongs in that app's fragment. The whole point of the split is that the
edge outlives and ignores individual products.

## Things that look wrong but are deliberate

- **`conf.d/` is empty and gitignored.** Fragments arrive at deploy time. An
  empty `conf.d` must still validate, because that is a freshly-provisioned
  box.
- **`TLS_ASK_URL` defaults to a dead address.** Deny-by-default for on-demand
  TLS. Ungated on-demand lets anyone point DNS at the box and burn the CA
  issuance budget, which is rate-limited per ACME account.
- **The image is built with a DNS plugin, not stock `caddy:2`.** HTTP-01
  cannot validate a wildcard, so DNS-01 is mandatory for `*.` hosts. Exact
  hosts and the on-demand catch-all need no plugin.

## Gotchas that have already bitten

- **Site addresses use `{$VAR}`, never `{env.VAR}`.** `{env.*}` is a RUNTIME
  placeholder and is not expanded in addresses, which are resolved at parse
  time — it leaves a literal `admin.{env.BASE_DOMAIN}` and fails as "subject
  does not qualify for certificate". Directive VALUES (the DNS token) stay
  `{env.*}`, which keeps the secret out of the adapted config.
- **`caddy validate` provisions modules, it does not just parse.** The
  Cloudflare module checks its token's shape, so validation needs a
  40-character dummy — see `.github/workflows/validate.yml`.
- **Never target a bare service name from a fragment.** Docker adds a
  service's name as a network alias automatically, so two products that each
  have a service called `api` make `api` resolve to both and round-robin
  between them — silently. Fragments proxy to unique aliases only.

## Before you push

CI runs it, but locally:

```bash
docker build -t edge-caddy .
docker run --rm -v "$PWD/Caddyfile:/etc/caddy/Caddyfile:ro" \
  -e ACME_EMAIL=ci@example.com -e TLS_ASK_URL=http://127.0.0.1:1/deny \
  edge-caddy caddy validate --config /etc/caddy/Caddyfile
```

This repo is **public** and `.env` is gitignored. Keep secrets out.
