---
title: cloudflared on OpenBSD
date: 2026-12-30
draft: true
---

My build of cloudflared 2026.12.2 for OpenBSD, tested on 8.0/amd64. Upstream doesn't compile there, and Cloudflare publishes no OpenBSD binaries.

Source
:   Branch `openbsd-2026.12.2` of <https://github.com/jfin4/cloudflared>: the upstream release, a commit with the code changes, and a commit with this directory.

This directory
:   `openbsd/` holds this document and the service script, `cloudflared.rc`.

## Build {#build}

On the OpenBSD machine:

``` {.sh}
doas pkg_add go git
git clone --depth 1 -b openbsd-2026.12.2 https://github.com/jfin4/cloudflared
cd cloudflared
export CGO_ENABLED=0 GOTOOLCHAIN=auto
go build -trimpath -ldflags "-X main.Version=2026.12.2" ./cmd/cloudflared
./cloudflared --version
```

- `GOTOOLCHAIN=auto` lets Go download 1.27.5, which cloudflared requires. OpenBSD 8.0 packages 1.27.1 and blocks the download by default.
- `CGO_ENABLED=0` avoids needing the `comp80` set.
- If `/tmp` fills up, point `GOTMPDIR` at a larger partition.

To build on the Linux box instead, install Go 1.27.5 or later, add `GOOS=openbsd GOARCH=amd64` before `go build`, and copy the binary over.

## Install {#install}

As root, in the `cloudflared` source directory on the OpenBSD machine:

``` {.sh}
## binary and service script
install -o root -g bin -m 755 cloudflared /usr/local/bin/
install -o root -g wheel -m 555 openbsd/cloudflared.rc /etc/rc.d/cloudflared

## service user
useradd -d /var/empty -s /sbin/nologin -L daemon \
    -c "Cloudflare Tunnel" _cloudflared

## tunnel token, readable only by root and the service
install -d -o root -g _cloudflared -m 750 /etc/cloudflared
install -o root -g _cloudflared -m 640 /dev/null /etc/cloudflared/token
vi /etc/cloudflared/token

## open file limit: the default maximum of 1024 is low for a proxy
cat > /etc/login.conf.d/cloudflared <<'END'
cloudflared:\
	:openfiles-cur=4096:\
	:openfiles-max=4096:\
	:tc=daemon:
END

rcctl enable cloudflared
rcctl start cloudflared
tail -f /var/log/daemon
```

Look for `Registered tunnel connection` in the log.

The token comes from the Cloudflare dashboard. To use a config file instead:

``` {.sh}
rcctl set cloudflared flags \
    "tunnel --no-autoupdate --config /etc/cloudflared/config.yml run"
```

If `pf` filters outbound traffic, allow 7844 over UDP and TCP, and 443 over TCP.

## What to expect {#limits}

- **`cloudflared service install` and `cloudflared update` don't work.** Use the steps here instead.
- **Ping through a private network route doesn't work.** The startup warning `ICMP proxy feature is disabled` is normal.
- **Large UDP packets may be dropped.** Over QUIC, private network UDP packets above roughly 1200 bytes may not get through.
- **`cloudflared tunnel diag` can't collect logs** unless cloudflared runs with `--logfile`. The logs are in `/var/log/daemon`.
- **Pre-checks may report `region2` as failed** if the machine has an IPv6 address but no working IPv6 route. If the tunnel registers, ignore it, or add `--edge-ip-version 4` after `tunnel` in the flags.

## Still to check {#unverified}

I haven't confirmed these on a real deployment:

- The service with a real tunnel token. So far it has only been shown to read the token file.
- A web page loading through the tunnel. Test tunnels registered over QUIC and HTTP/2, but Cloudflare never created DNS records for their temporary hostnames. A tunnel from Linux had the same problem.
- A connection to Cloudflare over IPv6. The fix has only been tested over loopback.
- A full `cloudflared access` login. Only its unit tests have run.

## Update to a new release {#update}

On the Linux box, move the OpenBSD commits onto the new tag:

``` {.sh}
cd ~/projects/cloudflare-tunnel/cloudflared
old=2026.12.2    # the current release
new=2027.1.0     # the new release
git fetch --depth 1 upstream tag $new
git switch -c openbsd-$new $new
git cherry-pick $old..openbsd-$old
git push -u origin openbsd-$new
```

On the OpenBSD machine, clone the new branch and run the tests before building:

``` {.sh}
ulimit -n 1024
CGO_ENABLED=0 GOTOOLCHAIN=auto go test ./...
```

Only `ingress` should fail, on four ICMP tests: `TestICMPRouterEcho`, `TestTraceICMPRouterEcho`, `TestConcurrentRequestsToSameDst` and `TestICMPRouterRejectNotEcho`. Don't rely on a clean compile alone: two of the bugs below showed up only when the tests ran on OpenBSD.

Two upstream tests occasionally fail for reasons unrelated to OpenBSD, so rerun them before investigating: `TestStartupSkipsBootstrap` (hangs) and `TestGracefulShutdownHTTP2`.

Then update the version numbers in this document, [build](#build), install the binary, and run `rcctl restart cloudflared`.

## What the code changes fix {#changes}

| Problem on OpenBSD | Cause | Fix |
|:-------------------|:----------------|:----------------|
| Doesn't compile | No diagnostics code for OpenBSD, and `createTokenFile` is undefined | Added a `sysctl(2)` collector and the missing definition |
| QUIC can't reach IPv6 addresses | OpenBSD has no sockets that handle both IPv4 and IPv6 | Open `udp4` or `udp6` to match the address, as on macOS |
| Full-size UDP datagrams rejected | quic-go can't set the "don't fragment" bit, so packets stay at their initial size | Use the smaller Windows limits |
| `cloudflared access` login always fails | gopsutil can't read a process's start time | Read it from `sysctl(2)` |
| Updater has nothing to download | No official OpenBSD binaries | Print a message and do nothing |

: Problems and fixes

## Upstream bug worth knowing about {#upstream-bug}

cloudflared can hang if a connection closes cleanly just as it registers. `Supervisor.initialize` returns with no active tunnels, and `runConnections` then waits forever. It happens on Linux too, and my branch doesn't fix it. If the service is running but the tunnel is down and the log is silent, try `rcctl restart cloudflared`.
