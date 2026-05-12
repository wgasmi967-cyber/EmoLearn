"""
tests/test_generation_memory.py
───────────────────────────────────────────────────────────
Unit and integration tests for Generation Memory Service.

COVERAGE:
  - GenerationMemory class serialization/deserialization
  - FIFO eviction for concepts and formulations
  - Redis integration (mocked)
  - Formulation extraction from question type
───────────────────────────────────────────────────────────
"""

import pytest

from app.services.generation_memory import (
    GenerationMemory,
    get_generation_memory,
    initialize_generation_memory,
    append_generation_metadata,
    clear_generation_memory,
    build_avoidance_constraints,
    extract_formulation_from_question_type,
    MAX_CONCEPTS,
    MAX_FORMULATIONS,
)


# ── GenerationMemory class tests ──────────────────────────────────────────────

def test_generation_memory_initialization():
    """Test GenerationMemory initializes with empty lists."""
    mem = GenerationMemory()
    assert mem.recent_concepts == []
    assert mem.recent_formulations == []


def test_generation_memory_from_dict():
    """Test deserialization from dict."""
    data = {
        "recent_concepts": ["concept1", "concept2"],
        "recent_formulations": ["definition", "application"],
    }
    mem = GenerationMemory.from_dict(data)
    assert mem.recent_concepts == ["concept1", "concept2"]
    assert mem.recent_formulations == ["definition", "application"]


def test_generation_memory_to_dict():
    """Test serialization to dict."""
    mem = GenerationMemory(
        recent_concepts=["concept1"],
        recent_formulations=["definition"],
    )
    data = mem.to_dict()
    assert data == {
        "recent_concepts": ["concept1"],
        "recent_formulations": ["definition"],
    }


def test_append_concept_unique():
    """Test appending unique concepts."""
    mem = GenerationMemory()
    mem.append_concept("rsa")
    mem.append_concept("aes")
    assert mem.recent_concepts == ["rsa", "aes"]


def test_append_concept_duplicate_ignored():
    """Test duplicate concepts are ignored, not re-added."""
    mem = GenerationMemory()
    mem.append_concept("rsa")
    mem.append_concept("aes")
    mem.append_concept("rsa")  # duplicate
    assert mem.recent_concepts == ["rsa", "aes"]


def test_append_concept_fifo_eviction():
    """Test FIFO eviction when exceeding max concepts."""
    mem = GenerationMemory()
    for i in range(MAX_CONCEPTS + 2):
        mem.append_concept(f"concept_{i}")
    assert len(mem.recent_concepts) == MAX_CONCEPTS
    assert "concept_0" not in mem.recent_concepts
    assert "concept_5" in mem.recent_concepts


def test_append_formulation_unique():
    """Test appending unique formulations."""
    mem = GenerationMemory()
    mem.append_formulation("definition")
    mem.append_formulation("application")
    assert mem.recent_formulations == ["definition", "application"]


def test_append_formulation_duplicate_ignored():
    """Test duplicate formulations are ignored."""
    mem = GenerationMemory()
    mem.append_formulation("definition")
    mem.append_formulation("application")
    mem.append_formulation("definition")  # duplicate
    assert mem.recent_formulations == ["definition", "application"]


def test_append_formulation_fifo_eviction():
    """Test FIFO eviction when exceeding max formulations."""
    mem = GenerationMemory()
    formulations = ["definition", "application", "comparison", "reasoning", "completion", "scenario", "definition"]
    for f in formulations:
        mem.append_formulation(f)
    assert len(mem.recent_formulations) == MAX_FORMULATIONS


def test_clear():
    """Test clear removes all entries."""
    mem = GenerationMemory()
    mem.append_concept("rsa")
    mem.append_formulation("definition")
    mem.clear()
    assert mem.recent_concepts == []
    assert mem.recent_formulations == []


# ── Formulation extraction tests ──────────────────────────────────────────

@pytest.mark.parametrize("question_type,expected", [
    ("radio", "application"),
    ("multiple_choice", "application"),
    ("prompt", "reasoning"),
    ("fill_blank", "completion"),
    ("RADIO", "application"),  # case insensitive
    ("unknown_type", "definition"),  # fallback
    ("", "definition"),  # empty fallback
])
def test_extract_formulation_from_question_type(question_type, expected):
    """Test formulation mapping from question type."""
    result = extract_formulation_from_question_type(question_type)
    assert result == expected


# ── Avoidance constraints tests ────────────────────────────────────────────────

def test_build_avoidance_constraints_empty_memory():
    """Test empty memory produces empty string."""
    mem = GenerationMemory()
    result = build_avoidance_constraints(mem)
    assert result == ""


def test_build_avoidance_constraints_none_memory():
    """Test None memory produces empty string."""
    result = build_avoidance_constraints(None)
    assert result == ""


def test_build_avoidance_constraints_with_concepts():
    """Test constraints with concepts only."""
    mem = GenerationMemory(recent_concepts=["rsa", "aes"])
    result = build_avoidance_constraints(mem)
    assert "AVOID previously covered concepts" in result
    assert "rsa" in result
    assert "aes" in result


def test_build_avoidance_constraints_with_formulations():
    """Test constraints with formulations only."""
    mem = GenerationMemory(recent_formulations=["definition", "application"])
    result = build_avoidance_constraints(mem)
    assert "AVOID recently used formulations" in result
    assert "definition" in result
    assert "application" in result


def test_build_avoidance_constraints_with_both():
    """Test constraints with both concepts and formulations."""
    mem = GenerationMemory(
        recent_concepts=["rsa"],
        recent_formulations=["definition"],
    )
    result = build_avoidance_constraints(mem)
    assert "AVOID previously covered concepts" in result
    assert "AVOID recently used formulations" in result


# ── Redis integration tests (mocked) ────────────────────────────────────────────

class MockRedis:
    """Synchronous mock Redis client for testing."""

    def __init__(self):
        self._storage = {}

    async def get(self, key: str):
        return self._storage.get(key)

    async def set(self, key: str, value: str, ttl=None):
        self._storage[key] = value
        return True

    async def delete(self, key: str):
        if key in self._storage:
            del self._storage[key]
            return True
        return False

    async def get_json(self, key: str):
        import json
        val = self._storage.get(key)
        if val:
            return json.loads(val)
        return None

    async def set_json(self, key: str, value: dict, ttl=None):
        import json
        self._storage[key] = json.dumps(value)
        return True


@pytest.mark.asyncio
async def test_initialize_generation_memory():
    """Test initializing generation memory in Redis."""
    mock_redis = MockRedis()
    memory = await initialize_generation_memory(mock_redis, "session_123")

    assert memory.recent_concepts == []
    assert memory.recent_formulations == []


@pytest.mark.asyncio
async def test_get_generation_memory():
    """Test reading generation memory from Redis."""
    import json
    mock_redis = MockRedis()
    mock_redis._storage = {
        "session:session_123:generation_memory": json.dumps({
            "recent_concepts": ["rsa"],
            "recent_formulations": ["definition"],
        })
    }

    memory = await get_generation_memory(mock_redis, "session_123")
    assert memory is not None
    assert memory.recent_concepts == ["rsa"]


@pytest.mark.asyncio
async def test_get_generation_memory_not_found():
    """Test reading non-existent memory returns None."""
    mock_redis = MockRedis()
    memory = await get_generation_memory(mock_redis, "nonexistent_session")
    assert memory is None


@pytest.mark.asyncio
async def test_append_generation_metadata():
    """Test appending metadata to memory."""
    mock_redis = MockRedis()
    result = await append_generation_metadata(mock_redis, "session_123", "rsa", "definition")
    assert result is not None
    assert "rsa" in result.recent_concepts
    assert "definition" in result.recent_formulations


@pytest.mark.asyncio
async def test_append_generation_metadata_updates_existing():
    """Test appending to existing memory."""
    import json
    mock_redis = MockRedis()
    mock_redis._storage = {
        "session:session_123:generation_memory": json.dumps({
            "recent_concepts": ["rsa"],
            "recent_formulations": ["definition"],
        })
    }

    memory = await get_generation_memory(mock_redis, "session_123")
    assert memory is not None

    result = await append_generation_metadata(mock_redis, "session_123", "aes", "application")
    assert result is not None
    assert "rsa" in result.recent_concepts
    assert "aes" in result.recent_concepts


@pytest.mark.asyncio
async def test_clear_generation_memory():
    """Test clearing generation memory."""
    import json
    mock_redis = MockRedis()
    mock_redis._storage = {
        "session:session_123:generation_memory": json.dumps({
            "recent_concepts": ["rsa"],
            "recent_formulations": ["definition"],
        })
    }
    await clear_generation_memory(mock_redis, "session_123")

    result = await mock_redis.get("session:session_123:generation_memory")
    assert result is None


# ── End-to-end scenarios ─────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_full_generation_memory_lifecycle():
    """Test complete lifecycle: init → read → append → read → clear."""
    mock_redis = MockRedis()

    # 1. Initialize
    memory = await initialize_generation_memory(mock_redis, "session_abc")
    assert memory.recent_concepts == []

    # 2. Append first generation
    memory = await append_generation_metadata(mock_redis, "session_abc", "rsa", "definition")
    assert "rsa" in memory.recent_concepts
    assert "definition" in memory.recent_formulations

    # 3. Append second generation
    memory = await append_generation_metadata(mock_redis, "session_abc", "aes", "application")
    assert "rsa" in memory.recent_concepts
    assert "aes" in memory.recent_concepts

    # 4. Build constraints
    constraints = build_avoidance_constraints(memory)
    assert "rsa" in constraints
    assert "aes" in constraints

    # 5. Clear
    await clear_generation_memory(mock_redis, "session_abc")
    memory = await get_generation_memory(mock_redis, "session_abc")
    assert memory is None