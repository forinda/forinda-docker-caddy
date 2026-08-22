# Caddy with a DNS plugin — needed for the DNS-01 ACME challenge that issues
# WILDCARD certificates (`*.example.com`). Stock caddy:2 cannot do wildcards:
# HTTP-01 cannot validate a wildcard, so the DNS provider is not optional.
#
# Only wildcards need this. Exact hosts and the on-demand catch-all for
# customer-supplied domains use HTTP-01/TLS-ALPN and no plugin at all.
#
# We are on Cloudflare. To use DigitalOcean DNS instead, swap the --with line
# for `github.com/caddy-dns/digitalocean` and use `dns digitalocean
# {env.DO_AUTH_TOKEN}` in the fragment. Both plugins can be built into one
# image and chosen per site — see README §3.1.
FROM caddy:2-builder AS builder
RUN xcaddy build --with github.com/caddy-dns/cloudflare

FROM caddy:2
COPY --from=builder /usr/bin/caddy /usr/bin/caddy
