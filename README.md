# forinda-docker-caddy

The shared Caddy edge for a multi-product server.

The one Caddy on this server. Owns `80/443`, terminates TLS, and knows
nothing about any app — every route arrives as a fragment in `conf.d/`,
dropped there by that app's own deploy.

Why it is separate: an in-stack proxy makes the box single-tenant. Two app
stacks both binding `80/443` cannot coexist, so hosting a second product —
or a staging environment beside another product — needs the edge to outlive
any one app.

This repo depends on no app. It is deployed once per server, and every
product on that box publishes routes into it.

> **This repository is public.** Nothing here holds a secret — the Cloudflare
> token, ACME email and `TLS_ASK_URL` all come from `.env`, which is
> gitignored. Keep it that way: that token can edit DNS for every zone it is
> scoped to.

---

## 1. First bring-up on a new box

```bash
docker network create edge          # once per server
cp .env.example .env && $EDITOR .env
docker compose --env-file .env -f compose.edge.yaml up -d --build
```

Apps join that same `edge` network with a unique alias and drop a fragment;
they do not run a proxy of their own.

## 2. Cutting over from an in-stack proxy

Ordered so the old proxy keeps serving until the new one is proven. Only
step 4 has downtime, and it is seconds.

```bash
# 1. network first — aliases in the app stack reference it
docker network create edge

# 2. prove the edge on a spare port, old proxy untouched
EDGE_HTTP_PORT=8080 EDGE_HTTPS_PORT=8443 \
  docker compose --env-file .env -f compose.edge.yaml up -d --build
docker exec edge-caddy caddy validate --config /etc/caddy/Caddyfile

# 3. deploy the app stack — it now has no proxy, and publishes its fragment
cd ../compose && ./deploy.sh

# 4. take 80/443: stop the edge, unset the port overrides, start it
cd ../edge
docker compose -f compose.edge.yaml down
docker compose --env-file .env -f compose.edge.yaml up -d
```

Rolling back before step 4 is `git revert` plus a redeploy — the old proxy
and its certificate volume are untouched until then.

## 3. Certificates

`caddy-data` holds every certificate and the ACME account key. **Losing it
means re-issuing everything**, and CA rate limits are per account — a box
that loses this volume and restarts repeatedly can lock itself out of
issuance for a week. It is a named volume, so `docker compose down` keeps
it; only `down -v` destroys it.

Wildcards need the DNS-01 challenge, which is why this image is built with a
DNS plugin instead of using stock `caddy:2`. HTTP-01 cannot validate a
wildcard, so the plugin is not optional for `*.` hosts.

Only wildcards need it. Exact hosts and the on-demand catch-all for
customer-supplied domains use HTTP-01/TLS-ALPN and no plugin.

### 3.1 DNS provider — Cloudflare today, DigitalOcean if you move

**We are on Cloudflare.** The token needs `Zone:DNS:Edit` on **every** zone a
fragment requests a wildcard for — a token scoped to one zone fails at
issuance for another, and the only symptom is a line in the edge's log.

To use DigitalOcean DNS instead, change two things.

`Dockerfile`:

```dockerfile
RUN xcaddy build --with github.com/caddy-dns/digitalocean
```

and the fragment:

```caddy
*.{$BASE_DOMAIN} {
	tls {
		dns digitalocean {env.DO_AUTH_TOKEN}
	}
	reverse_proxy app:3000
}
```

Set `DO_AUTH_TOKEN` in `.env` and pass it through in `compose.edge.yaml`
alongside `CLOUDFLARE_API_TOKEN`.

**Both can live in one image**, with the provider chosen per site — useful
while migrating, when one zone has moved and another has not:

```dockerfile
RUN xcaddy build \
  --with github.com/caddy-dns/cloudflare \
  --with github.com/caddy-dns/digitalocean
```

Verified: both directives adapt in a single build, resolving to
`{"name":"cloudflare","api_token":…}` and
`{"name":"digitalocean","auth_token":…}` respectively.

**The catch worth knowing before you switch.** A Cloudflare token can be
scoped to `Zone:DNS:Edit` on named zones and nothing else. A classic
DigitalOcean personal access token is **account-wide** — the same token that
edits DNS can also destroy droplets, volumes and snapshots. That token then
sits in `.env` on an internet-facing box.

If you move, check whether your DO account offers scoped/custom tokens and
restrict it to DNS. If it does not, weigh that blast radius: it is a real
downgrade from a per-zone Cloudflare token, not a formality.

Whichever you use, the zone's **nameservers must actually point at that
provider**. Moving the DNS records without moving the nameservers leaves
DNS-01 writing TXT records nobody reads, and issuance times out.

## 4. Adding a product

Nothing in this directory changes.

1. The app joins the `edge` network with a unique alias.
2. Its deploy copies a fragment to `conf.d/<app>.caddy` and reloads.

Fragments carry site blocks only — no global options block, no `import`.
Global options live in `Caddyfile` here because Caddy will not accept them
anywhere else.

A fragment lives in its own app's repo, next to that app's compose file, so
routes stay versioned with the thing they route to. Elimu's is
`infra/compose/caddy/site.caddy`, and its `deploy.sh` copies it here and
reloads.

**Use unique aliases, never bare service names.** Docker adds a service's
name as a network alias automatically, so if two products each have a
service called `api`, then `api` on this network resolves to both and
Docker round-robins between them. No error, no log line, and the symptom is
one product intermittently answering for the other.

Only one app per server can own the `:443` on-demand catch-all for
customer-supplied domains, and only that box sets `TLS_ASK_URL`.
