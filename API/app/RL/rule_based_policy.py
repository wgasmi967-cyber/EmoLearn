"""
app/RL/rule_based_policy.py
────────────────────────────────────────────────────────────
Rule-Based Policy Engine — implements zone-based adaptation rules.

EXECUTION ORDER:
  1. Check emergency overrides (KS state + LSTM deltas)
  2. Classify mastery zone (zone 1/2/3)
  3. Apply KS base rules (zone-specific)
  4. Apply LSTM variation modifiers (emotional state changes)
  5. Apply FER modifiers (facial expression confirmation)
  6. Return action_bundle

ZONES:
  Zone 1: mastery < 0.3   → struggling, needs support
  Zone 2: 0.3 ≤ mastery ≤ 0.7  → learning, gradual push
  Zone 3: mastery > 0.7   → proficient, challenge

OUTPUT SCHEMA:
  {
    "difficulty": "easier" | "same" | "medium" | "harder",
    "question_type": "radio" | "fill_blank" | "multiple_choice" | "prompt",
    "trigger_hint": bool,
    "give_encouragement": bool,
    "end_session": bool,
    "with_explanation": bool,
    "camera_used": bool,
    "_emergency_triggered": bool,  # Internal flag
    "_emergency_reason": str,       # Internal debug info
  }

MODULAR DESIGN:
  - Non-blocking, pure rule evaluation
  - No modifications to existing services
  - Each rule step is independent and composable
────────────────────────────────────────────────────────────
"""

from typing import Dict, Any, Optional
from app.utils.logger import logger


class RuleBasedPolicy:
    """
    Implements the complete zone-based adaptation policy.
    Takes RL state components and returns an action bundle.
    """
    
    def __init__(self):
        logger.info("RuleBasedPolicy initialized")
    
    def decide(
        self,
        ks_metrics: Dict[str, float],
        lstm_deltas: Dict[str, float],
        fer_vector: Optional[Dict[str, float]] = None,
        mastery_zone: Optional[str] = None,
    ) -> Dict[str, Any]:
        """
        Make an adaptation decision based on all available signals.
        
        Execution order:
        1. Check emergency overrides
        2. Classify mastery zone (if not provided)
        3. Apply KS base rules
        4. Apply LSTM variation modifiers
        5. Apply FER modifiers
        
        Args:
            ks_metrics: Dict with mastery, recent_acc, hint_rate, q_completed, etc.
            lstm_deltas: Dict with LSTM state change deltas
            fer_vector: Optional FER probabilities dict
            mastery_zone: Optional pre-computed zone ("zone_1", "zone_2", "zone_3")
                         If None, will be computed from mastery
        
        Returns:
            Action bundle dict
        """
        logger.info("~~~~ POLICY DECISION START ~~~~")
        
        # ── Step 1: Check emergency overrides ────────────────────────────────
        emergency = self._check_emergency_overrides(ks_metrics, lstm_deltas)
        if emergency is not None:
            logger.info("Policy: Emergency override triggered")
            logger.info(f"~~~~ POLICY DECISION END (EMERGENCY) ~~~~")
            return emergency
        
        # ── Step 2: Classify mastery zone ───────────────────────────────────
        if mastery_zone is None:
            mastery = ks_metrics.get("mastery", 0.5)
            if mastery < 0.3:
                mastery_zone = "zone_1"
            elif mastery <= 0.7:
                mastery_zone = "zone_2"
            else:
                mastery_zone = "zone_3"
        
        logger.debug(f"Mastery zone: {mastery_zone}")
        
        # ── Step 3: Apply zone base rules ──────────────────────────────────
        if mastery_zone == "zone_1":
            bundle = self._apply_zone_1_base_rules(ks_metrics)
        elif mastery_zone == "zone_2":
            bundle = self._apply_zone_2_base_rules(ks_metrics)
        else:  # zone_3
            bundle = self._apply_zone_3_base_rules(ks_metrics)
        
        logger.debug(f"After base rules: {bundle}")
        
        # ── Step 4: Apply LSTM variation modifiers ─────────────────────────
        if mastery_zone == "zone_1":
            bundle = self._apply_lstm_modifiers_zone_1(lstm_deltas, bundle)
        elif mastery_zone == "zone_2":
            bundle = self._apply_lstm_modifiers_zone_2(lstm_deltas, bundle)
        else:  # zone_3
            bundle = self._apply_lstm_modifiers_zone_3(lstm_deltas, bundle)
        
        logger.debug(f"After LSTM modifiers: {bundle}")
        
        # ── Step 5: Apply FER modifiers (if available) ──────────────────────
        if fer_vector is not None:
            bundle = self._apply_fer_modifiers(fer_vector, lstm_deltas, mastery_zone, bundle)
            logger.debug(f"After FER modifiers: {bundle}")
        else:
            bundle["camera_used"] = False
        
        logger.info(f"~~~~ POLICY DECISION END ~~~~")
        return bundle
    
    # ────────────────────────────────────────────────────────────────────────
    # Emergency Overrides
    # ────────────────────────────────────────────────────────────────────────
    
    def _check_emergency_overrides(
        self,
        ks_metrics: Dict[str, float],
        lstm_deltas: Dict[str, float],
    ) -> Optional[Dict[str, Any]]:
        """Check for emergency override conditions."""
        q_completed = ks_metrics.get("questions_completed", 0.0)
        recent_acc = ks_metrics.get("recent_acc", 0.5)
        mastery = ks_metrics.get("mastery", 0.5)
        hint_rate = ks_metrics.get("hint_rate", 0.0)
        
        delta_frustrated = lstm_deltas.get("Δfrustrated", 0.0)
        delta_confused = lstm_deltas.get("Δconfused", 0.0)
        
        # ── Rule 1: Session complete ──────────────────────────────────────────
        if q_completed >= 1.0:
            logger.info("Emergency override: Session complete (q_completed >= 1.0)")
            return self._bundle(
                difficulty="same", question_type="radio", trigger_hint=False,
                give_encouragement=True, end_session=True, with_explanation=False,
                camera_used=False, _emergency_triggered=True,
                _emergency_reason="session_complete",
            )
        
        # ── Rule 2: High progress + low accuracy ──────────────────────────
        if q_completed > 0.85 and recent_acc < 0.3:
            logger.info("Emergency override: High progress but low accuracy")
            return self._bundle(
                difficulty="same", question_type="radio", trigger_hint=False,
                give_encouragement=False, end_session=True, with_explanation=False,
                camera_used=False, _emergency_triggered=True,
                _emergency_reason="high_progress_low_accuracy",
            )
        
        # ── Rule 3: High hint rate + low mastery + frustrated ────────────
        if hint_rate > 0.7 and mastery < 0.3 and delta_frustrated > 0:
            logger.info("Emergency override: High hint rate + low mastery + frustrated")
            return self._bundle(
                difficulty="same", question_type="radio", trigger_hint=False,
                give_encouragement=False, end_session=True, with_explanation=False,
                camera_used=False, _emergency_triggered=True,
                _emergency_reason="frustration_escalation",
            )
        
        # ── Rule 4: High hint rate + low mastery + confused ──────────────
        if hint_rate > 0.7 and mastery < 0.3 and delta_confused > 0:
            logger.info("Emergency override: High hint rate + low mastery + confused")
            return self._bundle(
                difficulty="easier", question_type="fill_blank", trigger_hint=True,
                give_encouragement=False, end_session=False, with_explanation=True,
                camera_used=False, _emergency_triggered=True,
                _emergency_reason="escalating_confusion",
            )
        
        # ── Rule 5: Low accuracy + moderate progress + frustrated ──────────
        if recent_acc < 0.3 and q_completed > 0.3 and delta_frustrated > 0:
            logger.info("Emergency override: Low accuracy + moderate progress + frustrated")
            return self._bundle(
                difficulty="same", question_type="radio", trigger_hint=False,
                give_encouragement=False, end_session=True, with_explanation=False,
                camera_used=False, _emergency_triggered=True,
                _emergency_reason="persistent_low_accuracy",
            )
        
        # ── Rule 6: Low accuracy + moderate progress + confused ─────────────
        if recent_acc < 0.3 and q_completed > 0.3 and delta_confused > 0:
            logger.info("Emergency override: Low accuracy + moderate progress + confused")
            return self._bundle(
                difficulty="easier", question_type="fill_blank", trigger_hint=False,
                give_encouragement=True, end_session=False, with_explanation=False,
                camera_used=False, _emergency_triggered=True,
                _emergency_reason="confusion_with_low_accuracy",
            )
        
        # ── Rule 7: High progress + high mastery ─────────────────────────────
        if q_completed > 0.85 and mastery > 0.5:
            logger.info("Emergency override: High progress + high mastery (success)")
            return self._bundle(
                difficulty="same", question_type="radio", trigger_hint=False,
                give_encouragement=True, end_session=True, with_explanation=False,
                camera_used=False, _emergency_triggered=True,
                _emergency_reason="successful_completion",
            )
        
        return None
    
    # ────────────────────────────────────────────────────────────────────────
    # Zone Base Rules
    # ────────────────────────────────────────────────────────────────────────
    
    def _apply_zone_1_base_rules(self, ks_metrics: Dict[str, float]) -> Dict[str, Any]:
        """Zone 1 (mastery < 0.3): Student is struggling."""
        recent_acc = ks_metrics.get("recent_acc", 0.5)
        hint_rate = ks_metrics.get("hint_rate", 0.0)
        
        if recent_acc > 0.6:
            return self._bundle(difficulty="same", give_encouragement=True)
        elif recent_acc < 0.6 and hint_rate > 0.5:
            return self._bundle(
                difficulty="easier", question_type="fill_blank", trigger_hint=True,
                with_explanation=True,
            )
        else:
            return self._bundle(
                difficulty="easier", question_type="fill_blank",
                give_encouragement=True,
            )
    
    def _apply_zone_2_base_rules(self, ks_metrics: Dict[str, float]) -> Dict[str, Any]:
        """Zone 2 (0.3 ≤ mastery ≤ 0.7): Student is learning."""
        recent_acc = ks_metrics.get("recent_acc", 0.5)
        hint_rate = ks_metrics.get("hint_rate", 0.0)
        
        if recent_acc > 0.7 and hint_rate < 0.4:
            return self._bundle(difficulty="harder", question_type="multiple_choice")
        elif recent_acc > 0.7 and hint_rate > 0.4:
            return self._bundle(
                difficulty="same", question_type="multiple_choice", trigger_hint=True,
            )
        elif 0.4 <= recent_acc <= 0.7:
            return self._bundle(difficulty="same", question_type="multiple_choice")
        else:
            return self._bundle(difficulty="easier", question_type="fill_blank")
    
    def _apply_zone_3_base_rules(self, ks_metrics: Dict[str, float]) -> Dict[str, Any]:
        """Zone 3 (mastery > 0.7): Student is proficient."""
        recent_acc = ks_metrics.get("recent_acc", 0.5)
        hint_rate = ks_metrics.get("hint_rate", 0.0)
        
        if recent_acc > 0.8 and hint_rate < 0.3:
            return self._bundle(difficulty="harder", question_type="prompt")
        elif recent_acc > 0.8 and hint_rate > 0.3:
            return self._bundle(difficulty="same", question_type="multiple_choice")
        elif 0.5 <= recent_acc <= 0.8:
            return self._bundle(difficulty="same", question_type="multiple_choice")
        else:
            return self._bundle(difficulty="medium", question_type="multiple_choice")
    
    # ────────────────────────────────────────────────────────────────────────
    # LSTM Variation Modifiers
    # ────────────────────────────────────────────────────────────────────────
    
    def _apply_lstm_modifiers_zone_1(
        self,
        lstm_deltas: Dict[str, float],
        bundle: Dict[str, Any],
    ) -> Dict[str, Any]:
        """Apply LSTM modifiers for Zone 1."""
        dc =  lstm_deltas.get("Δconcentrated", 0.0)
        db = lstm_deltas.get("Δbored", 0.0)
        dconf = lstm_deltas.get("Δconfused", 0.0)
        dfrust = lstm_deltas.get("Δfrustrated", 0.0)
        
        if dc > 0:
            bundle["difficulty"] = "same"
            bundle["give_encouragement"] = True
        if db > 0:
            bundle["question_type"] = "fill_blank"
        if dconf > 0:
            bundle["trigger_hint"] = True
            bundle["with_explanation"] = True
        if dfrust > 0:
            bundle["difficulty"] = "easier"
            bundle["give_encouragement"] = True
            bundle["end_session"] = False
        if dfrust < 0 and dc > 0:
            bundle["difficulty"] = "same"
            bundle["give_encouragement"] = True
        
        return bundle
    
    def _apply_lstm_modifiers_zone_2(
        self,
        lstm_deltas: Dict[str, float],
        bundle: Dict[str, Any],
    ) -> Dict[str, Any]:
        """Apply LSTM modifiers for Zone 2."""
        dc = lstm_deltas.get("Δconcentrated", 0.0)
        db = lstm_deltas.get("Δbored", 0.0)
        dconf = lstm_deltas.get("Δconfused", 0.0)
        dfrust = lstm_deltas.get("Δfrustrated", 0.0)
        
        if dc > 0:
            bundle["difficulty"] = "harder"
        if db > 0:
            bundle["difficulty"] = "harder"
            bundle["question_type"] = "multiple_choice"
        if dconf > 0:
            bundle["trigger_hint"] = True
            bundle["with_explanation"] = True
            bundle["difficulty"] = "same"
        if dfrust > 0:
            bundle["difficulty"] = "easier"
            bundle["give_encouragement"] = True
            bundle["with_explanation"] = True
        if dfrust < 0 and dc > 0:
            bundle["difficulty"] = "harder"
            bundle["give_encouragement"] = True
        if db > 0 and dconf > 0:
            bundle["difficulty"] = "same"
            bundle["question_type"] = "multiple_choice"
        
        return bundle
    
    def _apply_lstm_modifiers_zone_3(
        self,
        lstm_deltas: Dict[str, float],
        bundle: Dict[str, Any],
    ) -> Dict[str, Any]:
        """Apply LSTM modifiers for Zone 3."""
        dc = lstm_deltas.get("Δconcentrated", 0.0)
        db = lstm_deltas.get("Δbored", 0.0)
        dconf = lstm_deltas.get("Δconfused", 0.0)
        dfrust = lstm_deltas.get("Δfrustrated", 0.0)
        
        if dc > 0:
            bundle["give_encouragement"] = True
            bundle["difficulty"] = "harder"
            bundle["question_type"] = "prompt"
        if db > 0:
            bundle["question_type"] = "prompt"
            bundle["difficulty"] = "harder"
        if dconf > 0:
            bundle["difficulty"] = "same"
            bundle["question_type"] = "multiple_choice"
            bundle["with_explanation"] = True
        if dfrust > 0:
            bundle["difficulty"] = "same"
            bundle["question_type"] = "multiple_choice"
            bundle["give_encouragement"] = True
        if dfrust < 0 and dc > 0:
            bundle["difficulty"] = "harder"
            bundle["question_type"] = "prompt"
        if db > 0 and dfrust > 0:
            bundle["difficulty"] = "same"
            bundle["question_type"] = "prompt"
        
        return bundle
    
    # ────────────────────────────────────────────────────────────────────────
    # FER Modifiers
    # ────────────────────────────────────────────────────────────────────────
    
    def _apply_fer_modifiers(
        self,
        fer: Dict[str, float],
        lstm_deltas: Dict[str, float],
        mastery_zone: str,
        bundle: Dict[str, Any],
    ) -> Dict[str, Any]:
        """Apply FER modifiers if confirmed by LSTM signals."""
        bundle["camera_used"] = True
        
        dominant_fer = max(fer, key=fer.get) if fer else "neutral"
        
        dc = lstm_deltas.get("Δconcentrated", 0.0)
        db = lstm_deltas.get("Δbored", 0.0)
        dconf = lstm_deltas.get("Δconfused", 0.0)
        dfrust = lstm_deltas.get("Δfrustrated", 0.0)
        
        # Confused FER
        if dominant_fer == "confused" and (dconf > 0 or dfrust > 0):
            bundle["with_explanation"] = True
            bundle["trigger_hint"] = True
        
        # Happy FER
        if dominant_fer == "happy" and (dc > 0 or db < 0):
            bundle["give_encouragement"] = True
        
        return bundle
    
    # ────────────────────────────────────────────────────────────────────────
    # Helper
    # ────────────────────────────────────────────────────────────────────────
    
    def _bundle(
        self,
        difficulty: str = "same",
        question_type: str = "radio",
        trigger_hint: bool = False,
        give_encouragement: bool = False,
        end_session: bool = False,
        with_explanation: bool = False,
        camera_used: bool = False,
        _emergency_triggered: bool = False,
        _emergency_reason: str = "",
    ) -> Dict[str, Any]:
        """Factory for creating action bundles."""
        return {
            "difficulty": difficulty,
            "question_type": question_type,
            "trigger_hint": trigger_hint,
            "give_encouragement": give_encouragement,
            "end_session": end_session,
            "with_explanation": with_explanation,
            "camera_used": camera_used,
            "_emergency_triggered": _emergency_triggered,
            "_emergency_reason": _emergency_reason,
        }