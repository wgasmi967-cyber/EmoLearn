"""
tests/test_feature_extractor.py
────────────────────────────────────────────────────────────
Unit tests for app/affect/feature_extractor.py

Tests cover:
  - Output shape and dtype
  - Correct feature values for known inputs
  - Timestamp parsing and fallback to ms_first_response
  - Correctness binarization (0.0 and 1.0 boundaries)
  - Unknown skill → all-zero OHE row
  - action_idx normalization edge cases
────────────────────────────────────────────────────────────
"""

import numpy as np
import pytest

from app.affect.feature_extractor import extract_action_features


class TestOutputShapeAndDtype:
    """The output must always be a 1-D float32 array of the right size."""

    def test_output_is_numpy_array(self, mock_ohe, valid_action):
        result = extract_action_features(valid_action, mock_ohe, 0, 0)
        assert isinstance(result, np.ndarray)

    def test_output_dtype_is_float32(self, mock_ohe, valid_action):
        result = extract_action_features(valid_action, mock_ohe, 0, 0)
        assert result.dtype == np.float32

    def test_output_is_1d(self, mock_ohe, valid_action):
        result = extract_action_features(valid_action, mock_ohe, 0, 0)
        assert result.ndim == 1

    def test_output_length_is_5_plus_ohe_categories(self, mock_ohe, valid_action):
        # mock_ohe has 3 skills → 3 OHE columns → total = 5 + 3 = 8
        result = extract_action_features(valid_action, mock_ohe, 0, 0)
        assert len(result) == 8


class TestTimestampParsing:
    """log_time (index 0) must be computed from timestamps when valid."""

    def test_log_time_computed_from_timestamps(self, mock_ohe, valid_action):
        # start=10:00:00, end=10:00:45 → 45000ms → log1p(45000) ≈ 10.714
        result = extract_action_features(valid_action, mock_ohe, 0, 0)
        expected = float(np.log1p(45000.0))
        assert abs(result[0] - expected) < 1e-4

    def test_fallback_to_ms_first_response_on_bad_timestamps(self, mock_ohe):
        action = {
            "skill":             "algebra",
            "correct":           1.0,
            "hint_count":        0.0,
            "attempt_count":     1.0,
            "start_time":        "not-a-date",
            "end_time":          "not-a-date",
            "ms_first_response": 5000.0,
        }
        result = extract_action_features(action, mock_ohe, 0, 0)
        expected = float(np.log1p(5000.0))
        assert abs(result[0] - expected) < 1e-4

    def test_zero_time_when_end_equals_start(self, mock_ohe):
        action = {
            "skill":             "algebra",
            "correct":           1.0,
            "hint_count":        0.0,
            "attempt_count":     1.0,
            "start_time":        "2026-03-20T10:00:00",
            "end_time":          "2026-03-20T10:00:00",
            "ms_first_response": 5000.0,
        }
        result = extract_action_features(action, mock_ohe, 0, 0)
        # time_spent_ms = 0 → log1p(0) = 0.0
        assert result[0] == pytest.approx(0.0)


class TestCorrectnessFeature:
    """correct (index 1) must be binarized to exactly 0.0 or 1.0."""

    def test_correct_1_gives_1(self, mock_ohe, valid_action):
        valid_action["correct"] = 1.0
        result = extract_action_features(valid_action, mock_ohe, 0, 0)
        assert result[1] == pytest.approx(1.0)

    def test_correct_0_gives_0(self, mock_ohe, valid_action):
        valid_action["correct"] = 0.0
        result = extract_action_features(valid_action, mock_ohe, 0, 0)
        assert result[1] == pytest.approx(0.0)

    def test_correct_0_5_gives_0(self, mock_ohe, valid_action):
        # Anything below 1.0 → 0.0
        valid_action["correct"] = 0.5
        result = extract_action_features(valid_action, mock_ohe, 0, 0)
        assert result[1] == pytest.approx(0.0)

    def test_correct_2_gives_1(self, mock_ohe, valid_action):
        # Anything >= 1.0 → 1.0
        valid_action["correct"] = 2.0
        result = extract_action_features(valid_action, mock_ohe, 0, 0)
        assert result[1] == pytest.approx(1.0)


class TestHintAndAttemptFeatures:
    """hint_count (index 2) and attempt_count (index 3) must be raw floats."""

    def test_hint_count_preserved(self, mock_ohe, valid_action):
        valid_action["hint_count"] = 3.0
        result = extract_action_features(valid_action, mock_ohe, 0, 0)
        assert result[2] == pytest.approx(3.0)

    def test_attempt_count_preserved(self, mock_ohe, valid_action):
        valid_action["attempt_count"] = 5.0
        result = extract_action_features(valid_action, mock_ohe, 0, 0)
        assert result[3] == pytest.approx(5.0)

    def test_default_hint_count_is_zero(self, mock_ohe):
        action = {
            "skill": "algebra",
            "correct": 1.0,
            "attempt_count": 1.0,
            "start_time": "2026-03-20T10:00:00",
            "end_time": "2026-03-20T10:00:10",
            "ms_first_response": 5000.0,
        }
        result = extract_action_features(action, mock_ohe, 0, 0)
        assert result[2] == pytest.approx(0.0)


class TestActionIndexNormalization:
    """action_idx_norm (index 4) must be correctly normalized."""

    def test_first_action_gives_zero(self, mock_ohe, valid_action):
        # action_idx=0, max_idx=0 → denom=1 → 0/1 = 0.0
        result = extract_action_features(valid_action, mock_ohe, 0, 0)
        assert result[4] == pytest.approx(0.0)

    def test_second_action_normalization(self, mock_ohe, valid_action):
        # action_idx=1, max_idx=1 → 1/1 = 1.0
        result = extract_action_features(valid_action, mock_ohe, 1, 1)
        assert result[4] == pytest.approx(1.0)

    def test_mid_session_normalization(self, mock_ohe, valid_action):
        # action_idx=3, max_idx=9 → 3/9 ≈ 0.333
        result = extract_action_features(valid_action, mock_ohe, 3, 9)
        assert result[4] == pytest.approx(3.0 / 9.0, rel=1e-4)


class TestSkillOneHotEncoding:
    """OHE features (index 5+) must correctly encode known and unknown skills."""

    def test_known_skill_produces_nonzero_ohe(self, mock_ohe, valid_action):
        valid_action["skill"] = "algebra"
        result = extract_action_features(valid_action, mock_ohe, 0, 0)
        ohe_part = result[5:]
        assert ohe_part.sum() == pytest.approx(1.0)

    def test_unknown_skill_produces_zero_ohe(self, mock_ohe, valid_action):
        valid_action["skill"] = "UNKNOWN_SKILL_XYZ"
        result = extract_action_features(valid_action, mock_ohe, 0, 0)
        ohe_part = result[5:]
        assert ohe_part.sum() == pytest.approx(0.0)

    def test_different_skills_produce_different_ohe(self, mock_ohe, valid_action):
        valid_action["skill"] = "algebra"
        result_algebra = extract_action_features(valid_action, mock_ohe, 0, 0)

        valid_action["skill"] = "geometry"
        result_geometry = extract_action_features(valid_action, mock_ohe, 0, 0)

        assert not np.array_equal(result_algebra[5:], result_geometry[5:])