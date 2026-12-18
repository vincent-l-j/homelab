# Homelab

Docker Compose stacks for Nextcloud AIO, Caddy, WireGuard with Pi-hole DNS, and
Gatus monitoring.
DDNS is not configured here.

## Layout

| Stack                                 | Purpose                                                   |
| ------------------------------------- | --------------------------------------------------------- |
| [edge](edge/compose.yaml)             | Host-networked Caddy providing HTTPS and reverse proxying |
| [nextcloud](nextcloud/compose.yaml)   | Nextcloud AIO, with Apache bound to `127.0.0.1:11000`     |
| [vpn](vpn/compose.yaml)               | wg-easy v15 and Pi-hole on a shared Docker bridge         |
| [monitoring](monitoring/compose.yaml) | Gatus health checks with email alerts                     |

Run these on the same Linux Docker host with Docker Compose supporting inline
`configs.content` and multiple `--env-file` arguments. WireGuard needs kernel
support and the container capabilities declared in its stack.

## Configuration

Run all commands below from the repository root:

```sh
cp .env.example .env
cp vpn/.env.example vpn/.env
cp nextcloud/.env.example nextcloud/.env
cp monitoring/.env.example monitoring/.env
```

For existing installations, keep existing local environment files and data.
Move shared values from the old `edge/.env` and `vpn/.env` into the root `.env`,
then remove those duplicate values from the stack-local files. The commands
below no longer read `edge/.env`. Later `--env-file` arguments override earlier
ones, and exported shell variables override both.

Edit the files before starting:

- [Root environment example](.env.example): set `BASE_DOMAIN` to the parent
  domain for all sites (e.g. `surname.home.arpa`), without `https://` or a path.
  Nextcloud, Pi-hole and wg-easy are served at `nextcloud.BASE_DOMAIN`,
  `pihole.BASE_DOMAIN` and `wg.BASE_DOMAIN`. Set
  `HOST_IP` to the Docker host's reserved LAN IPv4 address, not a container IP
  or public IP. Adjust the Docker subnets and container addresses if they
  overlap other networks.
- [VPN environment example](vpn/.env.example): set a strong Pi-hole password and
  the timezone. Keep `WG_EASY_INSECURE=true`: Caddy terminates HTTPS and talks
  HTTP to wg-easy over loopback only.
- [Nextcloud environment example](nextcloud/.env.example): set the data path on
  a new installation. **Do not change the data path on an existing installation.**
- [Monitoring environment example](monitoring/.env.example): set the SMTP
  account Gatus sends alerts from, and the recipients.

Local `.env` files are gitignored. Keep secrets out of the example files.
Compose's `--env-file` supplies interpolation values; it does not inject all
of them into every container.

## Start the stacks

```sh
docker compose --env-file .env --env-file vpn/.env -f vpn/compose.yaml up -d --build
docker compose --env-file .env --env-file nextcloud/.env -f nextcloud/compose.yaml up -d
docker compose --env-file .env -f edge/compose.yaml up -d
docker compose --env-file .env --env-file monitoring/.env -f monitoring/compose.yaml up -d
```

Use the same flags with `config --quiet` to validate configuration, or with
`logs`, `ps`, and subsequent `up -d` commands. After changing shared values,
reapply both the VPN and edge stacks. Changing network addresses may require
recreating the VPN network and updating client settings.

[scripts/compose.sh](scripts/compose.sh) wraps these flags, passing any extra
arguments to `docker compose`:

```sh
scripts/compose.sh edge down
scripts/compose.sh vpn down
scripts/compose.sh vpn logs -f
```

`down` keeps named volumes (Pi-hole, WireGuard, and Caddy data); do not add
`-v` unless you intend to delete them.

Nextcloud AIO's setup interface is `https://HOST_IP:8080` (self-signed
certificate). Complete AIO setup using `nextcloud.BASE_DOMAIN` as the domain.
To move an existing installation to a new hostname, see
[Change the Nextcloud hostname](#change-the-nextcloud-hostname).

## Hostnames and routing

For `BASE_DOMAIN=surname.home.arpa`:

| URL                                   | Caddy upstream                                                      |
| ------------------------------------- | ------------------------------------------------------------------- |
| `https://nextcloud.surname.home.arpa` | Nextcloud at `localhost:11000`                                      |
| `https://pihole.surname.home.arpa`    | Pi-hole at `127.0.0.1:PIHOLE_UI_PORT`, redirecting `/` to `/admin/` |
| `https://wg.surname.home.arpa`        | wg-easy at `127.0.0.1:WG_UI_PORT`                                   |
| `https://status.surname.home.arpa`    | Gatus at `127.0.0.1:GATUS_UI_PORT`                                  |

Pi-hole's `FTLCONF_dns_hosts` supplies all A records, pointing at `HOST_IP`,
so browsers reach Caddy rather than individual containers. These records are
managed through Compose; edit `FTLCONF_dns_hosts` rather than the local DNS
records in the Pi-hole UI, since environment-managed settings are read-only there.

The admin and status sites reject clients outside Caddy's `private_ranges` (private
IPv4, IPv6 ULA, and loopback ranges). The admin sites still require their normal
application logins; the Gatus status page has no login. Nextcloud's access policy is unchanged. Caddy is intended to receive
client connections directly, not through another reverse proxy.

### Make clients use Pi-hole

- **LAN:** configure your router's DHCP DNS server as `HOST_IP`, then renew
  client leases. Pi-hole publishes TCP and UDP port 53 on this LAN address.
  Ensure no other service already occupies that address and port.
- **WireGuard:** in wg-easy, set client DNS to the shared `PIHOLE_IP` value
  (default `10.42.42.3`). Ensure client routes include both that address and
  `HOST_IP`; a full-tunnel profile normally does. Refresh/reimport existing
  client profiles after changing DNS or routes. The container IP
  `WG_CONTAINER_IP` is not the WireGuard client gateway or VPN endpoint.
- Browser secure DNS/DoH, OS private DNS, or an alternate public DNS server can
  bypass Pi-hole. Configure them appropriately if these names do not resolve.

Do not forward DNS port 53 or either UI backend port from your router to the
internet. Limit host firewall DNS access to your LAN and intended VPN clients.
Allow LAN/VPN clients to reach Caddy on TCP 443 (and TCP 80 for its HTTPS
redirects). Forward UDP 51820 only if remote WireGuard access is needed.
The WireGuard tunnel itself still uses its configured public endpoint and UDP
51820; `wg.BASE_DOMAIN` is the management UI, not a replacement tunnel endpoint.
Do not use a Pi-hole-only hostname to bootstrap the VPN from outside your LAN.

### Change the Nextcloud hostname

AIO stores its domain in its own configuration, so changing `BASE_DOMAIN` alone
does not move Nextcloud. Follow AIO's
[domain change steps](https://github.com/nextcloud/all-in-one#how-to-change-the-domain):

1. Create a backup in the AIO interface (`https://HOST_IP:8080`), then stop the
   containers there.
2. Set `BASE_DOMAIN` in the root `.env` and remove the old `DOMAIN_NAME`, then
   reapply the VPN and edge stacks so Pi-hole and Caddy serve the new names:

   ```sh
   scripts/compose.sh vpn up -d --build
   scripts/compose.sh edge up -d
   ```

3. Edit the `domain` value in AIO's configuration to the new
   `nextcloud.BASE_DOMAIN`:

   ```sh
   sudo docker run -it --rm --volume nextcloud_aio_mastercontainer:/mnt/docker-aio-config:rw \
     alpine sh -c "apk add --no-cache nano && nano /mnt/docker-aio-config/data/configuration.json"
   ```

4. Start the containers again in the AIO interface. AIO updates Nextcloud's
   trusted domain and URLs on startup.
5. Check that `dig @HOST_IP nextcloud.BASE_DOMAIN +short` returns `HOST_IP`
   and the new URL loads, then point desktop and mobile clients at it; the old
   hostname no longer resolves.

### Trust HTTPS certificates

All Caddy sites use `tls internal`, not public ACME certificates. Install
Caddy's root CA as a trusted certificate on each client (and in browsers with
separate trust stores). Copy the public root certificate from the running
container:

```sh
docker cp caddy:/data/caddy/pki/authorities/local/root.crt ./caddy-root.crt
```

Transfer and trust this certificate securely; do not copy the CA private key.
Remove the exported copy when finished. Keep the Caddy data volume so the CA
remains stable across container recreation. An existing device that already
trusts this Caddy CA should also trust the new sites.

## Monitoring

Gatus checks Nextcloud (`status.php`, including maintenance mode), the AIO
interface, the Pi-hole and wg-easy UIs through Caddy, and Pi-hole DNS (a local
record and an upstream lookup). After 3 consecutive failures it emails an alert,
then emails again once the check recovers. The `Internet` check is
dashboard-only, since email cannot go out while the connection is down.

- Gatus maps the service hostnames to `HOST_IP` itself, so a Pi-hole outage
  only fails the DNS checks. It skips certificate verification for Caddy's
  internal CA.
- Results are kept in memory to avoid SD card writes, so history resets when
  the container restarts.
- WireGuard's UDP tunnel is not checked directly; the wg-easy check only shows
  that the container is running.
- Gatus runs on the same host, so it cannot report the host itself going down.
- The host firewall must allow the Gatus Docker bridge to reach `HOST_IP` on
  TCP 443 and 8080 and on port 53.

## Verification

Replace the sample address and domain with your configured values:

```sh
# LAN DNS path; all three should return the host's LAN address.
dig @192.168.1.10 nextcloud.surname.home.arpa +short
dig @192.168.1.10 pihole.surname.home.arpa +short
dig @192.168.1.10 wg.surname.home.arpa +short

# Check the client's default DNS path too.
dig pihole.surname.home.arpa +short

# Test Caddy independently of client DNS, using the exported CA.
curl --cacert ./caddy-root.crt --resolve pihole.surname.home.arpa:443:192.168.1.10 \
  -I https://pihole.surname.home.arpa/
curl --cacert ./caddy-root.crt --resolve wg.surname.home.arpa:443:192.168.1.10 \
  -I https://wg.surname.home.arpa/
```

Expect a redirect to `/admin/` for Pi-hole and a wg-easy response or login
redirect. Open both sites in a browser on the LAN, then repeat over WireGuard.
If DNS works but HTTPS does not, check VPN routes, firewall rules, CA trust,
and the edge/VPN stack logs.

## Formatting

Shell scripts are formatted with [shfmt](https://github.com/mvdan/sh), and
YAML, Markdown and JSON with [Prettier](https://prettier.io). Shared editor
settings, including shfmt's options, live in [.editorconfig](.editorconfig).
Install [pre-commit](https://pre-commit.com) to run both on every commit:

```sh
pre-commit install
pre-commit run --all-files # format everything once
```
