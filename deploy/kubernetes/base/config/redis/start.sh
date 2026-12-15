#!/bin/sh
set -eu
umask 077
: "${REDIS_BOOKING_PRODUCER_PASSWORD:?missing producer credential}"
: "${REDIS_TICKET_WORKER_PASSWORD:?missing worker credential}"
stream=${STREAM:-seatly:booking.confirmed}
case "$stream" in
    *[!a-zA-Z0-9:._-]*) echo "Invalid stream name" >&2; exit 1 ;;
esac
hash_password() {
    printf '%s' "$1" | sha256sum | cut -d' ' -f1
}
cat > /run/seatly/users.acl <<EOF
user default off resetpass -@all
user booking_producer on #$(hash_password "$REDIS_BOOKING_PRODUCER_PASSWORD") ~$stream -@all +xadd +ping
user ticket_worker on #$(hash_password "$REDIS_TICKET_WORKER_PASSWORD") -@all +ping (~$stream +xreadgroup +xack +xautoclaim +xgroup|create +xinfo|groups +xpending +xlen) (~ticket:* +hset +hsetnx +hgetall +exists)
user probe on nopass -@all +ping +info
EOF
chown redis:redis /run/seatly/users.acl
unset REDIS_BOOKING_PRODUCER_PASSWORD REDIS_TICKET_WORKER_PASSWORD
exec docker-entrypoint.sh redis-server /etc/seatly/redis.conf
