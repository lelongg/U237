#!/usr/bin/env python3
"""TCP proxy that delays each direction by a fixed latency plus random jitter.

usage: latency_proxy.py <listen_port> <target_port> <one_way_ms> [jitter_ms]
"""
import asyncio
import random
import sys


async def pipe(reader, writer, delay, jitter):
    loop = asyncio.get_running_loop()
    queue = asyncio.Queue()

    async def send():
        try:
            while (item := await queue.get()) is not None:
                due, data = item
                await asyncio.sleep(max(0.0, due - loop.time()))
                writer.write(data)
                await writer.drain()
        finally:
            writer.close()

    sender = asyncio.create_task(send())
    last = 0.0
    try:
        while data := await reader.read(65536):
            last = max(last, loop.time() + (delay + random.uniform(0, jitter)) / 1000)
            queue.put_nowait((last, data))
    finally:
        queue.put_nowait(None)
        await asyncio.gather(sender, return_exceptions=True)


async def main():
    listen, target, delay = int(sys.argv[1]), int(sys.argv[2]), float(sys.argv[3])
    jitter = float(sys.argv[4]) if len(sys.argv) > 4 else 0.0

    async def handle(client_r, client_w):
        server_r, server_w = await asyncio.open_connection("127.0.0.1", target)
        await asyncio.gather(
            pipe(client_r, server_w, delay, jitter),
            pipe(server_r, client_w, delay, jitter),
            return_exceptions=True,
        )

    server = await asyncio.start_server(handle, "127.0.0.1", listen)
    print(f"latency proxy :{listen} -> :{target}, {delay} ms + {jitter} ms jitter", flush=True)
    async with server:
        await server.serve_forever()


asyncio.run(main())
