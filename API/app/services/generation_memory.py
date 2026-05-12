"""
app/services/generation_memory.py
───────────────────────────────────────────────────────────
Generation Memory Service — session-scoped memory for question generation diversity.

RESPONSIBILITIES:
  - Initialize session generation memory in Redis
  - Read memory before question generation
  - Append new generation metadata after successful generation
  - Enforce bounded FIFO window (max 5 concepts, 5 formulations)
  - Clear memory on session end

MEMORY SCHEMA (Redis key: session:{session_id}:generation_memory):
{
    "recent_concepts": ["concept1", "concept2", ...],  # max 5
    "recent_formulations": ["definition", "application", ...]  # max 5
}

CONSTRAINTS:
  - Session-scoped only (TTL matches session lifecycle: 7200s)
  - Do NOT interfere with adaptation engine, difficulty logic, RL policies
  - Only for generation diversity, not hard-blocking
───────────────────────────────────────────────────────────
"""

import json
from typing import Optional
from collections import deque

from app.services.redis_client import RedisClient, get_redis, TTL_SESSION
from app.utils.logger import logger


MAX_CONCEPTS = 5
MAX_FORMULATIONS = 5

FORMULATION_LABELS = frozenset({
    "definition",
    "application",
    "comparison",
    "reasoning",
    "completion",
    "scenario",
})


def _make_memory_key(session_id: str) -> str:
    """Generate Redis key for session generation memory."""
    return f"session:{session_id}:generation_memory"


class GenerationMemory:
    """
    In-memory representation of generation memory.
    Used for serialization/deserialization.
    """

    def __init__(
        self,
        recent_concepts: Optional[list[str]] = None,
        recent_formulations: Optional[list[str]] = None,
    ):
        self.recent_concepts = list(recent_concepts) if recent_concepts else []
        self.recent_formulations = list(recent_formulations) if recent_formulations else []

    def to_dict(self) -> dict:
        return {
            "recent_concepts": self.recent_concepts,
            "recent_formulations": self.recent_formulations,
        }

    @classmethod
    def from_dict(cls, data: dict) -> "GenerationMemory":
        return cls(
            recent_concepts=data.get("recent_concepts", []),
            recent_formulations=data.get("recent_formulations", []),
        )

    def append_concept(self, concept: str) -> None:
        if concept not in self.recent_concepts:
            self.recent_concepts.append(concept)
            if len(self.recent_concepts) > MAX_CONCEPTS:
                self.recent_concepts.pop(0)

    def append_formulation(self, formulation: str) -> None:
        if formulation not in self.recent_formulations:
            self.recent_formulations.append(formulation)
            if len(self.recent_formulations) > MAX_FORMULATIONS:
                self.recent_formulations.pop(0)

    def clear(self) -> None:
        self.recent_concepts.clear()
        self.recent_formulations.clear()


async def get_generation_memory(
    redis_client: RedisClient,
    session_id: str,
) -> Optional[GenerationMemory]:
    """
    Read generation memory for a session.

    Args:
        redis_client: Redis client instance
        session_id: Session identifier

    Returns:
        GenerationMemory instance or None if not found
    """
    key = _make_memory_key(session_id)
    data = await redis_client.get_json(key)

    if data is None:
        return None

    try:
        return GenerationMemory.from_dict(data)
    except (TypeError, ValueError) as e:
        logger.warning(f"Failed to deserialize generation memory: {e}")
        return None


async def initialize_generation_memory(
    redis_client: RedisClient,
    session_id: str,
) -> GenerationMemory:
    """
    Initialize empty generation memory for a session.

    Args:
        redis_client: Redis client instance
        session_id: Session identifier

    Returns:
        Newly created GenerationMemory instance
    """
    key = _make_memory_key(session_id)
    memory = GenerationMemory()

    await redis_client.set_json(key, memory.to_dict(), ttl=TTL_SESSION)
    logger.debug(f"Initialized generation memory for session={session_id}")

    return memory


async def append_generation_metadata(
    redis_client: RedisClient,
    session_id: str,
    concept: str,
    formulation: str,
) -> Optional[GenerationMemory]:
    """
    Append new generation metadata to session memory.

    Args:
        redis_client: Redis client instance
        session_id: Session identifier
        concept: Generated concept label
        formulation: Formulation label

    Returns:
        Updated GenerationMemory or None on error
    """
    memory = await get_generation_memory(redis_client, session_id)

    if memory is None:
        memory = GenerationMemory()

    memory.append_concept(concept)
    memory.append_formulation(formulation)

    key = _make_memory_key(session_id)
    await redis_client.set_json(key, memory.to_dict(), ttl=TTL_SESSION)

    logger.debug(
        f"Appended generation metadata | session={session_id} | "
        f"concept={concept} | formulation={formulation}"
    )

    return memory


async def clear_generation_memory(
    redis_client: RedisClient,
    session_id: str,
) -> bool:
    """
    Clear generation memory for a session.

    Args:
        redis_client: Redis client instance
        session_id: Session identifier

    Returns:
        True if cleared successfully
    """
    key = _make_memory_key(session_id)
    result = await redis_client.delete(key)
    logger.debug(f"Cleared generation memory for session={session_id}")
    return result


def build_avoidance_constraints(
    memory: Optional[GenerationMemory],
) -> str:
    """
    Build avoidance constraints string for prompt injection.

    Args:
        memory: GenerationMemory instance or None

    Returns:
        Formatted avoidance constraints string, or empty string if no memory
    """
    if memory is None:
        return ""

    constraints_parts = []

    if memory.recent_concepts:
        concepts_str = ", ".join(memory.recent_concepts)
        constraints_parts.append(
            f"\nAVOID previously covered concepts: {concepts_str}"
        )

    if memory.recent_formulations:
        formulations_str = ", ".join(memory.recent_formulations)
        constraints_parts.append(
            f"\nAVOID recently used formulations: {formulations_str}"
        )

    if constraints_parts:
        return "\n".join(constraints_parts) + "\n"

    return ""


def extract_formulation_from_question_type(question_type: str) -> str:
    """
    Map question type to formulation label.

    Args:
        question_type: Original question type (e.g., "radio", "fill_blank")

    Returns:
        Formulation label
    """
    mapping = {
        "radio": "application",
        "multiple_choice": "application",
        "prompt": "reasoning",
        "fill_blank": "completion",
    }
    return mapping.get(question_type.lower(), "definition")


async def seed_memory_from_question_registry(
    redis_client: "RedisClient",
    session_id: str,
    quiz_id: str,
) -> GenerationMemory:
    """
    Seed generation memory from existing questions in question registry.
    This is called when first generating a question for a session that has
    starting questions already stored in Firestore/registry.
    
    Args:
        redis_client: Redis client
        session_id: Session identifier
        quiz_id: Quiz identifier to query existing questions
    
    Returns:
        GenerationMemory populated with existing question metadata
    """
    from app.services.question_registry import get_question_registry

    memory = GenerationMemory()
    
    try:
        registry = await get_question_registry()
        existing_questions = await registry.get_questions_by_quiz(quiz_id)
        
        if not existing_questions:
            logger.debug(f"No existing questions found for quiz={quiz_id}")
            return memory
        
        logger.info(f"Seeding generation memory from {len(existing_questions)} existing questions")
        
        for q_meta in existing_questions:
            if q_meta.skill and q_meta.skill != "UNK":
                memory.append_concept(q_meta.skill)
            
            if q_meta.question_payload:
                q_type = q_meta.question_payload.get("type", "")
                formulation = extract_formulation_from_question_type(q_type)
                memory.append_formulation(formulation)
        
        key = _make_memory_key(session_id)
        await redis_client.set_json(key, memory.to_dict(), ttl=TTL_SESSION)
        logger.debug(f"Seeded generation memory: {len(memory.recent_concepts)} concepts, {len(memory.recent_formulations)} formulations")
        
    except Exception as e:
        logger.warning(f"Failed to seed generation memory from registry: {e}")
        return GenerationMemory()
    
    return memory