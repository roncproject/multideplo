#!/bin/sh

# 1. Start Nginx reverse proxy daemon in the background. The master process
#    stays root only to bind port 80; its workers drop to the nginx user.
nginx

# 2. Start App 1 (Hardened Hack Game) as an unprivileged user with Seed 20
#    and 512MB of heap.
su-exec app java -Dserver.port=8081 -Xmx512m -jar /app/app1.jar --SEED 20 &
JAVA_PID=$!

stop() {
    nginx -s quit 2>/dev/null
    kill "$JAVA_PID" 2>/dev/null
    wait "$JAVA_PID" 2>/dev/null
}
trap 'stop; exit 0' TERM INT

# 3. Supervise both. If either dies the container exits non-zero so Docker /
#    Elastic Beanstalk restarts it, instead of staying "up" while serving
#    nothing (e.g. nginx dead, java alive).
nginx_alive() {
    # busybox "kill -0 ''" succeeds, so require a non-empty pidfile first
    [ -s /run/nginx/nginx.pid ] && kill -0 "$(cat /run/nginx/nginx.pid)" 2>/dev/null
}

while kill -0 "$JAVA_PID" 2>/dev/null && nginx_alive; do
    sleep 2
done

echo "A supervised process exited - stopping container" >&2
stop
exit 1
