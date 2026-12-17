"""Bounded, process-local sliding-window limits for the backend prototype."""

import math
import time
from collections import deque
from threading import Lock
from typing import Callable

from fastapi import HTTPException, Request


class SlidingWindowLimiter:
    def __init__(
        self,
        max_keys: int = 10000,
        clock: Callable[[], float] = time.monotonic,
    ):
        if max_keys < 1:
            raise ValueError("max_keys must be positive")
        self.max_keys = max_keys
        self.clock = clock
        self._buckets: dict[tuple[str, str, int], deque[float]] = {}
        self._lock = Lock()
        self._last_cleanup = float("-inf")

    def _cleanup(self, now: float) -> None:
        expired = [
            key for key, hits in self._buckets.items()
            if not hits or hits[-1] <= now - key[2]
        ]
        for key in expired:
            del self._buckets[key]
        self._last_cleanup = now

    def check(
        self, scope: str, client: str, limit: int, window_seconds: int = 60
    ) -> int | None:
        """Return None if accepted, otherwise Retry-After seconds."""
        if limit < 1 or window_seconds < 1:
            raise ValueError("limit and window must be positive")
        key = (scope, client, window_seconds)
        with self._lock:
            now = self.clock()
            if now - self._last_cleanup >= 60:
                self._cleanup(now)

            hits = self._buckets.get(key)
            if hits is None:
                if len(self._buckets) >= self.max_keys:
                    # Do not evict active counters to admit new clients.
                    self._cleanup(now)
                    if len(self._buckets) >= self.max_keys:
                        return 60
                hits = deque()
                self._buckets[key] = hits

            while hits and hits[0] <= now - window_seconds:
                hits.popleft()

            if len(hits) >= limit:
                return max(1, math.ceil(hits[0] + window_seconds - now))

            hits.append(now)
            return None


limiter = SlidingWindowLimiter()


def rate_limit(scope: str, limit: int, window_seconds: int = 60):
    def dependency(request: Request) -> None:
        # Do not read arbitrary X-Forwarded-For headers here.
        client = request.client.host if request.client else "unknown"
        retry_after = limiter.check(scope, client, limit, window_seconds)
        if retry_after is not None:
            raise HTTPException(
                status_code=429,
                detail="Too many requests. Please try again later.",
                headers={"Retry-After": str(retry_after)},
            )
    return dependency


limit_login = rate_limit("login", 10)
limit_register = rate_limit("register", 5)
limit_report = rate_limit("report", 10)
limit_route = rate_limit("route", 60)
limit_nearest_node = rate_limit("nearest_node", 120)
