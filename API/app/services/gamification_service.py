"""
Gamification Service — handles XP, badges, streaks, and leaderboards.
========================================================================
Additive layer that hooks into existing session events.

XP RULES:
  - Correct answer: +10 XP
  - Full session completed: +25 XP
  - Daily login: +5 XP
  - Document upload: +15 XP
  - Course completed 100%: +100 XP
  - Correct on first try (no hints): +15 bonus XP
  - Speed round completed in time: +20 XP
  - 7-day streak bonus: +50 XP

INTEGRATION POINTS (call these from existing services):
  - on_answer_submitted(user_id, correct, used_hint)
  - on_session_completed(user_id, session_data)
  - on_login(user_id)
  - on_document_uploaded(user_id)
  - on_course_completed(user_id, course_id)
  - on_course_joined(user_id, course_id)
  - on_speed_round_completed(user_id)
  - update_study_time(user_id, minutes)
========================================================================
"""

from datetime import datetime, date, timedelta
from typing import Optional, Callable, Any
from app.schemas.gamification_schema import (
    PlayerState,
    XPChange,
    LeaderboardEntry,
    LeaderboardResponse,
    BADGE_DEFINITIONS,
    BadgeDefinition,
    StoreItem,
    CoinEvent,
)

STORE_ITEMS = {
    "classic_coach": StoreItem(id="classic_coach", name="Classic Coach", description="Original encouraging voice.", price=0, preview_color="#4CAF50"),
    "focus_pulse": StoreItem(id="focus_pulse", name="Focus Pulse", description="Gentle focus reminders.", price=0, preview_color="#2196F3"),
    "streak_sparks": StoreItem(id="streak_sparks", name="Streak Sparks", description="Fiery celebrations.", price=0, preview_color="#FF9800"),
    "calm_reset": StoreItem(id="calm_reset", name="Calm Reset", description="Peaceful feedback.", price=0, preview_color="#9C27B0"),
    "neon_vibe": StoreItem(id="neon_vibe", name="Neon Vibe", description="Electrifying feedback.", price=500, preview_color="#E91E63", animation_type="sparkle"),
    "zen_master": StoreItem(id="zen_master", name="Zen Master", description="Deeply focused feedback.", price=750, preview_color="#00BCD4", animation_type="fade"),
    "galactic_hero": StoreItem(id="galactic_hero", name="Galactic Hero", description="Out of this world feedback.", price=1000, preview_color="#3F51B5", animation_type="bounce"),
    "avatar_boy3": StoreItem(id="avatar_boy3", name="Boy 3", description="Unlock a new avatar.", price=150, category="avatar_preset", preview_color="#8BC34A", equippable=True, consumable=False, avatar_preset_id="boy3"),
    "avatar_girl3": StoreItem(id="avatar_girl3", name="Girl 3", description="Unlock a new avatar.", price=150, category="avatar_preset", preview_color="#FF80AB", equippable=True, consumable=False, avatar_preset_id="girl3"),
    "avatar_boy4": StoreItem(id="avatar_boy4", name="Boy 4", description="Unlock a new avatar.", price=200, category="avatar_preset", preview_color="#009688", equippable=True, consumable=False, avatar_preset_id="boy4"),
    "avatar_girl4": StoreItem(id="avatar_girl4", name="Girl 4", description="Unlock a new avatar.", price=200, category="avatar_preset", preview_color="#E040FB", equippable=True, consumable=False, avatar_preset_id="girl4"),
    "avatar_boy5": StoreItem(id="avatar_boy5", name="Boy 5", description="Unlock a new avatar.", price=250, category="avatar_preset", preview_color="#3F51B5", equippable=True, consumable=False, avatar_preset_id="boy5"),
    "avatar_girl5": StoreItem(id="avatar_girl5", name="Girl 5", description="Unlock a new avatar.", price=250, category="avatar_preset", preview_color="#F50057", equippable=True, consumable=False, avatar_preset_id="girl5"),
    "hint_credit_single": StoreItem(id="hint_credit_single", name="Hint Credit", description="Unlock an extra hint on any question.", price=40, category="hint_credit", preview_color="#FFC107", equippable=False, consumable=True, grant_amount=1),
}

from app.api.notifications import _create_and_send
from app.services.firebase_client import get_db
from app.utils.logger import logger


class GamificationService:
    _instance: Optional["GamificationService"] = None
    _initialized: bool = False

    def __init__(self):
        if GamificationService._initialized:
            return
        GamificationService._initialized = True
        logger.info("GamificationService initialized")

    @classmethod
    async def get_instance(cls) -> "GamificationService":
        if cls._instance is None:
            cls._instance = cls()
        return cls._instance

    def _get_player_ref(self, user_id: str):
        db = get_db()
        return db.collection("player_states").document(user_id)

    async def get_player_state(self, user_id: str) -> PlayerState:
        """Get or create player state for user."""
        doc = self._get_player_ref(user_id).get()
        if doc.exists:
            return PlayerState.from_firestore_dict(doc.to_dict())
        return PlayerState(user_id=user_id)

    async def _save_player_state(self, state: PlayerState) -> None:
        """Save player state to Firestore."""
        self._get_player_ref(state.user_id).set(state.to_firestore_dict(), merge=True)

    def _calculate_level(self, xp_total: int) -> tuple[int, int, int]:
        """Calculate level, current level XP, and XP needed for next level."""
        level = 1
        xp_needed = 500
        xp_current = xp_total

        while xp_current >= xp_needed:
            xp_current -= xp_needed
            level += 1
            xp_needed = int(xp_needed * 1.5)

        return level, xp_current, xp_needed

    def _check_monthly_reset(self, state: PlayerState) -> None:   #becomes weekly
        """Check if monthly XP needs reset."""
        now = datetime.utcnow()
        if state.monthly_xp_reset_at is None:
            state.monthly_xp_reset_at = now.isoformat()
            return

        reset_date = datetime.fromisoformat(state.monthly_xp_reset_at)
        if now.month != reset_date.month or now.year != reset_date.year:
            state.monthly_xp = 0
            state.monthly_xp_reset_at = now.isoformat()

    async def award_coins(self, user_id: str, amount: int, reason: str, event_id: str) -> int:
        """Award coins to player, idempotent via event_id."""
        db = get_db()
        event_ref = db.collection("player_states").document(user_id).collection("coin_events").document(event_id)

        # Check if event already processed
        if event_ref.get().exists:
            state = await self.get_player_state(user_id)
            return state.coin_balance

        # Record event
        event = CoinEvent(event_id=event_id, user_id=user_id, amount=amount, reason=reason)
        event_ref.set(event.model_dump())

        # Update balance
        state = await self.get_player_state(user_id)
        state.coin_balance += amount
        state.coin_lifetime_earned += amount
        await self._save_player_state(state)

        logger.info(f"Awarded {amount} coins to {user_id} for {reason}")
        return state.coin_balance

    async def get_store_items(self) -> list[StoreItem]:
        """Return all available store items."""
        return list(STORE_ITEMS.values())

    async def purchase_item(self, user_id: str, item_id: str) -> bool:
        """Purchase an item from the store."""
        if item_id not in STORE_ITEMS:
            return False

        item = STORE_ITEMS[item_id]
        state = await self.get_player_state(user_id)

        if item.category == "encouragement_pack":
            if item_id in state.owned_encouragement_pack_ids:
                return True
            if state.coin_balance < item.price:
                return False
            state.coin_balance -= item.price
            state.owned_encouragement_pack_ids.append(item_id)
        elif item.category == "avatar_preset":
            if item.avatar_preset_id in state.owned_avatar_preset_ids:
                return True
            if state.coin_balance < item.price:
                return False
            state.coin_balance -= item.price
            state.owned_avatar_preset_ids.append(item.avatar_preset_id)
        elif item.category == "hint_credit":
            if state.coin_balance < item.price:
                return False
            state.coin_balance -= item.price
            state.extra_hint_credits += item.grant_amount
        else:
            return False

        await self._save_player_state(state)
        logger.info(f"User {user_id} purchased {item_id}")
        return True

    async def equip_item(self, user_id: str, item_id: str) -> bool:
        """Equip an owned item."""
        if item_id in STORE_ITEMS and not STORE_ITEMS[item_id].equippable:
            return False

        state = await self.get_player_state(user_id)

        if item_id not in state.owned_encouragement_pack_ids:
            return False

        state.active_encouragement_pack_id = item_id
        await self._save_player_state(state)

        logger.info(f"User {user_id} equipped {item_id}")
        return True

    async def consume_hint_credit(self, user_id: str) -> tuple[bool, int]:
        """Consume one hint credit. Returns (success, remaining_credits)."""
        state = await self.get_player_state(user_id)
        if state.extra_hint_credits <= 0:
            return False, 0
        state.extra_hint_credits -= 1
        await self._save_player_state(state)
        logger.info(f"User {user_id} consumed 1 hint credit, remaining={state.extra_hint_credits}")
        return True, state.extra_hint_credits

    async def _add_xp(self, state: PlayerState, amount: int, reason: str) -> XPChange:
        """Add XP and return change info."""
        logger.debug(f"Adding {amount} XP to {state.user_id} for: {reason}")

        self._check_monthly_reset(state)

        old_level = state.level

        state.xp_total += amount
        state.monthly_xp += amount
        state.xp_current_level += amount

        state.level, state.xp_current_level, state.xp_needed_next = self._calculate_level(state.xp_total)

        level_up = state.level > old_level

        return XPChange(
            xp_earned=amount,
            xp_total=state.xp_total,
            level=state.level,
            level_up=level_up,
            new_badges=[],
        )

    def _check_streak_badge(self, state: PlayerState) -> list[str]: #wait for front end dev to give me the badges
        """Check for streak-based badge unlocks."""
        badges = []
        streak = state.current_streak

        if streak >= 3 and "first_spark" not in state.unlocked_badges:
            badges.append("first_spark")
        if streak >= 7 and "on_a_roll" not in state.unlocked_badges:
            badges.append("on_a_roll")
        if streak >= 14 and "week_warrior" not in state.unlocked_badges:
            badges.append("week_warrior")
        if streak >= 30 and "unstoppable" not in state.unlocked_badges:
            badges.append("unstoppable")
        if streak >= 100 and "legendary" not in state.unlocked_badges:
            badges.append("legendary")

        return badges

    def _check_study_time_badge(self, state: PlayerState) -> list[str]:
        """Check for study time based badge unlocks."""
        badges = []
        minutes = state.total_study_minutes

        if minutes >= 30 and "curious_mind" not in state.unlocked_badges:
            badges.append("curious_mind")
        if minutes >= 180 and "deep_diver" not in state.unlocked_badges:
            badges.append("deep_diver")
        if minutes >= 600 and "scholar" not in state.unlocked_badges:
            badges.append("scholar")
        if minutes >= 3000 and "academic" not in state.unlocked_badges:
            badges.append("academic")
        if minutes >= 6000 and "einstein_mode" not in state.unlocked_badges:
            badges.append("einstein_mode")

        return badges

    def _check_performance_badge(self, state: PlayerState) -> list[str]:
        """Check for performance based badge unlocks."""
        badges = []

        if state.consecutive_correct >= 10 and "quick_learner" not in state.unlocked_badges:
            badges.append("quick_learner")
        if state.perfect_sessions >= 5 and "perfectionist" not in state.unlocked_badges:
            badges.append("perfectionist")
        if state.speed_rounds_completed >= 10 and "speed_demon" not in state.unlocked_badges:
            badges.append("speed_demon")
        if state.failed_then_aced_count >= 5 and "comeback_kid" not in state.unlocked_badges:
            badges.append("comeback_kid")

        return badges

    def _check_content_badge(self, state: PlayerState) -> list[str]:
        """Check for content based badge unlocks."""
        badges = []

        if state.uploaded_documents_count >= 1 and "first_upload" not in state.unlocked_badges:
            badges.append("first_upload")
        if state.uploaded_documents_count >= 10 and "librarian" not in state.unlocked_badges:
            badges.append("librarian")
        if state.completed_courses_count >= 5 and "course_crusher" not in state.unlocked_badges:
            badges.append("course_crusher")
        if state.joined_courses_count >= 10 and "collector" not in state.unlocked_badges:
            badges.append("collector")

        return badges

    def check_all_badges(self, state: PlayerState) -> list[str]:
        """Check all badge categories for unlocks."""
        badges = []
        badges.extend(self._check_streak_badge(state))
        badges.extend(self._check_study_time_badge(state))
        badges.extend(self._check_performance_badge(state))
        badges.extend(self._check_content_badge(state))
        return badges

    async def _process_badges(self, state: PlayerState) -> list[str]:
        """Check and unlock any new badges, save state."""
        new_badges = self.check_all_badges(state)
        if new_badges:
            state.unlocked_badges.extend(new_badges)
            logger.info(f"Badges unlocked for {state.user_id}: {new_badges}")
        return new_badges

    async def _notify_badge_unlocks(self, user_id: str, badge_ids: list[str]) -> None:
        """Send notification for each unlocked badge (best-effort)."""
        if not badge_ids:
            return

        for bid in badge_ids:
            badge_def = BADGE_DEFINITIONS.get(bid)
            if not badge_def:
                logger.warning(f"Unknown badge id for notification: {bid}")
                continue

            try:
                await _create_and_send(
                    user_id=user_id,
                    title="Badge Unlocked!",
                    body=f"{badge_def.name} — {badge_def.description}",
                    notification_type="badge_unlocked",
                    data={"badgeId": bid, "badgeName": badge_def.name},
                )
            except Exception as e:
                logger.warning(f"Failed to send badge notification for {user_id} {bid}: {e}")

    async def _notify_level_up(self, user_id: str, level: int) -> None:
        """Send level-up notification (best-effort)."""
        try:
            await _create_and_send(
                user_id=user_id,
                title="Level up!",
                body=f"You reached level {level}. Keep going!",
                notification_type="reward",
                data={"level": str(level)},
            )
        except Exception as e:
            logger.warning(f"Failed to send level-up notification for {user_id}: {e}")

    async def on_answer_submitted(
        self,
        user_id: str,
        correct: bool,
        used_hint: bool = False,
        question_id: Optional[str] = None,
        skill: Optional[str] = None,
    ) -> XPChange:
        """
        Handle answer submission.
        Awards: +10 for correct, +15 bonus for correct without hints.
        """
        state = await self.get_player_state(user_id)

        xp_amount = 0
        reason = ""
        state.total_questions_answered += 1

        if correct:
            xp_amount += 10
            reason = "correct_answer"
            if state.last_answer_correct is False:
                state.failed_then_aced_count += 1
            state.consecutive_correct += 1
            state.total_correct_answers += 1

            if not used_hint:
                xp_amount += 15
                reason += "_first_try_bonus"

            state.last_answer_correct = True
        else:
            if state.last_answer_correct is False and state.consecutive_correct > 0:
                state.failed_then_aced_count += 1

            state.consecutive_correct = 0
            state.last_answer_correct = False
            state.last_wrong_answer = {
                "question_id": question_id or "",
                "skill": skill or "UNK",
                "used_hint": used_hint,
                "answered_at": datetime.utcnow().isoformat(),
            }

        state.last_answer_used_hint = used_hint

        result = await self._add_xp(state, xp_amount, reason)

        if result.level_up:
            await self._notify_level_up(user_id, result.level)

        new_badges = await self._process_badges(state)
        result.new_badges = new_badges
        await self._save_player_state(state)

        # Notify user about new badges (best-effort)
        try:
            await self._notify_badge_unlocks(user_id, new_badges)
        except Exception:
            pass

        logger.info(f"Answer submitted for {user_id}: correct={correct}, xp={xp_amount}")
        return result

    async def get_or_generate_wrong_tip(self, user_id: str) -> dict:
        """Return a cached playful tip for the latest wrong answer."""
        state = await self.get_player_state(user_id)
        wrong = state.last_wrong_answer or {}
        question_id = str(wrong.get("question_id") or "")

        if not question_id:
            return {
                "tip": "No wrong answers yet. Suspiciously powerful behavior.",
                "question_id": "",
                "generated": False,
            }

        cached = state.latest_wrong_tip or {}
        if cached.get("question_id") == question_id and cached.get("tip"):
            return {
                "tip": cached["tip"],
                "question_id": question_id,
                "generated": False,
            }

        skill = str(wrong.get("skill") or "this topic")
        tip = (
            f"That {skill} question pulled a tiny prank on you. "
            "Next time, slow down for one breath and check the trickiest word first."
        )
        state.latest_wrong_tip = {
            "question_id": question_id,
            "skill": skill,
            "tip": tip,
            "generated_at": datetime.utcnow().isoformat(),
        }
        await self._save_player_state(state)
        return {"tip": tip, "question_id": question_id, "generated": True}

    async def on_session_completed(
        self,
        user_id: str,
        session_ks: Optional[Any] = None,
        duration_minutes: int = 0,
        course_id: Optional[str] = None,
    ) -> XPChange:
        """
        Handle session completion using SessionKnowledgeState data.

        XP Awards from SKS:
        - +25 for session completion
        - +10 per correct answer (session_correct_count)
        - +15 per first-try correct (session_first_try_correct)
        - +5 per perfect session (100% accuracy)

        Args:
            user_id: User identifier
            session_ks: SessionKnowledgeState from Redis (contains gamification tracking)
            duration_minutes: Session duration in minutes
            course_id: Course identifier
        """
        state = await self.get_player_state(user_id)

        xp_amount = 0
        reasons = []

        # Base XP for session completion
        xp_amount += 25
        reasons.append("session_completed")

        # XP for correct answers
        if session_ks:
            correct_count = getattr(session_ks, 'session_correct_count', 0) or 0
            first_try_count = getattr(session_ks, 'session_first_try_correct', 0) or 0
            accuracy = getattr(session_ks, 'recent_accuracy', 0.0) or 0.0

            # +10 per correct answer
            if correct_count > 0:
                correct_xp = correct_count * 10
                xp_amount += correct_xp
                reasons.append(f"{correct_count}_correct_answers")
                state.consecutive_correct = correct_count

            # +15 per first-try correct (bonus)
            if first_try_count > 0:
                first_try_xp = first_try_count * 15
                xp_amount += first_try_xp
                reasons.append(f"{first_try_count}_first_try")

            # Track perfect sessions
            if accuracy >= 1.0:
                state.perfect_sessions += 1
                logger.info(f"Perfect session for {user_id}")

            # Track comeback count
            comeback_count = getattr(session_ks, 'session_wrong_then_correct', 0) or 0
            state.failed_then_aced_count += comeback_count

            # Track max consecutive correct
            max_consecutive = getattr(session_ks, 'session_consecutive_correct', 0) or 0
            if max_consecutive > state.consecutive_correct:
                state.consecutive_correct = max_consecutive
        else:
            # Fallback: assume basic session XP
            accuracy = 0.0

        state.total_study_minutes += duration_minutes

        if course_id:
            course_xp = state.course_xp.get(course_id, 0) + xp_amount
            state.course_xp[course_id] = course_xp

        result = await self._add_xp(state, xp_amount, "+".join(reasons) if reasons else "session")

        if result.level_up:
            await self._notify_level_up(user_id, result.level)

        new_badges = await self._process_badges(state)
        result.new_badges = new_badges

        await self._save_player_state(state)

        # Notify user about new badges (best-effort)
        try:
            await self._notify_badge_unlocks(user_id, new_badges)
        except Exception:
            pass

        logger.info(f"Session completed for {user_id}: +{xp_amount} XP, accuracy={accuracy}, badges={new_badges}")
        return result

    async def on_login(self, user_id: str) -> XPChange:
        """
        Handle daily login.
        Awards: +5 XP.
        Updates streak (consecutive days).
        """
        state = await self.get_player_state(user_id)

        today = date.today().isoformat()
        yesterday = (date.today() - timedelta(days=1)).isoformat()

        xp_amount = 0
        new_badges = []

        if state.last_login_date is None:
            state.current_streak = 1
            state.longest_streak = 1
            xp_amount = 5
            new_badges = self._check_streak_badge(state)
        elif state.last_login_date == today:
            pass
        elif state.last_login_date == yesterday:
            state.current_streak += 1
            if state.current_streak > state.longest_streak:
                state.longest_streak = state.current_streak
            xp_amount = 5

            if state.current_streak == 7:
                xp_amount += 50
                new_badges = self._check_streak_badge(state)
            else:
                new_badges = self._check_streak_badge(state)
        else:
            state.current_streak = 1
            xp_amount = 5
            new_badges = self._check_streak_badge(state)

        state.last_login_date = today

        result = await self._add_xp(state, xp_amount, "daily_login")

        if result.level_up:
            await self._notify_level_up(user_id, result.level)

        if new_badges:
            state.unlocked_badges.extend(new_badges)
            result.new_badges = new_badges

        await self._save_player_state(state)

        # Notify user about new badges (best-effort)
        try:
            await self._notify_badge_unlocks(user_id, result.new_badges if result.new_badges else [])
        except Exception:
            pass

        logger.info(f"Login for {user_id}: streak={state.current_streak}, +{xp_amount} XP")
        return result

    async def on_document_uploaded(self, user_id: str) -> XPChange:
        """Handle document upload. Awards: +15 XP."""
        state = await self.get_player_state(user_id)

        state.uploaded_documents_count += 1

        result = await self._add_xp(state, 15, "document_upload")

        if result.level_up:
            await self._notify_level_up(user_id, result.level)

        new_badges = await self._process_badges(state)
        result.new_badges = new_badges

        await self._save_player_state(state)

        # Notify user about new badges (best-effort)
        try:
            await self._notify_badge_unlocks(user_id, new_badges)
        except Exception:
            pass

        logger.info(f"Document uploaded by {user_id}: +15 XP")
        return result

    async def on_course_completed(self, user_id: str, course_id: str, count_completion: bool = True) -> XPChange:
        """Handle course completion. Awards: +100 XP."""
        state = await self.get_player_state(user_id)

        if count_completion:
            state.completed_courses_count += 1

        course_xp = state.course_xp.get(course_id, 0) + 100
        state.course_xp[course_id] = course_xp

        result = await self._add_xp(state, 100, "course_completed")

        if result.level_up:
            await self._notify_level_up(user_id, result.level)

        new_badges = await self._process_badges(state)
        result.new_badges = new_badges

        await self._save_player_state(state)

        # Notify user about new badges (best-effort)
        try:
            await self._notify_badge_unlocks(user_id, new_badges)
        except Exception:
            pass

        logger.info(f"Course {course_id} completed by {user_id}: +100 XP")
        return result

    async def on_course_joined(self, user_id: str, course_id: str, count_join: bool = True) -> XPChange:
        """Handle course join. No XP award, just tracking."""
        state = await self.get_player_state(user_id)

        if count_join:
            state.joined_courses_count += 1

        new_badges = await self._process_badges(state)

        await self._save_player_state(state)

        # Notify user about new badges (best-effort)
        try:
            await self._notify_badge_unlocks(user_id, new_badges)
        except Exception:
            pass

        logger.info(f"Course {course_id} joined by {user_id}")
        return XPChange(
            xp_earned=0,
            xp_total=state.xp_total,
            level=state.level,
            level_up=False,
            new_badges=new_badges,
        )

    async def on_flashcard_session_completed(
        self,
        user_id: str,
        course_id: str,
        known_cards: int,
        learning_cards: int,
        total_cards_reviewed: int,
    ) -> XPChange:
        """Handle flashcard session completion and activity tracking."""
        state = await self.get_player_state(user_id)

        state.total_flashcard_sessions += 1
        state.total_cards_reviewed += max(0, total_cards_reviewed)

        xp_amount = 20 + (known_cards * 3) + max(0, total_cards_reviewed)
        if learning_cards > 0:
            xp_amount += 2

        course_xp = state.course_xp.get(course_id, 0) + xp_amount
        state.course_xp[course_id] = course_xp

        result = await self._add_xp(state, xp_amount, "flashcard_session_completed")

        if result.level_up:
            await self._notify_level_up(user_id, result.level)

        new_badges = await self._process_badges(state)
        result.new_badges = new_badges

        await self._save_player_state(state)

        try:
            await self._notify_badge_unlocks(user_id, new_badges)
        except Exception:
            pass

        logger.info(
            "Flashcard session completed for {}: +{} XP, known={}, learning={}, reviewed={}",
            user_id,
            xp_amount,
            known_cards,
            learning_cards,
            total_cards_reviewed,
        )
        return result

    async def on_speed_round_completed(self, user_id: str) -> XPChange:
        """Handle speed round completion. Awards: +20 XP."""
        state = await self.get_player_state(user_id)

        state.speed_rounds_completed += 1

        result = await self._add_xp(state, 20, "speed_round_completed")

        if result.level_up:
            await self._notify_level_up(user_id, result.level)

        new_badges = await self._process_badges(state)
        result.new_badges = new_badges

        await self._save_player_state(state)

        # Notify user about new badges (best-effort)
        try:
            await self._notify_badge_unlocks(user_id, new_badges)
        except Exception:
            pass

        logger.info(f"Speed round completed by {user_id}: +20 XP")
        return result

    async def update_study_time(self, user_id: str, minutes: int) -> None:
        """Update study time in background (called periodically)."""
        state = await self.get_player_state(user_id)

        state.total_study_minutes += minutes

        new_badges = await self._process_badges(state)

        await self._save_player_state(state)

        if new_badges:
            logger.info(f"Study time badge unlock for {user_id}: {new_badges}")
            try:
                await self._notify_badge_unlocks(user_id, new_badges)
            except Exception:
                pass

    async def get_global_leaderboard(self, limit: int = 50) -> LeaderboardResponse:
        """Get global leaderboard sorted by total XP."""
        db = get_db()

        docs = (
            db.collection("player_states")
            .order_by("xp_total", direction="DESCENDING")
            .limit(limit)
            .stream()
        )

        entries = []
        for i, doc in enumerate(docs):
            data = doc.to_dict()
            entries.append(
                LeaderboardEntry(
                    rank=i + 1,
                    user_id=data.get("user_id", ""),
                    xp_total=data.get("xp_total", 0),
                    level=data.get("level", 1),
                )
            )

        total = len(entries)
        return LeaderboardResponse(entries=entries, total_players=total)

    async def get_monthly_leaderboard(self, limit: int = 50) -> LeaderboardResponse:
        """Get monthly leaderboard sorted by monthly XP."""
        db = get_db()

        docs = (
            db.collection("player_states")
            .order_by("monthly_xp", direction="DESCENDING")
            .limit(limit)
            .stream()
        )

        entries = []
        for i, doc in enumerate(docs):
            data = doc.to_dict()
            entries.append(
                LeaderboardEntry(
                    rank=i + 1,
                    user_id=data.get("user_id", ""),
                    xp_total=data.get("monthly_xp", 0),
                    level=data.get("level", 1),
                )
            )

        total = len(entries)
        return LeaderboardResponse(entries=entries, total_players=total)

    async def get_course_leaderboard(
        self,
        course_id: str,
        limit: int = 50,
    ) -> LeaderboardResponse:
        """Get course-specific leaderboard sorted by course XP."""
        db = get_db()

        docs = db.collection("player_states").stream()

        entries = []
        for doc in docs:
            data = doc.to_dict()
            course_xp_map = data.get("course_xp", {})
            course_xp = course_xp_map.get(course_id, 0)

            if course_xp > 0:
                entries.append(
                    LeaderboardEntry(
                        rank=0,
                        user_id=data.get("user_id", ""),
                        xp_total=course_xp,
                        level=data.get("level", 1),
                    )
                )

        entries.sort(key=lambda e: e.xp_total, reverse=True)

        for i, entry in enumerate(entries[:limit]):
            entry.rank = i + 1

        total = len(entries)
        return LeaderboardResponse(entries=entries[:limit], total_players=total)

    async def get_user_rank(self, user_id: str) -> int:
        """Get user's global rank by XP."""
        state = await self.get_player_state(user_id)
        user_xp = state.xp_total

        db = get_db()

        docs = (
            db.collection("player_states")
            .where("xp_total", ">", user_xp)
            .stream()
        )

        count = sum(1 for _ in docs)
        return count + 1

    async def evaluate_emotion_performance(
        self,
        user_id: str,
        vector: dict[str, float],
        frames_with_face: int,
        dominant_emotion: str,
    ) -> list[str]:
        """Evaluate emotion-session based badge unlocks.

        Current rule:
        - focus_master: at least 5 detected-face frames, dominant happy,
          and happy probability >= 0.70.
        """
        state = await self.get_player_state(user_id)
        new_badges: list[str] = []

        happy_score = float(vector.get("happy", 0.0))

        if (
            frames_with_face >= 5
            and dominant_emotion == "happy"
            and happy_score >= 0.70
            and "focus_master" not in state.unlocked_badges
        ):
            new_badges.append("focus_master")

        if not new_badges:
            return []

        state.unlocked_badges.extend(new_badges)
        await self._save_player_state(state)

        try:
            await self._notify_badge_unlocks(user_id, new_badges)
        except Exception:
            pass

        logger.info(
            "Emotion badge unlock for %s: %s | vector=%s | frames=%s",
            user_id,
            new_badges,
            vector,
            frames_with_face,
        )
        return new_badges


_gamification_service: Optional[GamificationService] = None


async def get_gamification_service() -> GamificationService:
    global _gamification_service
    if _gamification_service is None:
        _gamification_service = GamificationService()
    return _gamification_service
