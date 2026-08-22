# Caddy with the Cloudflare DNS plugin — needed for the DNS-01 ACME
# challenge that issues the wildcard certificate for *.${BASE_DOMAIN}
# (tenant subdomains). Stock caddy:2 cannot do wildcard certs.
FROM caddy:2-builder AS builder
RUN xcaddy build --with github.com/caddy-dns/cloudflare

FROM caddy:2
COPY --from=builder /usr/bin/caddy /usr/bin/caddy
