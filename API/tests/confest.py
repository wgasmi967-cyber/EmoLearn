"""
tests/conftest.py
────────────────────────────────────────────────────────────
Shared pytest fixtures used across all test modules.

Fixtures defined here are automatically available to every
test file without needing to import them.
────────────────────────────────────────────────────────────
"""

import numpy as np
import pytest
from sklearn.preprocessing import OneHotEncoder


# ── OHE fixture ───────────────────────────────────────────────────────────────

@pytest.fixture
def mock_ohe():
    """
    A fitted OneHotEncoder with 3 known skills.
    Used wherever extract_action_features() needs an OHE.
    Unknown skills produce all-zero rows (handle_unknown='ignore').
    """
    ohe = OneHotEncoder(handle_unknown="ignore", sparse_output=False)
    ohe.fit([["algebra"], ["geometry"], ["calculus"]])
    return ohe


# ── Action dict fixtures ──────────────────────────────────────────────────────

@pytest.fixture
def valid_action():
    """A well-formed action dict matching ActionLog fields."""
    return {
        "user_id":           "user_001",
        "skill":             "algebra",
        "correct":           1.0,
        "hint_count":        0.0,
        "attempt_count":     1.0,
        "start_time":        "2026-03-20T10:00:00",
        "end_time":          "2026-03-20T10:00:45",
        "ms_first_response": 8000.0,
    }


@pytest.fixture
def wrong_action():
    """An action where the learner struggled."""
    return {
        "user_id":           "user_001",
        "skill":             "calculus",
        "correct":           0.0,
        "hint_count":        4.0,
        "attempt_count":     6.0,
        "start_time":        "2026-03-20T10:01:00",
        "end_time":          "2026-03-20T10:03:00",
        "ms_first_response": 90000.0,
    }


# ── FER vector fixtures ───────────────────────────────────────────────────────

@pytest.fixture
def happy_fer_vector():
    """FER vector dominated by happy — simulates positive reaction."""
    v = np.array([0.0, 0.0, 0.0, 0.8, 0.2, 0.0, 0.0], dtype=np.float32)
    return v / v.sum()


@pytest.fixture
def neutral_fer_vector():
    """FER vector dominated by neutral — simulates no strong reaction."""
    v = np.array([0.1, 0.0, 0.0, 0.1, 0.7, 0.1, 0.0], dtype=np.float32)
    return v / v.sum()


@pytest.fixture
def angry_fer_vector():
    """FER vector dominated by angry — simulates frustration visible on face."""
    v = np.array([0.75, 0.0, 0.05, 0.0, 0.2, 0.0, 0.0], dtype=np.float32)
    return v / v.sum()


# ── LSTM vector fixture ───────────────────────────────────────────────────────

@pytest.fixture
def lstm_vector():
    """A typical LSTM soft probability vector."""
    return {
        "CONCENTRATING": 0.50,
        "BORED":         0.20,
        "FRUSTRATED":    0.20,
        "CONFUSED":      0.10,
    }