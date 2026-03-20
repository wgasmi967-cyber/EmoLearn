"""
tests/test_fer_store.py
────────────────────────────────────────────────────────────
Unit tests for app/affect/fer_store.py

Tests cover:
  - store_occasion: stores vectors correctly per occasion
  - get_occasions: returns correct tuple
  - clear: removes all state for user
  - edge cases: unknown user, overwrite same occasion
────────────────────────────────────────────────────────────
"""

import numpy as np
import pytest

from app.affect.fer_store import FerStore


@pytest.fixture
def store():
    """Fresh FerStore for each test."""
    return FerStore()


@pytest.fixture
def fer_vec_1():
    v = np.array([0.0, 0.0, 0.0, 0.8, 0.2, 0.0, 0.0], dtype=np.float32)
    return v / v.sum()


@pytest.fixture
def fer_vec_2():
    v = np.array([0.6, 0.0, 0.0, 0.1, 0.3, 0.0, 0.0], dtype=np.float32)
    return v / v.sum()


class TestStoreOccasion:
    """store_occasion() should persist the vector under the correct key."""

    def test_store_occasion_1(self, store, fer_vec_1):
        store.store_occasion("user_1", 1, fer_vec_1)
        occ1, occ2 = store.get_occasions("user_1")
        np.testing.assert_array_equal(occ1, fer_vec_1)
        assert occ2 is None

    def test_store_occasion_2(self, store, fer_vec_2):
        store.store_occasion("user_1", 2, fer_vec_2)
        occ1, occ2 = store.get_occasions("user_1")
        assert occ1 is None
        np.testing.assert_array_equal(occ2, fer_vec_2)

    def test_store_both_occasions(self, store, fer_vec_1, fer_vec_2):
        store.store_occasion("user_1", 1, fer_vec_1)
        store.store_occasion("user_1", 2, fer_vec_2)
        occ1, occ2 = store.get_occasions("user_1")
        np.testing.assert_array_equal(occ1, fer_vec_1)
        np.testing.assert_array_equal(occ2, fer_vec_2)

    def test_overwrite_occasion(self, store, fer_vec_1, fer_vec_2):
        store.store_occasion("user_1", 1, fer_vec_1)
        store.store_occasion("user_1", 1, fer_vec_2)  # overwrite
        occ1, _ = store.get_occasions("user_1")
        np.testing.assert_array_equal(occ1, fer_vec_2)


class TestGetOccasions:
    """get_occasions() should return (None, None) for unknown users."""

    def test_unknown_user_returns_none_tuple(self, store):
        occ1, occ2 = store.get_occasions("nonexistent")
        assert occ1 is None
        assert occ2 is None

    def test_different_users_are_independent(self, store, fer_vec_1, fer_vec_2):
        store.store_occasion("user_1", 1, fer_vec_1)
        store.store_occasion("user_2", 2, fer_vec_2)
        occ1_u1, occ2_u1 = store.get_occasions("user_1")
        occ1_u2, occ2_u2 = store.get_occasions("user_2")
        assert occ1_u1 is not None
        assert occ2_u1 is None
        assert occ1_u2 is None
        assert occ2_u2 is not None


class TestClear:
    """clear() should remove all FER state for a user."""

    def test_clear_removes_both_occasions(self, store, fer_vec_1, fer_vec_2):
        store.store_occasion("user_1", 1, fer_vec_1)
        store.store_occasion("user_1", 2, fer_vec_2)
        store.clear("user_1")
        occ1, occ2 = store.get_occasions("user_1")
        assert occ1 is None
        assert occ2 is None

    def test_clear_nonexistent_user_does_not_raise(self, store):
        store.clear("nonexistent_user")

    def test_clear_one_user_does_not_affect_other(self, store, fer_vec_1, fer_vec_2):
        store.store_occasion("user_1", 1, fer_vec_1)
        store.store_occasion("user_2", 1, fer_vec_2)
        store.clear("user_1")
        occ1, _ = store.get_occasions("user_2")
        np.testing.assert_array_equal(occ1, fer_vec_2)