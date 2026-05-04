"""
tests/test_fusion.py
────────────────────────────────────────────────────────────
Unit tests for app/affect/fusion.py

Tests cover:
  - combine_fer_occasions: temporal weighting math
  - fuse: with both FER vectors → (11,) output
  - fuse: with missing FER → (4,) LSTM-only fallback
  - fuse: fer_available flag correctness
  - fuse: vector values are correct
────────────────────────────────────────────────────────────
"""

import numpy as np
import pytest

from app.affect.fusion import combine_fer_occasions, fuse, OCCASION_1_WEIGHT, OCCASION_2_WEIGHT


class TestCombineFerOccasions:
    """combine_fer_occasions() must apply temporal weighting and renormalize."""

    def test_output_shape_is_7(self, happy_fer_vector, neutral_fer_vector):
        result = combine_fer_occasions(happy_fer_vector, neutral_fer_vector)
        assert result.shape == (7,)

    def test_output_sums_to_1(self, happy_fer_vector, neutral_fer_vector):
        result = combine_fer_occasions(happy_fer_vector, neutral_fer_vector)
        assert result.sum() == pytest.approx(1.0, abs=1e-5)

    def test_output_dtype_is_float32(self, happy_fer_vector, neutral_fer_vector):
        result = combine_fer_occasions(happy_fer_vector, neutral_fer_vector)
        assert result.dtype == np.float32

    def test_occasion_2_dominates_over_occasion_1(self, angry_fer_vector, happy_fer_vector):
        """
        occasion_2 (angry) has weight 0.7, occasion_1 (happy) has weight 0.3.
        The combined vector should be closer to angry than happy.
        """
        result = combine_fer_occasions(happy_fer_vector, angry_fer_vector)
        # angry is at index 0, happy at index 3
        assert result[0] > result[3]

    def test_identical_vectors_return_same_vector(self, happy_fer_vector):
        result = combine_fer_occasions(happy_fer_vector, happy_fer_vector)
        np.testing.assert_array_almost_equal(result, happy_fer_vector, decimal=5)

    def test_weighting_formula(self):
        """Verify the exact formula: 0.7 * occ2 + 0.3 * occ1."""
        occ1 = np.array([1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], dtype=np.float32)
        occ2 = np.array([0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0], dtype=np.float32)
        result = combine_fer_occasions(occ1, occ2)
        # expected raw: 0.7 * occ2 + 0.3 * occ1
        expected_raw = OCCASION_2_WEIGHT * occ2 + OCCASION_1_WEIGHT * occ1
        expected = expected_raw / expected_raw.sum()
        np.testing.assert_array_almost_equal(result, expected, decimal=5)


class TestFuseWithFer:
    """fuse() with both FER vectors must return 11-dim fused vector."""

    def test_fused_vector_dim_is_11(self, lstm_vector, happy_fer_vector, neutral_fer_vector):
        result = fuse(lstm_vector, happy_fer_vector, neutral_fer_vector)
        assert result["vector_dim"] == 11
        assert len(result["fused_vector"]) == 11

    def test_fer_available_is_true(self, lstm_vector, happy_fer_vector, neutral_fer_vector):
        result = fuse(lstm_vector, happy_fer_vector, neutral_fer_vector)
        assert result["fer_available"] is True

    def test_lstm_part_matches_input(self, lstm_vector, happy_fer_vector, neutral_fer_vector):
        result = fuse(lstm_vector, happy_fer_vector, neutral_fer_vector)
        fused = result["fused_vector"]
        # First 4 values are LSTM: CONCENTRATING, BORED, FRUSTRATED, CONFUSED
        assert fused[0] == pytest.approx(lstm_vector["CONCENTRATING"], rel=1e-5)
        assert fused[1] == pytest.approx(lstm_vector["BORED"],         rel=1e-5)
        assert fused[2] == pytest.approx(lstm_vector["FRUSTRATED"],    rel=1e-5)
        assert fused[3] == pytest.approx(lstm_vector["CONFUSED"],      rel=1e-5)

    def test_fer_part_sums_to_1(self, lstm_vector, happy_fer_vector, neutral_fer_vector):
        result = fuse(lstm_vector, happy_fer_vector, neutral_fer_vector)
        fer_part = result["fused_vector"][4:]
        assert sum(fer_part) == pytest.approx(1.0, abs=1e-5)

    def test_fer_vector_dict_is_returned(self, lstm_vector, happy_fer_vector, neutral_fer_vector):
        result = fuse(lstm_vector, happy_fer_vector, neutral_fer_vector)
        assert result["fer_vector"] is not None
        assert set(result["fer_vector"].keys()) == {
            "angry", "disgust", "fear", "happy", "neutral", "sad", "surprise"
        }

    def test_lstm_vector_dict_is_returned(self, lstm_vector, happy_fer_vector, neutral_fer_vector):
        result = fuse(lstm_vector, happy_fer_vector, neutral_fer_vector)
        assert result["lstm_vector"] == lstm_vector


class TestFuseWithoutFer:
    """fuse() with missing FER must return 4-dim LSTM-only fallback."""

    def test_both_fer_none_gives_dim_4(self, lstm_vector):
        result = fuse(lstm_vector, None, None)
        assert result["vector_dim"] == 4
        assert len(result["fused_vector"]) == 4

    def test_fer_available_is_false_when_both_none(self, lstm_vector):
        result = fuse(lstm_vector, None, None)
        assert result["fer_available"] is False

    def test_fer_vector_is_none_when_unavailable(self, lstm_vector):
        result = fuse(lstm_vector, None, None)
        assert result["fer_vector"] is None

    def test_occasion_1_none_gives_lstm_only(self, lstm_vector, happy_fer_vector):
        result = fuse(lstm_vector, None, happy_fer_vector)
        assert result["fer_available"] is False
        assert result["vector_dim"] == 4

    def test_occasion_2_none_gives_lstm_only(self, lstm_vector, happy_fer_vector):
        result = fuse(lstm_vector, happy_fer_vector, None)
        assert result["fer_available"] is False
        assert result["vector_dim"] == 4

    def test_lstm_only_values_match_input(self, lstm_vector):
        result = fuse(lstm_vector, None, None)
        fused = result["fused_vector"]
        assert fused[0] == pytest.approx(lstm_vector["CONCENTRATING"], rel=1e-5)
        assert fused[1] == pytest.approx(lstm_vector["BORED"],         rel=1e-5)
        assert fused[2] == pytest.approx(lstm_vector["FRUSTRATED"],    rel=1e-5)
        assert fused[3] == pytest.approx(lstm_vector["CONFUSED"],      rel=1e-5)