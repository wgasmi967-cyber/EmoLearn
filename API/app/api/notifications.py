"""app/api/notifications.py
---------------------------
Notification endpoints for sending push notifications and managing
notification records in Firestore. Implements the endpoints described
in the backend engineer prompt provided by the user.

Endpoints added:
 - POST /notifications/send
 - POST /notifications/send-bulk
 - POST /notifications/send-topic
 - DELETE /notifications/{userId}/{notificationId}
 - PATCH /notifications/{userId}/mark-all-read
 - GET /notifications/{userId}

This module uses the existing `app.services.firebase_client.get_db`
helper to initialize Firestore / Firebase Admin once.
"""

from typing import List, Optional
import asyncio
from fastapi import APIRouter, HTTPException, status, Query

from firebase_admin import messaging, firestore
from firebase_admin import exceptions as firebase_exceptions

from app.schemas.notification_schema import (
    SendNotificationRequest,
    BulkNotificationRequest,
    TopicNotificationRequest,
)
from app.services.firebase_client import get_db
from app.utils.logger import logger

router = APIRouter()


def _chunk_list(items: List[str], size: int = 500) -> List[List[str]]:
    return [items[i : i + size] for i in range(0, len(items), size)]


async def _create_and_send(
    user_id: str, title: str, body: str, notification_type: str, data: dict
) -> dict:
    db = get_db()
    user_ref = db.collection("users").document(user_id)

    try:
        user_snap = await asyncio.to_thread(user_ref.get)
    except Exception as e:
        logger.error(f"Firebase read error for user {user_id}: {e}")
        raise HTTPException(status_code=500, detail="Internal server error")

    if not user_snap.exists:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")

    user_data = user_snap.to_dict() or {}
    fcm_tokens: List[str] = user_data.get("fcmTokens", []) or []

    # Create notification document in Firestore
    notif_ref = user_ref.collection("notifications").document()
    notif_id = notif_ref.id
    notif_payload = {
        "id": notif_id,
        "title": title,
        "body": body,
        "type": notification_type,
        "isRead": False,
        "createdAt": firestore.SERVER_TIMESTAMP,
    }

    try:
        await asyncio.to_thread(notif_ref.set, notif_payload)
    except Exception as e:
        logger.error(f"Failed to write notification for user {user_id}: {e}")
        raise HTTPException(status_code=500, detail="Internal server error")

    fcm_success = 0
    fcm_failure = 0

    if fcm_tokens:
        # Ensure all `data` values are strings (FCM requirement)
        safe_data = {k: str(v) for k, v in (data or {}).items()}
        # Base data includes type and notificationId
        base_data = {"type": notification_type, "notificationId": notif_id}
        base_data.update(safe_data)

        chunks = _chunk_list(fcm_tokens, 500)

        for chunk in chunks:
            def _send_chunk(tokens_chunk: List[str]):
                message = messaging.MulticastMessage(
                    tokens=tokens_chunk,
                    notification=messaging.Notification(title=title, body=body),
                    data=base_data,
                    android=messaging.AndroidConfig(
                        priority="high",
                        notification=messaging.AndroidNotification(
                            sound="default", channel_id="default_channel"
                        ),
                    ),
                    apns=messaging.APNSConfig(
                        payload=messaging.APNSPayload(
                            aps=messaging.Aps(sound="default", badge=1)
                        )
                    ),
                )

                # Prefer send_each_for_multicast: send_multicast uses the legacy
                # FCM /batch endpoint which Google removed (returns 404).
                send_fn = (
                    getattr(messaging, "send_each_for_multicast", None)
                    or messaging.send_multicast
                )
                return send_fn(message)

            try:
                batch_response = await asyncio.to_thread(_send_chunk, chunk)
            except Exception as e:
                logger.error(f"FCM send error for user {user_id}: {e}")
                # assume all tokens in this chunk failed
                fcm_failure += len(chunk)
                continue

            # Count successes/failures
            for idx, resp in enumerate(batch_response.responses):
                if resp.success:
                    fcm_success += 1
                else:
                    fcm_failure += 1

            # Stale token cleanup: remove tokens that returned Unregistered/Sender mismatch/InvalidArg
            stale_tokens: List[str] = []
            for idx, resp in enumerate(batch_response.responses):
                if not resp.success:
                    exc = resp.exception
                    exc_name = type(exc).__name__ if exc is not None else None
                    if exc_name in ("UnregisteredError", "SenderIdMismatchError", "InvalidArgumentError"):
                        stale_tokens.append(chunk[idx])

            if stale_tokens:
                try:
                    await asyncio.to_thread(user_ref.update, {"fcmTokens": firestore.ArrayRemove(stale_tokens)})
                    logger.info(f"Removed stale tokens for user {user_id}: {stale_tokens}")
                except Exception as e:
                    logger.warning(f"Failed to remove stale tokens for user {user_id}: {e}")

    return {
        "notificationId": notif_id,
        "fcmSuccessCount": fcm_success,
        "fcmFailureCount": fcm_failure,
    }


@router.post("/notifications/send", tags=["Notifications"], status_code=status.HTTP_200_OK)
async def send_notification(request: SendNotificationRequest):
    """Send a notification to a single user and save it to Firestore."""
    try:
        result = await _create_and_send(
            user_id=request.userId,
            title=request.title,
            body=request.body,
            notification_type=request.type.value if hasattr(request.type, "value") else str(request.type),
            data=request.data,
        )
        return {"success": True, **result}
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Unexpected error in /notifications/send: {e}")
        raise HTTPException(status_code=500, detail="Internal server error")


@router.post("/notifications/send-bulk", tags=["Notifications"], status_code=status.HTTP_200_OK)
async def send_bulk(request: BulkNotificationRequest):
    """Send notifications to multiple users concurrently."""
    tasks = []
    for uid in request.userIds:
        tasks.append(
            asyncio.create_task(
                _create_and_send(
                    user_id=uid,
                    title=request.title,
                    body=request.body,
                    notification_type=request.type.value if hasattr(request.type, "value") else str(request.type),
                    data=request.data,
                )
            )
        )

    results = await asyncio.gather(*tasks, return_exceptions=True)

    errors: List[str] = []
    processed = 0
    for idx, res in enumerate(results):
        if isinstance(res, Exception):
            # If it's an HTTPException with 404, include user id in errors
            try:
                if hasattr(res, "status_code") and res.status_code == 404:
                    errors.append(request.userIds[idx])
                else:
                    errors.append(request.userIds[idx])
            except Exception:
                errors.append(request.userIds[idx])
        else:
            processed += 1

    return {"success": True, "processedUsers": processed, "errors": errors}


@router.post("/notifications/send-topic", tags=["Notifications"], status_code=status.HTTP_200_OK)
async def send_topic(request: TopicNotificationRequest):
    """Send an FCM message to a topic (no Firestore writes)."""
    try:
        data_payload = {"type": request.type.value if hasattr(request.type, "value") else str(request.type)}
        message = messaging.Message(
            topic=request.topic,
            notification=messaging.Notification(title=request.title, body=request.body),
            data=data_payload,
        )
        message_id = await asyncio.to_thread(messaging.send, message)
        return {"success": True, "messageId": message_id}
    except Exception as e:
        logger.error(f"Topic send error: {e}")
        raise HTTPException(status_code=500, detail="Internal server error")


@router.delete(
    "/notifications/{userId}/{notificationId}", tags=["Notifications"], status_code=status.HTTP_200_OK
)
async def delete_notification(userId: str, notificationId: str):
    """Delete a notification document (idempotent)."""
    db = get_db()
    doc_ref = db.collection("users").document(userId).collection("notifications").document(notificationId)
    try:
        await asyncio.to_thread(doc_ref.delete)
        return {"success": True}
    except Exception as e:
        logger.error(f"Failed to delete notification {notificationId} for user {userId}: {e}")
        raise HTTPException(status_code=500, detail="Internal server error")


@router.patch(
    "/notifications/{userId}/{notificationId}/read",
    tags=["Notifications"],
    status_code=status.HTTP_200_OK,
)
async def mark_notification_read(userId: str, notificationId: str):
    """Mark a single notification as read."""
    db = get_db()
    doc_ref = db.collection("users").document(userId).collection("notifications").document(notificationId)

    try:
        snap = await asyncio.to_thread(doc_ref.get)
    except Exception as e:
        logger.error(f"Failed to fetch notification {notificationId} for user {userId}: {e}")
        raise HTTPException(status_code=500, detail="Internal server error")

    if not snap.exists:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Notification not found")

    try:
        await asyncio.to_thread(doc_ref.update, {"isRead": True})
        return {"success": True}
    except Exception as e:
        logger.error(f"Failed to mark notification {notificationId} as read for user {userId}: {e}")
        raise HTTPException(status_code=500, detail="Internal server error")


@router.patch(
    "/notifications/{userId}/mark-all-read", tags=["Notifications"], status_code=status.HTTP_200_OK
)
async def mark_all_read(userId: str):
    """Mark all unread notifications as read using Firestore batch writes.

    Splits into multiple batches if there are more than 500 unread documents.
    """
    db = get_db()
    user_ref = db.collection("users").document(userId)
    try:
        unread_docs = await asyncio.to_thread(lambda: list(user_ref.collection("notifications").where("isRead", "==", False).get()))
    except Exception as e:
        logger.error(f"Failed to query unread notifications for user {userId}: {e}")
        raise HTTPException(status_code=500, detail="Internal server error")

    total = len(unread_docs)
    updated = 0
    for i in range(0, total, 500):
        batch = db.batch()
        for snap in unread_docs[i : i + 500]:
            batch.update(snap.reference, {"isRead": True})
        try:
            await asyncio.to_thread(batch.commit)
            updated += min(500, total - i)
        except Exception as e:
            logger.error(f"Batch commit failed for user {userId}: {e}")
            raise HTTPException(status_code=500, detail="Internal server error")

    return {"success": True, "updatedCount": updated}


@router.get("/notifications/{userId}", tags=["Notifications"], status_code=status.HTTP_200_OK)
async def list_notifications(userId: str, limit: int = Query(50, ge=1), offset: int = Query(0, ge=0)):
    """List notifications for a user ordered by createdAt descending.

    Note: Firestore `offset` can be expensive for large offsets; this endpoint
    is intended for admin/internal use only as the mobile client streams
    notifications directly from Firestore.
    """
    db = get_db()
    user_ref = db.collection("users").document(userId)
    try:
        query = user_ref.collection("notifications").order_by("createdAt", direction=firestore.Query.DESCENDING).offset(offset).limit(limit)
        snaps = await asyncio.to_thread(query.get)
    except Exception as e:
        logger.error(f"Failed to list notifications for user {userId}: {e}")
        raise HTTPException(status_code=500, detail="Internal server error")

    results = []
    for snap in snaps:
        d = snap.to_dict() or {}
        # Convert server timestamp to string if present
        created = d.get("createdAt")
        if created is not None:
            try:
                d["createdAt"] = str(created)
            except Exception:
                d["createdAt"] = created
        results.append(d)

    return {"success": True, "count": len(results), "notifications": results}
