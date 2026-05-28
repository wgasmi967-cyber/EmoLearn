"""
app/api/gamification_routes.py
=============================
FastAPI router for gamification endpoints.

READ APIs:
  - GET /gamification/player/{user_id} - Get player state
  - GET /gamification/player/{user_id}/xp - Get XP progress
  - GET /gamification/player/{user_id}/badges - Get unlocked badges
  - GET /gamification/player/{user_id}/streak - Get streak info
  - GET /gamification/leaderboard/global - Get global leaderboard
  - GET /gamification/leaderboard/monthly - Get monthly leaderboard
  - GET /gamification/leaderboard/course/{course_id} - Get course leaderboard
  - GET /gamification/badges - Get all badge definitions

WRITE APIs:
  - POST /gamification/login - Record daily login

NOTE: Session start triggers course join. Session end triggers completion.
      Document upload handled via /documents/upload endpoint.
"""

from fastapi import APIRouter, Depends, Query

from app.schemas.gamification_schema import (
    PlayerState,
    XPChange,
    LeaderboardResponse,
    BADGE_DEFINITIONS,
    StoreItem,
)
from app.services.gamification_service import get_gamification_service, GamificationService


router = APIRouter(prefix="/gamification", tags=["Gamification"])

@router.get("/store/items", response_model=list[StoreItem])
async def get_store_items(
    service: GamificationService = Depends(get_gamification_service),
):
    return await service.get_store_items()

@router.get("/player/{user_id}/inventory", response_model=list[str])
async def get_player_inventory(
    user_id: str,
    service: GamificationService = Depends(get_gamification_service),
):
    state = await service.get_player_state(user_id)
    return state.owned_encouragement_pack_ids

@router.post("/player/{user_id}/coins/award")
async def award_coins(
    user_id: str,
    amount: int,
    reason: str,
    event_id: str,
    service: GamificationService = Depends(get_gamification_service),
):
    balance = await service.award_coins(user_id, amount, reason, event_id)
    return {"coin_balance": balance}

@router.post("/player/{user_id}/store/purchase")
async def purchase_item(
    user_id: str,
    item_id: str,
    service: GamificationService = Depends(get_gamification_service),
):
    success = await service.purchase_item(user_id, item_id)
    return {"success": success}

@router.post("/player/{user_id}/store/equip")
async def equip_item(
    user_id: str,
    item_id: str,
    service: GamificationService = Depends(get_gamification_service),
):
    success = await service.equip_item(user_id, item_id)
    return {"success": success}

@router.get("/player/{user_id}/wrong-tip")
async def get_latest_wrong_tip(
    user_id: str,
    service: GamificationService = Depends(get_gamification_service),
):
    return await service.get_or_generate_wrong_tip(user_id)


@router.get(
    "/player/{user_id}",
    response_model=PlayerState,
    summary="Get player state",
)
async def get_player_state(
    user_id: str,
    gam_service: GamificationService = Depends(get_gamification_service),
) -> PlayerState:
    return await gam_service.get_player_state(user_id)


@router.get(
    "/player/{user_id}/xp",
    response_model=dict,
    summary="Get XP progress",
)
async def get_xp_progress(
    user_id: str,
    gam_service: GamificationService = Depends(get_gamification_service),
) -> dict:
    state = await gam_service.get_player_state(user_id)
    return {
        "xp_total": state.xp_total,
        "level": state.level,
        "xp_current_level": state.xp_current_level,
        "xp_needed_next": state.xp_needed_next,
        "progress_percentage": (
            (state.xp_current_level / state.xp_needed_next * 100)
            if state.xp_needed_next > 0
            else 100
        ),
    }


@router.get(
    "/player/{user_id}/badges",
    response_model=dict,
    summary="Get unlocked badges",
)
async def get_player_badges(
    user_id: str,
    gam_service: GamificationService = Depends(get_gamification_service),
) -> dict:
    state = await gam_service.get_player_state(user_id)

    unlocked = []
    for badge_id in state.unlocked_badges:
        if badge_id in BADGE_DEFINITIONS:
            unlocked.append(BADGE_DEFINITIONS[badge_id].model_dump())

    locked = []
    for badge_id, definition in BADGE_DEFINITIONS.items():
        if badge_id not in state.unlocked_badges:
            locked.append(definition.model_dump())

    return {
        "unlocked": unlocked,
        "unlocked_count": len(unlocked),
        "total_count": len(BADGE_DEFINITIONS),
        "locked": locked,
    }


@router.get(
    "/player/{user_id}/streak",
    response_model=dict,
    summary="Get streak info",
)
async def get_streak_info(
    user_id: str,
    gam_service: GamificationService = Depends(get_gamification_service),
) -> dict:
    state = await gam_service.get_player_state(user_id)
    return {
        "current_streak": state.current_streak,
        "longest_streak": state.longest_streak,
        "last_login_date": state.last_login_date,
    }


@router.get(
    "/leaderboard/global",
    response_model=LeaderboardResponse,
    summary="Get global leaderboard",
)
async def get_global_leaderboard(
    limit: int = Query(50, ge=1, le=100),
    gam_service: GamificationService = Depends(get_gamification_service),
) -> LeaderboardResponse:
    return await gam_service.get_global_leaderboard(limit)


@router.get(
    "/leaderboard/monthly",
    response_model=LeaderboardResponse,
    summary="Get monthly leaderboard",
)
async def get_monthly_leaderboard(
    limit: int = Query(50, ge=1, le=100),
    gam_service: GamificationService = Depends(get_gamification_service),
) -> LeaderboardResponse:
    return await gam_service.get_monthly_leaderboard(limit)


@router.get(
    "/leaderboard/course/{course_id}",
    response_model=LeaderboardResponse,
    summary="Get course leaderboard",
)
async def get_course_leaderboard(
    course_id: str,
    limit: int = Query(50, ge=1, le=100),
    gam_service: GamificationService = Depends(get_gamification_service),
) -> LeaderboardResponse:
    return await gam_service.get_course_leaderboard(course_id, limit)


@router.post(
    "/login",
    response_model=XPChange,
    summary="Record daily login",
)
async def record_login(
    user_id: str = Query(..., description="User identifier"),
    gam_service: GamificationService = Depends(get_gamification_service),
) -> XPChange:
    return await gam_service.on_login(user_id)


@router.get(
    "/badges",
    response_model=dict,
    summary="Get all badge definitions",
)
async def get_all_badges() -> dict:
    badges = [definition.model_dump() for definition in BADGE_DEFINITIONS.values()]
    return {"badges": badges, "total_count": len(badges)}
