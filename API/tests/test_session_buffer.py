"""
tests/test_session_buffer.py
────────────────────────────────────────────────────────────
Unit tests for app/affect/session_buffer.py

Tests cover:
  - add_action: appending, buffer length return value
  - get_sequence: None when < 2 actions, correct shape when >= 2
  - clear: empties buffer and timestamp
  - buffer_length: correct count at all stages
  - gap detection: buffer resets when > 5 minutes between actions
────────────────────────────────────────────────────────────
"""

import numpy as np
import pytest
from datetime import datetime, timedelta

from app.affect.session_buffer import SessionBuffer, SESSION_GAP_MINUTES


@pytest.fixture
def buffer():
    """Fresh SessionBuffer for each test."""
    return SessionBuffer()


@pytest.fixture
def feature_vec():
    """A dummy 8-dim feature vector."""
    return np.ones(8, dtype=np.float32)


@pytest.fixture
def ts():
    """A base timestamp."""
    return datetime(2026, 3, 20, 10, 0, 0)


class TestAddAction:
    """add_action() should append and return correct buffer length."""

    def test_first_action_returns_1(self, buffer, feature_vec, ts):
        length = buffer.add_action("user_1", feature_vec, ts)
        assert length == 1

    def test_second_action_returns_2(self, buffer, feature_vec, ts):
        buffer.add_action("user_1", feature_vec, ts)
        length = buffer.add_action("user_1", feature_vec, ts + timedelta(seconds=30))
        assert length == 2

    def test_different_users_are_independent(self, buffer, feature_vec, ts):
        buffer.add_action("user_1", feature_vec, ts)
        buffer.add_action("user_1", feature_vec, ts + timedelta(seconds=10))
        length = buffer.add_action("user_2", feature_vec, ts)
        assert length == 1
        assert buffer.buffer_length("user_1") == 2


class TestGetSequence:
    """get_sequence() should return None if < 2 actions, else (T, F) array."""

    def test_returns_none_with_zero_actions(self, buffer):
        assert buffer.get_sequence("user_1") is None

    def test_returns_none_with_one_action(self, buffer, feature_vec, ts):
        buffer.add_action("user_1", feature_vec, ts)
        assert buffer.get_sequence("user_1") is None

    def test_returns_array_with_two_actions(self, buffer, feature_vec, ts):
        buffer.add_action("user_1", feature_vec, ts)
        buffer.add_action("user_1", feature_vec, ts + timedelta(seconds=30))
        seq = buffer.get_sequence("user_1")
        assert seq is not None
        assert seq.shape == (2, 8)

    def test_sequence_shape_grows_correctly(self, buffer, feature_vec, ts):
        for i in range(5):
            buffer.add_action("user_1", feature_vec, ts + timedelta(seconds=i * 30))
        seq = buffer.get_sequence("user_1")
        assert seq.shape == (5, 8)

    def test_sequence_preserves_feature_values(self, buffer, ts):
        vec1 = np.array([1.0, 2.0, 3.0], dtype=np.float32)
        vec2 = np.array([4.0, 5.0, 6.0], dtype=np.float32)
        buffer.add_action("user_1", vec1, ts)
        buffer.add_action("user_1", vec2, ts + timedelta(seconds=30))
        seq = buffer.get_sequence("user_1")
        np.testing.assert_array_equal(seq[0], vec1)
        np.testing.assert_array_equal(seq[1], vec2)


class TestClear:
    """clear() should completely remove all state for a user."""

    def test_clear_empties_buffer(self, buffer, feature_vec, ts):
        buffer.add_action("user_1", feature_vec, ts)
        buffer.clear("user_1")
        assert buffer.buffer_length("user_1") == 0

    def test_clear_makes_get_sequence_return_none(self, buffer, feature_vec, ts):
        buffer.add_action("user_1", feature_vec, ts)
        buffer.add_action("user_1", feature_vec, ts + timedelta(seconds=30))
        buffer.clear("user_1")
        assert buffer.get_sequence("user_1") is None

    def test_clear_nonexistent_user_does_not_raise(self, buffer):
        # Should be a no-op
        buffer.clear("nonexistent_user")

    def test_clear_one_user_does_not_affect_other(self, buffer, feature_vec, ts):
        buffer.add_action("user_1", feature_vec, ts)
        buffer.add_action("user_1", feature_vec, ts + timedelta(seconds=30))
        buffer.add_action("user_2", feature_vec, ts)
        buffer.add_action("user_2", feature_vec, ts + timedelta(seconds=30))
        buffer.clear("user_1")
        assert buffer.buffer_length("user_2") == 2


class TestGapDetection:
    """Buffer must auto-reset when gap between actions exceeds SESSION_GAP_MINUTES."""

    def test_gap_within_limit_does_not_reset(self, buffer, feature_vec, ts):
        buffer.add_action("user_1", feature_vec, ts)
        # 4 minutes 59 seconds — just under the limit
        within_gap = ts + timedelta(minutes=SESSION_GAP_MINUTES - 1, seconds=59)
        buffer.add_action("user_1", feature_vec, within_gap)
        assert buffer.buffer_length("user_1") == 2

    def test_gap_exceeding_limit_resets_buffer(self, buffer, feature_vec, ts):
        buffer.add_action("user_1", feature_vec, ts)
        buffer.add_action("user_1", feature_vec, ts + timedelta(seconds=30))
        # 6 minutes later — exceeds the 5-minute threshold
        after_gap = ts + timedelta(minutes=SESSION_GAP_MINUTES + 1)
        buffer.add_action("user_1", feature_vec, after_gap)
        # Buffer should have reset then appended 1 new action
        assert buffer.buffer_length("user_1") == 1

    def test_after_reset_get_sequence_returns_none(self, buffer, feature_vec, ts):
        buffer.add_action("user_1", feature_vec, ts)
        buffer.add_action("user_1", feature_vec, ts + timedelta(seconds=30))
        after_gap = ts + timedelta(minutes=SESSION_GAP_MINUTES + 1)
        buffer.add_action("user_1", feature_vec, after_gap)
        # Only 1 action after reset — sequence not available yet
        assert buffer.get_sequence("user_1") is None