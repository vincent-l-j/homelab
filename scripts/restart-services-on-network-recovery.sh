#!/bin/bash
# Ping Cloudflare DNS to check internet
if ! ping -c 1 1.1.1.1 &> /dev/null; then
    echo "Network down, waiting..."
    sleep 30
    # If network is back up, kickstart Caddy and Nextcloud
    if ping -c 1 1.1.1.1 &> /dev/null; then
        echo "Network recovered. Restarting Caddy and Nextcloud..."
        docker restart caddy nextcloud-aio-mastercontainer
    fi
fi
