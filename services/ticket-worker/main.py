import os
import signal
from threading import Event, Thread

import redis
from redis.backoff import NoBackoff
from redis.retry import Retry

from management import management_server
from worker import Worker


def main():
    # The consumer blocks for five seconds on an empty stream.
    with redis.Redis(
        host=os.getenv("REDIS_HOST", "redis"), port=int(os.getenv("REDIS_PORT", "6379")),
        username=os.getenv("REDIS_USERNAME", "ticket_worker"), password=os.environ["REDIS_PASSWORD"],
        decode_responses=True, encoding_errors="replace", socket_connect_timeout=1,
        socket_timeout=6, retry=Retry(NoBackoff(), 0),
    ) as client:
        worker = Worker(client)
        stop = Event()
        for sig in (signal.SIGTERM, signal.SIGINT):
            signal.signal(sig, lambda *_: stop.set())
        with management_server(worker, int(os.getenv("MANAGEMENT_PORT", "8081"))) as server:
            http = Thread(target=server.serve_forever)
            http.start()
            worker.log("info", "worker started")
            try:
                worker.consume(stop)
            finally:
                server.shutdown()
                http.join()


if __name__ == "__main__":
    main()
