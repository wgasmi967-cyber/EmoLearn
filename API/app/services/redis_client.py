"""
Redis Client Singleton — async wrapper for redis.asyncio
=========================================================
Provides async get/set/delete/exists with graceful fallback to in-memory
when Redis is unavailable.

TTL Defaults:
- Session data (knowledge state): 2 hours (7200 seconds)
- Quiz registry (question metadata): 24 hours (86400 seconds)
"""

import json
from typing import Any, Optional

import redis.asyncio as redis
from redis.exceptions import ConnectionError, RedisError
from asyncio import Lock

from app.utils.config import settings
from app.utils.logger import logger


# TTL constants (in seconds)
TTL_SESSION = 7200  # 2 hours
TTL_QUIZ_REGISTRY = 86400  # 24 hours


class RedisClient:
    """
    Async Redis client wrapper with connection pooling and graceful fallback.
    
    Falls back to in-memory dict when Redis is unavailable so the app
    remains functional during development or Redis outages.
    """

    _instance: Optional["RedisClient"] = None
    _client: Optional[redis.Redis] = None
    _in_memory_fallback: dict[str, tuple[str, float]] = {}  # key -> (value, expiry_ts)
    _list_fallback: dict[str, tuple[list[str], float]] = {}  # key -> (values, expiry_ts)
    _lock: Lock = Lock()  # protects in-memory fallback

    def __new__(cls) -> "RedisClient":
        if cls._instance is None:
            cls._instance = super().__new__(cls)
        return cls._instance

    async def initialize(self) -> Optional[redis.Redis]:
        """
        Initialize the Redis connection pool once at startup.

        If Redis is unavailable, the client stays on the in-memory fallback
        without retrying on every request.
        """
        if self._client is None:
            redis_url = getattr(settings, "REDIS_URL", None)
            if not redis_url:
                if getattr(settings, "REQUIRE_REDIS", False):
                    raise RuntimeError("REDIS_URL not configured while REQUIRE_REDIS=true")
                logger.warning("REDIS_URL not configured, using in-memory fallback")
                return None
            try:
                self._client = redis.from_url(
                    redis_url,
                    encoding="utf-8",
                    decode_responses=True,
                    socket_connect_timeout=5,
                    socket_timeout=5,
                )
                # Test connection
                await self._client.ping()
                logger.info("Redis connection established")
            except (ConnectionError, RedisError) as e:
                if getattr(settings, "REQUIRE_REDIS", False):
                    raise RuntimeError(f"Redis connection failed while REQUIRE_REDIS=true: {e}") from e
                logger.warning(f"Redis connection failed: {e}, using in-memory fallback")
                self._client = None
        return self._client

    async def _get_client(self) -> Optional[redis.Redis]:
        """Return the cached Redis client, if initialized."""
        return self._client

    async def get(self, key: str) -> Optional[str]:
        """
        Get value by key.
        Returns None if key doesn't exist or Redis unavailable.
        """
        client = await self._get_client()
        
        if client is None:
            # In-memory fallback
            return await self._get_from_memory(key)
        
        try:
            return await client.get(key)
        except RedisError as e:
            logger.warning(f"Redis GET error for key '{key}': {e}")
            return await self._get_from_memory(key)

    async def set(
        self,
        key: str,
        value: str,
        ttl: Optional[int] = None,
    ) -> bool:
        """
        Set key-value with optional TTL (defaults to TTL_SESSION).
        Returns True on success, False on failure.
        """
        client = await self._get_client()
        
        if client is None:
            # In-memory fallback
            return await self._set_to_memory(key, value, ttl or TTL_SESSION)
        
        try:
            if ttl:
                await client.setex(key, ttl, value)
            else:
                await client.set(key, value)
            return True
        except RedisError as e:
            logger.warning(f"Redis SET error for key '{key}': {e}")
            return await self._set_to_memory(key, value, ttl or TTL_SESSION)

    async def delete(self, key: str) -> bool:
        """Delete key. Returns True on success."""
        client = await self._get_client()
        
        if client is None:
            self._in_memory_fallback.pop(key, None)
            self._list_fallback.pop(key, None)
            return True
        
        try:
            result = await client.delete(key)
            return result > 0
        except RedisError as e:
            logger.warning(f"Redis DELETE error for key '{key}': {e}")
            self._in_memory_fallback.pop(key, None)
            self._list_fallback.pop(key, None)
            return True

    async def exists(self, key: str) -> bool:
        """Check if key exists. Returns True if present."""
        client = await self._get_client()
        
        if client is None:
            return (await self._get_from_memory(key)) is not None or (await self._get_list_from_memory(key)) is not None
        
        try:
            result = await client.exists(key)
            return result > 0
        except RedisError as e:
            logger.warning(f"Redis EXISTS error for key '{key}': {e}")
            return (await self._get_from_memory(key)) is not None or (await self._get_list_from_memory(key)) is not None

    async def rpush(self, key: str, *values: str, ttl: Optional[int] = None) -> int:
        """Append one or more values to the right side of a list."""
        client = await self._get_client()

        if client is None:
            return await self._rpush_to_memory(key, *values, ttl=ttl or TTL_SESSION)

        try:
            result = await client.rpush(key, *values)
            if ttl:
                await client.expire(key, ttl)
            return int(result)
        except RedisError as e:
            logger.warning(f"Redis RPUSH error for key '{key}': {e}")
            return await self._rpush_to_memory(key, *values, ttl=ttl or TTL_SESSION)

    async def lpop(self, key: str) -> Optional[str]:
        """Pop a value from the left side of a list."""
        client = await self._get_client()

        if client is None:
            return await self._lpop_from_memory(key)

        try:
            return await client.lpop(key)
        except RedisError as e:
            logger.warning(f"Redis LPOP error for key '{key}': {e}")
            return await self._lpop_from_memory(key)

    async def llen(self, key: str) -> int:
        """Return list length."""
        client = await self._get_client()

        if client is None:
            values = await self._get_list_from_memory(key)
            return len(values) if values else 0

        try:
            return int(await client.llen(key))
        except RedisError as e:
            logger.warning(f"Redis LLEN error for key '{key}': {e}")
            values = await self._get_list_from_memory(key)
            return len(values) if values else 0

    async def expire(self, key: str, ttl: int) -> bool:
        """Set a TTL for a key."""
        client = await self._get_client()

        if client is None:
            async with self._lock:
                if key in self._in_memory_fallback:
                    value, _ = self._in_memory_fallback[key]
                    import time
                    self._in_memory_fallback[key] = (value, time.time() + ttl)
                    return True
                if key in self._list_fallback:
                    values, _ = self._list_fallback[key]
                    import time
                    self._list_fallback[key] = (values, time.time() + ttl)
                    return True
                return False

        try:
            return bool(await client.expire(key, ttl))
        except RedisError as e:
            logger.warning(f"Redis EXPIRE error for key '{key}': {e}")
            return False

    # -------------------------------------------------------------------------
    # In-memory fallback helpers (for when Redis is unavailable)
    # -------------------------------------------------------------------------

    @classmethod
    async def _get_from_memory(cls, key: str) -> Optional[str]:
        """Get from in-memory fallback, checking expiry (thread-safe)."""
        import time
        async with cls._lock:
            entry = cls._in_memory_fallback.get(key)
            if entry is None:
                return None
            value, expiry_ts = entry
            if time.time() > expiry_ts:
                cls._in_memory_fallback.pop(key, None)
                return None
            return value

    @classmethod
    async def _set_to_memory(cls, key: str, value: str, ttl: int) -> bool:
        """Set to in-memory fallback with TTL (thread-safe)."""
        import time
        async with cls._lock:
            cls._in_memory_fallback[key] = (value, time.time() + ttl)
        return True

    @classmethod
    async def _get_list_from_memory(cls, key: str) -> Optional[list[str]]:
        """Get list from in-memory fallback, checking expiry (thread-safe)."""
        import time
        async with cls._lock:
            entry = cls._list_fallback.get(key)
            if entry is None:
                return None
            values, expiry_ts = entry
            if time.time() > expiry_ts:
                cls._list_fallback.pop(key, None)
                return None
            return list(values)

    @classmethod
    async def _rpush_to_memory(cls, key: str, *values: str, ttl: int) -> int:
        """Append values to the in-memory fallback list."""
        import time
        async with cls._lock:
            existing, _ = cls._list_fallback.get(key, ([], 0.0))
            next_values = list(existing)
            next_values.extend(values)
            cls._list_fallback[key] = (next_values, time.time() + ttl)
            return len(next_values)

    @classmethod
    async def _lpop_from_memory(cls, key: str) -> Optional[str]:
        """Pop from the in-memory fallback list."""
        import time
        async with cls._lock:
            entry = cls._list_fallback.get(key)
            if entry is None:
                return None
            values, expiry_ts = entry
            if time.time() > expiry_ts:
                cls._list_fallback.pop(key, None)
                return None
            if not values:
                return None
            next_values = list(values)
            value = next_values.pop(0)
            cls._list_fallback[key] = (next_values, expiry_ts)
            return value

    # -------------------------------------------------------------------------
    # JSON convenience methods
    # -------------------------------------------------------------------------

    async def get_json(self, key: str) -> Optional[dict[str, Any]]:
        """Get JSON-decoded value."""
        value = await self.get(key)
        if value:
            try:
                return json.loads(value)
            except json.JSONDecodeError as e:
                logger.warning(f"JSON decode error for key '{key}': {e}")
        return None

    async def set_json(
        self,
        key: str,
        value: dict[str, Any],
        ttl: Optional[int] = None,
    ) -> bool:
        """Set JSON-encoded value."""
        try:
            json_str = json.dumps(value)
            return await self.set(key, json_str, ttl)
        except (TypeError, ValueError) as e:
            logger.warning(f"JSON encode error for key '{key}': {e}")
            return False

    async def close(self) -> None:
        """Close Redis connection pool."""
        if self._client:
            await self._client.close()
            self._client = None
            logger.info("Redis connection closed")


# Module-level convenience functions using singleton
_redis_client: Optional[RedisClient] = None


async def get_redis() -> RedisClient:
    """Get or create the Redis client singleton."""
    global _redis_client
    if _redis_client is None:
        _redis_client = RedisClient()
    return _redis_client


async def close_redis() -> None:
    """Close the Redis connection."""
    global _redis_client
    if _redis_client:
        await _redis_client.close()
        _redis_client = None
